import FolioCore
import Foundation

// 문제집 만들기의 고르기다(#577). 화면은 켠 재료와 뺀 문제만 바꾸고, 목록에 어떤 문제가 어떤 차례로 뜨는지는 여기서 정한다.
// 목록은 그 노트 범위(노트에 이은 단원과 그 하위 단원)의 문제 가운데 이 종류의 문제다. 처음에는 켠 재료의 문제가 모두 들어 있고
// 사용자가 뺀다.
public struct BookletPick: Sendable, Equatable {
    public struct Row: Sendable, Equatable, Identifiable {
        public var record: CourseStudy.ProblemRecord
        public var source: BookletSource
        public var set: String
        // 지문의 이름과 문제 번호다("Warm-up", "W1").
        public var path: [String]
        public var picked: Bool
        // 문제집에 찍힐 글이다. 노트의 정리는 옮긴 영어 글이고, 아직 옮기지 않았으면 노트의 글이다.
        public var text: String
        // 만들 때 영어로 옮겨야 하는 노트의 정리다. 옮기지 못하면 이 문제를 넣은 문제집은 만들지 않는다.
        public var needsEnglish: Bool
        public var id: UUID { record.problem.id }
    }

    public struct SourceRow: Sendable, Equatable, Identifiable {
        public var source: BookletSource
        // 이 재료에서 문제가 나온 묶음의 제목이다.
        public var sets: [String]
        public var count: Int
        public var isOn: Bool
        public var id: BookletSource { source }
    }

    public var note: UUID
    public var kind: ProblemKind
    public var sources: Set<BookletSource>
    public var dropped: Set<UUID>

    public init(note: UUID, kind: ProblemKind, sources: Set<BookletSource> = Set(BookletSource.defaults), dropped: Set<UUID> = []) {
        self.note = note
        self.kind = kind
        self.sources = sources
        self.dropped = dropped
    }

    // 이미 만든 문제집을 다시 고를 때는 그때 켠 재료와 넣은 문제에서 시작한다. 그 뒤에 생긴 문제는 빠진 채로 뜨고 사용자가 넣는다.
    public init(_ booklet: Booklet, in study: CourseStudy) {
        self.init(note: booklet.noteId, kind: booklet.kind, sources: Set(booklet.sources))
        let kept = Set(booklet.problems)
        dropped = Set(rows(in: study).map(\.id).filter { !kept.contains($0) })
    }

    // 모든 재료의 후보다. 노트의 정리가 맨 앞이고, 그 뒤는 재료의 차례와 묶음이 과목에 들어온 차례, 문제지의 차례다. 문제집 PDF도
    // 이 차례로 찍는다.
    public func candidates(in study: CourseStudy) -> [Row] {
        let covered = study.file.bookletNotes(of: note, kind: kind)
        let entries = study.file.notes.filter { covered.contains($0.id) }
        guard !entries.isEmpty else { return [] }
        let scope = entries.flatMap(\.unitIds).reduce(into: Set<UUID>()) { $0.formUnion(UnitTree.subtree(of: $1, in: study.file.units)) }
        let sets = study.file.problemSets.enumerated().filter { _, set in set.source != .note || set.noteId.map(covered.contains) == true }
            .sorted { a, b in
                let (ra, rb) = (rank(a.element), rank(b.element))
                return ra != rb ? ra < rb : a.offset < b.offset
            }
            .map(\.element)
        return sets.flatMap { set -> [Row] in
            let tree = ProblemTree(set)
            let source = BookletSource(set.source)
            return study.problems(inSet: set.id).filter { r in
                r.problem.bookletKind == kind && (set.source == .note || !scope.isDisjoint(with: r.problem.unitIds))
            }
            .map { r in
                Row(
                    record: r, source: source, set: set.title, path: tree.path(to: r.problem.id),
                    picked: sources.contains(source) && !dropped.contains(r.problem.id), text: set.printed(r.problem).text,
                    needsEnglish: set.needsEnglish(r.problem))
            }
        }
    }

    private func rank(_ set: ProblemSet) -> Int {
        set.source == .note ? -1 : BookletSource.allCases.firstIndex(of: BookletSource(set.source)) ?? 0
    }

    // 목록에 뜨는 문제다. 끈 재료의 문제는 뜨지 않는다.
    public func rows(in study: CourseStudy) -> [Row] { candidates(in: study).filter { sources.contains($0.source) } }

    public func picked(in study: CourseStudy) -> [UUID] { candidates(in: study).filter(\.picked).map(\.id) }

    public func sourceRows(in study: CourseStudy) -> [SourceRow] {
        let all = candidates(in: study)
        return BookletSource.allCases.compactMap { source in
            let rows = all.filter { $0.source == source }
            guard source.isAlwaysListed || !rows.isEmpty else { return nil }
            let sets = rows.map(\.set).reduce(into: [String]()) { if !$0.contains($1) { $0.append($1) } }
            return SourceRow(source: source, sets: sets, count: rows.count, isOn: sources.contains(source))
        }
    }

    public mutating func toggle(_ source: BookletSource) {
        if sources.contains(source) { sources.remove(source) } else { sources.insert(source) }
    }

    public mutating func toggle(_ problem: UUID) {
        if dropped.contains(problem) { dropped.remove(problem) } else { dropped.insert(problem) }
    }
}
