import FolioCore
import FolioDomain
import FolioFixtures
import FolioStorage
import Foundation
import Testing

struct FolderReadingTests {
    let gist: GISTStore

    // 표준 픽스처에는 transcript.json만 있다.
    init() throws {
        gist = GISTStore(url: try Fixture.standard.copyToTemp())
        try gist.save(StoredDocument(new: Catalog(codes: [CourseCode(device: UUID(), at: .now, prefix: "EC")])))
        try gist.save(StoredDocument(new: Settings(classMinutes: 50)))
    }

    func graphTheory() throws -> CourseStore {
        try #require(try gist.courseStores().first { $0.url.lastPathComponent == "EC4207 그래프 이론" })
    }

    @Test func readsEveryDocumentAndCourse() throws {
        let reading = gist.read()
        #expect(reading.transcript == (try gist.loadTranscript().model))
        #expect(reading.catalog?.codes.map(\.prefix) == ["EC"])
        #expect(reading.settings?.classMinutes == 50)
        let courses = try #require(reading.courses)
        #expect(courses.map(\.store.url) == (try gist.courseStores().map(\.url)))
        #expect(courses.allSatisfy { $0.document != nil && $0.studyEvents != nil && $0.conflicts == .none })
        #expect(reading.waiting.isEmpty)
        #expect(reading.failures.isEmpty)
    }

    @Test func aFolderWithoutSharedFilesReadsAsNew() throws {
        for file in [gist.transcriptURL, gist.catalogURL, gist.settingsURL] { try? FileManager.default.removeItem(at: file) }
        let reading = gist.read()
        #expect(reading.transcript == Transcript())
        #expect(reading.catalog == Catalog())
        #expect(reading.settings == Settings())
        #expect(reading.failures.isEmpty)
    }

    // 읽으면 내려받을 때까지 멈추는 파일은 읽지 않고, 빈 값으로 대신 읽지도 않는다.
    @Test func filesStillInICloudAreLeftUnreadNotReadAsEmpty() throws {
        let course = try graphTheory()
        let away: Set<URL> = [gist.transcriptURL, gist.catalogURL, course.courseFileURL]
        var asked: [URL] = []
        let reading = gist.read { url in
            asked.append(url)
            return away.contains(url)
        }
        #expect(reading.transcript == nil)
        #expect(reading.catalog == nil)
        #expect(reading.settings != nil)
        let courses = try #require(reading.courses)
        #expect(courses.count == (try gist.courseStores().count))
        #expect(courses.filter { $0.document == nil }.map(\.store.url) == [course.url])
        #expect(Set(reading.waiting) == away)
        #expect(reading.failures.isEmpty)
        #expect(away.isSubset(of: asked))
    }

    // 다른 기기의 기록이 아직 내려오지 않았으면 모자란 목록을 보이지 않고, 전에 보이던 것을 두게 한다.
    @Test func changesAreReadFromEveryDevicesLogOrNotAtAll() throws {
        let event = HistoryEvent(command: "score add", title: "점수", source: .remote, edits: [], undoes: nil)
        for _ in 0..<2 { try gist.log.append(event, device: UUID(), at: .now) }
        try gist.log.append(PageViewEvent(materialId: UUID(), page: 1), device: UUID(), at: .now)
        #expect(gist.read().changes?.count == 2)
        let away = try #require(try gist.log.files().first)
        let reading = gist.read { $0 == away }
        #expect(reading.changes == nil)
        #expect(reading.waiting.contains(away))
    }

    @Test func aStudyRecordStillInICloudLeavesThatCoursesRecordsUnread() throws {
        let course = try graphTheory()
        let before = try course.log.readAll().count
        try course.log.append(PageViewEvent(materialId: UUID(), page: 1), device: UUID(), at: .now)
        try course.log.append(PageViewEvent(materialId: UUID(), page: 2), device: UUID(), at: .now)
        let away = try #require(try course.log.files().first)
        let reading = gist.read { $0 == away }
        let read = try #require(reading.courses?.first { $0.store.url == course.url })
        #expect(read.document != nil)
        #expect(read.studyEvents == nil)
        #expect(reading.waiting == [away])
        #expect(gist.read().courses?.first { $0.store.url == course.url }?.studyEvents?.count == before + 2)
    }

    @Test func anUnreadableFileIsReportedAndLeftUnread() throws {
        let course = try graphTheory()
        try Data("{".utf8).write(to: course.courseFileURL)
        try Data("{".utf8).write(to: gist.catalogURL)
        let reading = gist.read()
        #expect(reading.catalog == nil)
        #expect(reading.transcript != nil)
        #expect(reading.courses?.contains { $0.store.url == course.url } == false)
        #expect(Set(reading.failures.map(\.file)) == [StandardLayout.catalogFile, course.url.lastPathComponent])
        #expect(reading.failures.allSatisfy { $0.reason == .damaged })
        #expect(reading.waiting.isEmpty)
    }

    // 없는 공유 파일은 새 폴더의 빈 값으로 읽는다. 폴더가 없어졌을 때도 그렇게 읽으면 보이던 성적표가 빈 것으로 바뀐다.
    @Test func aGoneFolderReadsNothingRatherThanAnEmptyFolder() throws {
        try FileManager.default.removeItem(at: gist.url)
        let reading = gist.read()
        #expect(reading.courses == nil)
        #expect(reading.transcript == nil && reading.catalog == nil && reading.settings == nil)
        #expect(reading.failures.map(\.file) == [nil])
    }

    @Test(arguments: [
        ("/private/tmp/GIST", "/tmp/GIST/2026-3/EC4207 그래프 이론/Notes/a.md", "2026-3/EC4207 그래프 이론/Notes/a.md"),
        ("/tmp/GIST", "/private/tmp/GIST/.folio/settings.json", ".folio/settings.json"),
        ("/Users/me/GIST/", "/Users/me/GIST/2026-3/", "2026-3"), ("/Users/me/GIST", "/Users/me/GIST", ""),
        ("/Users/me/GIST", "/Users/me/GIST/", ""),
    ])
    func aPresentersPathIsReadAgainstTheFolder(root: String, file: String, expected: String) {
        let store = GISTStore(url: URL(filePath: root, directoryHint: .isDirectory))
        #expect(store.relativePath(of: URL(filePath: file)) == expected)
    }

    @Test(arguments: ["/Users/me/GISTS/a.md", "/Users/me", "/tmp/other/a.md"])
    func aPathOutsideTheFolderHasNoRelativePath(file: String) {
        #expect(GISTStore(url: URL(filePath: "/Users/me/GIST")).relativePath(of: URL(filePath: file)) == nil)
    }

    @Test func aFileInATemporaryFolderIsFoundUnderEitherSpelling() throws {
        let note = gist.url.appending(path: "2026-3/a.md")
        let resolved = note.resolvingSymlinksInPath()
        #expect(gist.relativePath(of: note) == "2026-3/a.md")
        #expect(gist.relativePath(of: resolved) == "2026-3/a.md")
        #expect(GISTStore(url: gist.url.resolvingSymlinksInPath()).relativePath(of: note) == "2026-3/a.md")
    }
}
