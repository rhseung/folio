import FolioCore
import Foundation

// 그대로 기억할 것(정의, 정리의 내용, 공식)을 담는 개념 카드다. 푸는 연습은 문제가 맡는다.
public struct StudyCard: Entity {
    public var id: UUID
    public var createdAt: Date
    public var updatedAt: Date
    public var updatedBy: DeviceID

    public var unitId: UUID
    public var kind: CardKind
    // 마크다운이고 수식은 LaTeX다. 참·거짓 카드와 객관식 카드는 앞이 물음이고 뒤가 답을 고른 뒤에 보이는 이유 한 줄이다.
    public var front: String
    public var back: String
    // 참·거짓 카드의 답이다. 다른 카드에는 없다.
    public var answer: Bool?
    // 객관식 카드의 보기와 정답 보기의 차례(0부터)다. 다른 카드에는 둘 다 없다. 보기는 적은 차례 그대로 보이므로 정답의 자리는 쓰는
    // 쪽이 정한다.
    public var options: [String]?
    public var correct: Int?
    public var source: CardSource
    public var materialId: UUID?
    public var page: Int?
    public var noteId: UUID?
    // 카드를 이은 노트의 절이다. 노트 링크의 `#제목`과 같은 값(`NoteOutline`의 anchor)이라, 제목을 고치거나 지우면 찾지 못하고
    // 카드는 노트에만 이어진 것으로 본다.
    public var noteSection: String?
    public var noteBlockId: String?
    // 카드를 만들 때 원본 블록의 해시다. 블록이 바뀌면 "원본 변경됨"을 보인다.
    public var noteBlockHash: String?

    public init(
        id: UUID = NewID.make("study-card"), device: DeviceID, at date: Date, unitId: UUID, kind: CardKind = .flip, front: String,
        back: String,
        answer: Bool? = nil, options: [String] = [], correct: Int? = nil, source: CardSource = .manual
    ) {
        self.id = id
        self.createdAt = date
        self.updatedAt = date
        self.updatedBy = device
        self.unitId = unitId
        self.kind = kind
        self.front = front
        self.back = back
        self.answer = kind == .trueFalse ? answer : nil
        self.options = kind == .choice ? options : nil
        self.correct = kind == .choice ? correct : nil
        self.source = source
    }

    public init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decodeIfPresent(UUID.self, forKey: .id) ?? UUID()
        createdAt = try c.decodeIfPresent(Date.self, forKey: .createdAt) ?? .distantPast
        updatedAt = try c.decodeIfPresent(Date.self, forKey: .updatedAt) ?? .distantPast
        updatedBy =
            try c.decodeIfPresent(DeviceID.self, forKey: .updatedBy) ?? DeviceID(uuid: (0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0))
        unitId = try c.decode(UUID.self, forKey: .unitId)
        // 형식이 생기기 전의 카드는 앞뒤 카드다.
        kind = try c.decodeIfPresent(CardKind.self, forKey: .kind) ?? .flip
        front = try c.decode(String.self, forKey: .front)
        back = try c.decode(String.self, forKey: .back)
        answer = try c.decodeIfPresent(Bool.self, forKey: .answer)
        options = try c.decodeIfPresent([String].self, forKey: .options)
        correct = try c.decodeIfPresent(Int.self, forKey: .correct)
        source = try c.decodeIfPresent(CardSource.self, forKey: .source) ?? .manual
        materialId = try c.decodeIfPresent(UUID.self, forKey: .materialId)
        page = try c.decodeIfPresent(Int.self, forKey: .page)
        noteId = try c.decodeIfPresent(UUID.self, forKey: .noteId)
        noteSection = try c.decodeIfPresent(String.self, forKey: .noteSection)
        noteBlockId = try c.decodeIfPresent(String.self, forKey: .noteBlockId)
        noteBlockHash = try c.decodeIfPresent(String.self, forKey: .noteBlockHash)
    }
}

extension StudyCard {
    // 넘긴 결과다. 참·거짓 카드는 고른 답이 맞으면 앎이고 틀리면 모름이다. 답이 없는 카드에 고른 답은 맞힌 것이 아니다.
    public func knows(picking picked: Bool) -> Bool { answer == picked }

    public var correctOption: String? {
        guard let options, let correct, options.indices.contains(correct) else { return nil }
        return options[correct]
    }

    // 객관식 카드에서 고른 보기가 정답인지다.
    public func knows(option: Int) -> Bool { correct == option }

    // 객관식 카드가 저장될 수 있는 모양인지다. 보기는 2개에서 5개이고, 비거나 겹치는 보기가 없으며, 정답이 그 가운데 하나다.
    // 넘겨 볼 때 번호 키로 고르므로 보기 수에 위 끝이 있다.
    public static let optionCount = 2...5
    public var hasValidOptions: Bool {
        guard kind == .choice else { return options == nil && correct == nil }
        guard let options, let correct else { return false }
        return Self.validOptions(options, correct: correct)
    }

    public static func validOptions(_ options: [String], correct: Int) -> Bool {
        let trimmed = options.map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
        return optionCount.contains(options.count) && options.indices.contains(correct) && !trimmed.contains("")
            && Set(trimmed).count == trimmed.count
    }

    // 카드의 출처로 가는 노트 링크다. 카드를 만든 블록이 노트에 남아 있으면 그 블록이고, 없으면 카드를 이은 절이다. 블록과 절은
    // 노트 파일을 읽어야 알 수 있어서 부르는 쪽이 넘긴다. 지워지거나 이름이 바뀐 블록과 절을 가리키면 노트가 열리기만 하고 그
    // 자리로 가지 않으므로, 찾지 못하면 노트의 처음을 연다. 노트에 잇지 않은 카드는 nil이다.
    public func sourceLink(blocks: Set<String>, sections: [String]) -> AppLink? {
        guard let noteId else { return nil }
        if let noteBlockId, blocks.contains(noteBlockId) { return AppLink(.note, noteId, anchor: .block(noteBlockId)) }
        if let noteSection, sections.contains(noteSection) { return AppLink(.note, noteId, anchor: .heading(noteSection)) }
        return AppLink(.note, noteId)
    }

    // 앞뒤 공백만 다른 블록은 같은 블록이다. 편집기가 줄 끝 공백을 지우거나 블록 뒤에 빈 줄을 더해도 "원본 변경됨"이 뜨지 않게 한다.
    public static func blockHash(_ source: String) -> String { ContentHash.of(source.trimmingCharacters(in: .whitespacesAndNewlines)) }

    // 원본 블록을 찾지 못해도(블록을 지웠거나 블록 ID를 바꿨다) 바뀐 것이다. 노트 블록에서 만들지 않은 카드는 바뀌지 않는다.
    public func sourceChanged(block: String?) -> Bool {
        guard let noteBlockHash else { return false }
        return block.map { Self.blockHash($0) != noteBlockHash } ?? true
    }
}

extension CourseFile {
    // 카드를 이은 노트가 지금 과목에 있는지다. 노트를 지워도 카드의 `noteId`는 남으므로, 열 출처가 있는지는 카드가 아니라 노트
    // 목록으로 판단한다. 카드만 보면 지운 노트를 여는, 눌러도 아무 일이 없는 항목이 뜬다.
    public func hasSource(_ card: StudyCard) -> Bool {
        guard let note = card.noteId else { return false }
        return notes.contains { $0.id == note }
    }
}
