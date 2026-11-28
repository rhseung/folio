import FolioCore
import Foundation

// 정리 노트의 정리류 블록 하나를 증명 문제로 읽은 것이다(#577). 블록이 문제이고 바로 뒤의 증명 블록이 풀이다. 글은 문제의 글과
// 같은 LaTeX 본문이다. 노트 파일을 읽어야 알 수 있어서 액션 층이 읽어 넘긴다.
public struct NoteTheorem: Sendable, Equatable {
    // 문제의 번호 자리에 쓰는 이름이다("Theorem 4.1 Gale–Shapley"). 노트 안에서 겹치지 않는다.
    public var name: String
    public var statement: String
    public var proof: String?

    public init(name: String, statement: String, proof: String? = nil) {
        self.name = name
        self.statement = statement
        self.proof = proof
    }

    // 묶음과 문제의 ID는 노트와 블록의 이름에서 정해진다. 문제집 만들기의 목록은 묶음을 쓰기 전에 문제를 보이는데, 그때 고른
    // 문제가 쓴 뒤의 문제와 같은 ID여야 한다. 블록의 이름을 바꾸면 다른 문제가 된다.
    public static func setID(note: UUID) -> UUID { ContentHash.uuid(of: "theorems/\(note.uuidString)") }  // strings: data, ID를 만드는 글

    public static func problemID(note: UUID, name: String) -> UUID {
        ContentHash.uuid(of: "theorem/\(note.uuidString)/\(name)")  // strings: data, ID를 만드는 글
    }
}

extension CourseFile {
    public func theoremSet(of note: UUID) -> ProblemSet? { problemSets.first { $0.source == .note && $0.noteId == note } }

    // 노트의 정리 묶음을 지금의 정리류 블록에 맞춘다. 글, 풀이, 단원은 노트를 따라가고, 노트에 증명이 없는 정리에 Claude가 써 둔
    // 풀이와 사용자가 고친 칸 크기, 영어로 옮긴 글은 지킨다. 글이나 풀이가 바뀐 정리의 영어 글은 해시가 달라져 쓰이지 않고
    // (`Problem.currentEnglish`), 블록을 되돌리면 다시 쓰인다. 블록이 하나도 없으면 묶음을 없앤다. 바뀐 것이 없으면 파일을
    // 건드리지 않는다.
    public mutating func syncTheorems(_ theorems: [NoteTheorem], of note: UUID, by device: DeviceID, at date: Date) {
        guard let entry = notes.first(where: { $0.id == note }) else { return }
        let old = theoremSet(of: note)
        guard !theorems.isEmpty else {
            if let old { problemSets.removeAll { $0.id == old.id } }
            return
        }
        let problems = theorems.map { theorem in
            var p = old?.problems.first { $0.number == theorem.name } ?? Problem(number: theorem.name)
            p.id = NoteTheorem.problemID(note: note, name: theorem.name)
            p.text = theorem.statement
            p.format = .written
            p.kind = .proof
            p.unitIds = entry.unitIds
            if let proof = theorem.proof { p.solution = proof }
            return p
        }
        guard var set = old else {
            problemSets.append(
                ProblemSet(
                    id: NoteTheorem.setID(note: note), device: device, at: date, title: entry.title, source: .note, noteId: note,
                    problems: problems))
            return
        }
        guard set.problems != problems || set.title != entry.title else { return }
        set.problems = problems
        set.title = entry.title
        set.touch(by: device, at: date)
        if let i = problemSets.firstIndex(where: { $0.id == set.id }) { problemSets[i] = set }
    }
}
