import FolioCore
import Foundation

// 노트의 정리에서 온 증명 문제를 문제집에 찍는 영어 글이다. 문제집의 문제와 풀이는 영어로 쓰는데(#577), 정리 노트의 정리와 증명은
// 한국어다. 문제의 글과 풀이(`Problem.text`, `solution`)는 노트의 블록을 따라가야 해서 그대로 두고, 옮긴 글을 옆에 둔다.
public struct ProblemEnglish: Codable, Sendable, Equatable {
    // 칸 머리의 번호 자리에 찍는 정리의 영어 이름이다("Theorem 4.1 Stable Matchings Exist"). 블록의 이름(`Problem.number`)은
    // 한국어이거나 출처가 붙어 있어 그대로 찍지 않는다. 이름이 생기기 전에 옮긴 글에는 없고, 그런 글은 쓰지 않고 다시 옮긴다.
    public var name: String?
    public var text: String
    // 문제에 풀이가 없으면 비어 있다. 옮기기는 노트에 없는 증명을 새로 쓰지 않는다.
    public var solution: String?
    // 옮긴 글과 풀이의 해시다(`Problem.englishSource`). 지금 문제의 값과 다르면 예전 블록을 옮긴 글이라 쓰지 않고 다시 옮긴다.
    public var source: String

    public init(name: String? = nil, text: String, solution: String? = nil, source: String) {
        self.name = name
        self.text = text
        self.solution = solution
        self.source = source
    }

    // 문제집의 머리(표지, 절 제목, 칸 머리)에 찍는 영어 이름으로 받을 수 있는 글이다. 한 줄로 모으고, 비었거나 한글이 남아 있으면
    // 받지 않는다. 한글이 남은 이름을 받으면 옮긴 것으로 쳐서 한국어 글자가 PDF에 찍힌다.
    public static func heading(_ text: String) -> String? {
        let line = text.split(whereSeparator: \.isWhitespace).joined(separator: " ")
        return line.isEmpty || NoteFigure.hasHangul(line) ? nil : line
    }

    // 문제집을 만들 때 영어로 옮길 정리 하나다. 옮기는 동안 노트가 바뀌어도 어느 글을 옮겼는지 알도록 그때의 해시를 함께 든다.
    public struct Job: Sendable, Equatable, Identifiable {
        // 문제의 ID다.
        public var id: UUID
        public var set: UUID
        // 노트에 쓴 정리의 이름이다("Theorem 1 Hall (교재 3.1.11)"). 영어 이름은 이 이름에서 옮긴다.
        public var number: String
        public var text: String
        public var solution: String?
        public var source: String

        public init(id: UUID, set: UUID, number: String, text: String, solution: String? = nil, source: String) {
            self.id = id
            self.set = set
            self.number = number
            self.text = text
            self.solution = solution
            self.source = source
        }
    }

    // 고른 문제 가운데 아직 영어 글이 없는 노트의 정리다. 차례는 문제집에 찍히는 차례다. 하나라도 남아 있으면 문제집을 만들지
    // 않는다. 만들면 그 정리의 한국어 글이 PDF에 찍히기 때문이다. 과제와 족보에서 뽑은 문제는 뽑을 때 영어로 옮겨 써서 여기 없다.
    public static func jobs(sets: [ProblemSet], picked: Set<UUID>) -> [Job] {
        sets.flatMap { set in
            set.problems.filter { picked.contains($0.id) && set.needsEnglish($0) }.map { p in
                Job(id: p.id, set: set.id, number: p.number, text: p.text, solution: p.writtenSolution, source: p.englishSource)
            }
        }
    }
}

extension Problem {
    var writtenSolution: String? {
        let written = (solution ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        return written.isEmpty ? nil : written
    }

    // 영어 글이 무엇을 옮긴 것인지 가르는 값이다. 정리 문제의 글과 풀이는 노트의 블록을 따라가므로(`CourseFile.syncTheorems`)
    // 블록을 고치면 달라진다. 노트에 증명이 없는 정리에 풀이를 새로 써도 달라진다. 그 풀이도 풀이집에 찍히기 때문이다.
    public var englishSource: String {
        ContentHash.of(text.trimmingCharacters(in: .whitespacesAndNewlines) + "\u{0}" + (writtenSolution ?? ""))
    }

    // 지금의 글과 풀이를 옮긴 영어 글이다. 블록이 바뀌기 전의 글과, 풀이가 있는데 풀이를 옮기지 않은 글, 찍을 영어 이름이 없는
    // 글은 쓰지 않는다.
    public var currentEnglish: ProblemEnglish? {
        guard let english, english.source == englishSource, ProblemEnglish.heading(english.name ?? "") != nil,
            !english.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        else { return nil }
        let solved = !(english.solution ?? "").trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        return writtenSolution == nil || solved ? english : nil
    }

    // 옮긴 글을 이 문제의 영어 글로 만든다. 이름을 받을 수 없거나(`ProblemEnglish.heading`), 진술이 비었거나, 풀이가 있는 문제인데
    // 풀이를 옮기지 않았으면 nil이다. 풀이가 없는 문제에 온 풀이는 버린다. `source`는 옮긴 쪽이 읽은 글의 해시이고, 빼면 지금의
    // 글이다.
    public func english(name: String, text: String, solution: String?, source: String? = nil) -> ProblemEnglish? {
        let text = text.trimmingCharacters(in: .whitespacesAndNewlines)
        let solution = (solution ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        guard let name = ProblemEnglish.heading(name), !text.isEmpty, writtenSolution == nil || !solution.isEmpty else { return nil }
        return ProblemEnglish(
            name: name, text: text, solution: writtenSolution == nil ? nil : solution, source: source ?? englishSource)
    }
}

extension ProblemSet {
    // 영어 글은 노트의 정리 묶음에만 둔다. 다른 묶음의 문제는 글이 이미 문제집에 찍는 영어 글이다.
    public var holdsEnglish: Bool { source == .note }

    public func needsEnglish(_ problem: Problem) -> Bool { holdsEnglish && problem.currentEnglish == nil }

    // 문제집에 찍는 문제다. 노트의 정리는 옮긴 영어 이름과 글, 풀이로 찍는다. 채점 요청의 이름표도 이 문제의 번호로 만들어야 찍힌
    // 칸 머리와 같다. 영어 글이 없는 정리는 노트의 글 그대로 돌려주지만, 그런 문제가 든 문제집은 만들지 않는다
    // (`ProblemEnglish.jobs`).
    public func printed(_ problem: Problem) -> Problem {
        guard holdsEnglish, let english = problem.currentEnglish, let name = ProblemEnglish.heading(english.name ?? "") else {
            return problem
        }
        var printed = problem
        printed.number = name
        printed.text = english.text
        printed.solution = english.solution
        return printed
    }

    // 문제집의 절 제목과 칸 머리에 찍는 묶음 이름이다. 사용자가 지은 이름(과제, 족보)은 그대로 찍는다. 노트의 정리 묶음은 이름이
    // 노트의 제목이라 그 노트의 영어 제목을 찍고, 영어 제목이 없으면 nil이다. 그런 묶음이 든 문제집은 만들지 않는다
    // (`NoteEnglishTitle.jobs`).
    public func printedTitle(notes: [NoteEntry]) -> String? {
        guard holdsEnglish else { return title }
        return notes.first { $0.id == noteId }?.currentEnglishTitle
    }
}
