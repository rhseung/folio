import FolioCore
import Foundation

// 여러 노트의 문제풀이를 합쳐 한 문제집으로 푸는 묶음이다. 묶음은 차례가 가장 앞인 노트의 문제집에 적는다. 새 항목을 만들면 노트와
// 종류마다 문제집이 하나라는 규칙을 아는 예전 판의 앱이 그 과목을 저장하지 못한다.
public struct BookletJoined: Codable, Sendable, Equatable {
    // 함께 푸는 다른 노트다.
    public var notes: [UUID]
    // 묶기 전 이 노트의 문제집이다. 묶음을 풀면 되돌린다. 문제집이 없던 노트면 nil이다.
    public var before: Before?

    public struct Before: Codable, Sendable, Equatable {
        public var problems: [UUID]
        public var sources: [BookletSource]
        public var materialId: UUID?
        public var solutionMaterialId: UUID?
    }
}

extension Booklet {
    // 묶기만 하고 아직 만들지 않은 문제집에는 문제가 없다.
    public var isMade: Bool { joined == nil || !problems.isEmpty }
}

extension CourseFile {
    public func joinedBooklet(of note: UUID, kind: ProblemKind) -> Booklet? {
        booklets.first { b in b.kind == kind && b.joined.map { b.noteId == note || $0.notes.contains(note) } ?? false }
    }

    // 이 노트의 문제집이 다루는 노트다. 묶지 않았으면 이 노트 하나다. 지운 노트는 뺀다.
    public func bookletNotes(of note: UUID, kind: ProblemKind) -> [UUID] {
        guard let booklet = joinedBooklet(of: note, kind: kind), let joined = booklet.joined else { return [note] }
        return ([booklet.noteId] + joined.notes).filter { id in notes.contains { $0.id == id } }
    }

    public func bookletTitle(note: UUID, kind: ProblemKind) -> String {
        let covered = bookletNotes(of: note, kind: kind)
        let first = notes.first { $0.id == covered.first }?.title ?? ""
        return covered.count > 1 ? String(localized: .bookletJoinedTitle(first, covered.count - 1)) : first
    }

    // 묶기 전에 노트마다의 문제집으로 받은 채점도 묶은 문제집의 채점으로 센다. 이미 푼 문제를 다시 풀게 하지 않기 위해서다.
    func gradingRuns(of booklet: Booklet) -> Set<UUID?> {
        Set(bookletNotes(of: booklet.noteId, kind: booklet.kind).map { Booklet.id(note: $0, kind: booklet.kind) } + [booklet.id])
    }

    // 하나라도 다른 묶음에 들어 있으면 그 묶음을 먼저 푼다. 노트 하나가 두 문제집으로 채워지지 않게 하기 위해서다.
    public mutating func joinBooklets(_ notes: [UUID], kind: ProblemKind, by device: DeviceID, at date: Date) {
        for note in notes { splitBooklets(of: note, kind: kind, by: device, at: date) }
        guard let first = notes.first else { return }
        if let i = booklets.firstIndex(where: { $0.noteId == first && $0.kind == kind }) {
            let b = booklets[i]
            booklets[i].joined = BookletJoined(
                notes: Array(notes.dropFirst()),
                before: .init(
                    problems: b.problems, sources: b.sources, materialId: b.materialId, solutionMaterialId: b.solutionMaterialId))
            booklets[i].problems = []
            booklets[i].materialId = nil
            booklets[i].solutionMaterialId = nil
            booklets[i].touch(by: device, at: date)
        } else {
            var made = Booklet(device: device, at: date, noteId: first, kind: kind)
            made.joined = BookletJoined(notes: Array(notes.dropFirst()), before: nil)
            booklets.append(made)
        }
    }

    public mutating func splitBooklets(of note: UUID, kind: ProblemKind, by device: DeviceID, at date: Date) {
        guard let joined = joinedBooklet(of: note, kind: kind), let i = booklets.firstIndex(where: { $0.id == joined.id }) else { return }
        guard let before = joined.joined?.before else {
            booklets.remove(at: i)
            return
        }
        // 묶여 있는 동안 지운 자료는 가리키지 않는다.
        let there = Set(materials.map(\.id))
        let kept = { (id: UUID?) in id.flatMap { there.contains($0) ? $0 : nil } }
        let (material, solution) = (kept(before.materialId), kept(before.solutionMaterialId))
        booklets[i].joined = nil
        booklets[i].problems = before.problems
        booklets[i].sources = before.sources
        booklets[i].materialId = material
        booklets[i].solutionMaterialId = solution
        booklets[i].touch(by: device, at: date)
    }
}
