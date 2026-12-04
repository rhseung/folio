import FolioCore
import FolioDomain
import Foundation
import Testing

struct MaterialTrackingTests {
    let device = UUID()
    let t0 = Date(timeIntervalSince1970: 0)
    let t1 = Date(timeIntervalSince1970: 100)

    func io(hashes: [String: String] = [:], bookmarks: [UUID: String] = [:]) -> TrackingIO {
        TrackingIO(
            resolveBookmark: { bookmarks[$0.id] },
            hash: { hashes[$0] },
            makeBookmark: { Data($0.utf8) }
        )
    }

    func material(_ path: String, hash: String? = nil, size: Int64 = 1) -> Material {
        Material(device: device, at: t0, path: path, hash: hash, size: size, role: MaterialRole(path: path), status: .classified)
    }

    @Test func registersNewFilesByFolderRole() throws {
        let scanned = [
            ScannedEntry(path: "Lectures/05_Matchings.pdf", size: 10),
            ScannedEntry(path: "Syllabus.pdf", size: 20),
            ScannedEntry(path: "Assignments/Project01/robot", isFolder: true),
        ]
        let result = try MaterialTracking.reconcile(
            [], with: scanned, io: io(hashes: ["Lectures/05_Matchings.pdf": "h1"]), device: device, now: t1)

        let lecture = try #require(result.first { $0.path == "Lectures/05_Matchings.pdf" })
        #expect(lecture.role == .lecture && lecture.status == .classified && lecture.hash == "h1" && lecture.createdAt == t1)
        let stray = try #require(result.first { $0.path == "Syllabus.pdf" })
        #expect(stray.role == nil && stray.status == .unclassified)
        let project = try #require(result.first { $0.isFolder })
        #expect(project.role == .assignment && project.hash == nil)
    }

    // 제안을 미리 실행한 사본과 승인한 앱의 폴더는 다른 파일이 하나 더 있을 수 있다. 그래도 제안이 만든 파일의 ID는 같아야
    // 뒤의 제안이 그 자료를 찾는다.
    @Test func aProposedFileKeepsItsIDBesideAnotherNewFile() throws {
        let seed = UUID()
        func register(_ paths: [String]) throws -> UUID? {
            try NewID.seeded(by: seed) {
                try MaterialTracking.reconcile([], with: paths.map { ScannedEntry(path: $0, size: 1) }, io: io(), device: device, now: t1)
            }.first { $0.path == "Study/Summary.pdf" }?.id
        }
        let staged = try register(["Study/Summary.pdf"])
        #expect(staged != nil)
        #expect(try register(["Lectures/00_Extra.pdf", "Study/Summary.pdf"]) == staged)
    }

    @Test func unchangedFilesAreNotTouched() throws {
        let m = material("Lectures/01_Intro.pdf", hash: "h")
        let result = try MaterialTracking.reconcile([m], with: [.init(path: m.path, size: 1)], io: io(), device: device, now: t1)
        #expect(result == [m])
    }

    @Test func followsBookmarkAndAdoptsNewFolderRole() throws {
        let m = material("Syllabus.pdf")
        let result = try MaterialTracking.reconcile(
            [m], with: [.init(path: "Lectures/01_Intro.pdf", size: 1)],
            io: io(bookmarks: [m.id: "Lectures/01_Intro.pdf"]), device: device, now: t1
        )
        #expect(result.count == 1)
        #expect(result[0].id == m.id && result[0].path == "Lectures/01_Intro.pdf" && result[0].role == .lecture)
        #expect(result[0].updatedAt == t1 && result[0].updatedBy == device)
    }

    @Test func fallsBackToContentHash() throws {
        let m = material("Lectures/old.pdf", hash: "same", size: 5)
        let scanned: [ScannedEntry] = [.init(path: "Lectures/a.pdf", size: 5), .init(path: "Lectures/b.pdf", size: 5)]
        let result = try MaterialTracking.reconcile(
            [m], with: scanned, io: io(hashes: ["Lectures/a.pdf": "other", "Lectures/b.pdf": "same"]), device: device, now: t1
        )
        #expect(result.first { $0.id == m.id }?.path == "Lectures/b.pdf")
        #expect(result.count == 2)
    }

    @Test func missingKeepsLinksAndRecovers() throws {
        var m = material("Lectures/01_Intro.pdf", hash: "h")
        m.unitIds = [UUID()]
        let gone = try MaterialTracking.reconcile([m], with: [], io: io(), device: device, now: t1)
        #expect(gone[0].status == .missing && gone[0].unitIds == m.unitIds)

        let back = try MaterialTracking.reconcile(gone, with: [.init(path: m.path, size: 1)], io: io(), device: device, now: t1)
        #expect(back[0].status == .classified)
    }

    @Test func replacedInPlaceRehashes() throws {
        let m = material("Lectures/01_Intro.pdf", hash: "old", size: 1)
        let result = try MaterialTracking.reconcile(
            [m], with: [.init(path: m.path, size: 2)], io: io(hashes: [m.path: "new"]), device: device, now: t1
        )
        #expect(result[0].hash == "new" && result[0].size == 2)
    }

    @Test func linksTexToSameNamedPDF() throws {
        let scanned: [ScannedEntry] = [.init(path: "Exams/Midterm/Problems.pdf"), .init(path: "Exams/Midterm/Problems.tex")]
        let result = try MaterialTracking.reconcile([], with: scanned, io: io(), device: device, now: t1)
        let pdf = try #require(result.first { $0.path.hasSuffix(".pdf") })
        #expect(result.first { $0.path.hasSuffix(".tex") }?.sourceOf == pdf.id)
    }

    @Test func aMovedTexLinksToThePDFBesideItNow() throws {
        let scanned: [ScannedEntry] = [.init(path: "Exams/Midterm/Problems.pdf"), .init(path: "Exams/Midterm/Problems.tex")]
        var linked = try MaterialTracking.reconcile([], with: scanned, io: io(), device: device, now: t1)
        let i = try #require(linked.firstIndex { $0.path.hasSuffix(".tex") })
        linked[i].path = "HW/hw.tex"
        let moved = try MaterialTracking.reconcile(
            linked, with: [.init(path: "Exams/Midterm/Problems.pdf"), .init(path: "HW/hw.tex"), .init(path: "HW/hw.pdf")],
            io: io(), device: device, now: t1
        )
        let pdf = try #require(moved.first { $0.path == "HW/hw.pdf" })

        #expect(moved.first { $0.path == "HW/hw.tex" }?.sourceOf == pdf.id)
        #expect(moved.builtPDF(of: moved[i])?.id == pdf.id)
    }

    @Test func linksTexToItsPDFIgnoringCase() throws {
        let scanned: [ScannedEntry] = [.init(path: "HW/hw.PDF"), .init(path: "HW/hw.TEX")]
        let result = try MaterialTracking.reconcile([], with: scanned, io: io(), device: device, now: t1)
        let pdf = try #require(result.first { $0.path.hasSuffix(".PDF") })
        #expect(result.first { $0.path.hasSuffix(".TEX") }?.sourceOf == pdf.id)
    }

    @Test func aListShowsATexAndItsPDFAsOne() throws {
        let scanned: [ScannedEntry] = [
            .init(path: "Study/Summary.tex"), .init(path: "Study/Summary.pdf"), .init(path: "Study/Other.pdf"),
            .init(path: "HW/Summary.pdf"),
        ]
        let result = try MaterialTracking.reconcile([], with: scanned, io: io(), device: device, now: t1)
        #expect(Set(result.withoutBuiltPDFs().map(\.path)) == ["Study/Summary.tex", "Study/Other.pdf", "HW/Summary.pdf"])
        let tex = try #require(result.first { $0.path == "Study/Summary.tex" })
        #expect(result.builtPDFsHidden().mapValues(\.path) == [tex.id: "Study/Summary.pdf"])

        #expect(result.filter { $0.path.hasSuffix(".pdf") }.withoutBuiltPDFs().count == 3)
        #expect(result.filter { $0.path.hasSuffix(".tex") }.builtPDFsHidden().isEmpty)

        var gone = result
        let i = try #require(gone.firstIndex { $0.path == "Study/Summary.pdf" })
        gone[i].status = .missing
        #expect(gone.withoutBuiltPDFs().contains { $0.path == "Study/Summary.pdf" })
        #expect(gone.builtPDFsHidden().isEmpty)
    }
}
