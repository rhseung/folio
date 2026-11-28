import FolioCore
import Foundation

// 정리 노트의 제목을 문제집 PDF에 찍는 영어 제목이다(#577). 문제집에 찍는 글자는 모두 영어인데 노트의 제목은 한국어다. 노트의
// 제목은 파일 이름이라 그대로 두고, 옮긴 제목을 과목 문서의 노트(`NoteEntry.englishTitle`)에 적어 둔다. 증명 문제집과 문제풀이
// 문제집, 과목의 연습 문제집이 같은 값을 읽는다.
public struct NoteEnglishTitle: Codable, Sendable, Equatable {
    public var title: String
    // 옮긴 노트 제목이다. 지금 제목과 다르면 이름을 바꾸기 전의 제목을 옮긴 것이라 쓰지 않고 다시 옮긴다.
    public var source: String

    public init(title: String, source: String) {
        self.title = title
        self.source = source
    }

    // 문제집을 만들 때 영어로 옮길 노트 제목 하나다.
    public struct Job: Sendable, Equatable, Identifiable {
        // 노트의 ID다.
        public var id: UUID
        public var title: String
        // 고른 문제에 이 노트의 정리가 있다. 제목이 절 제목과 칸 머리에 찍혀서, 옮기지 못하면 문제집을 만들지 않는다. false면
        // 표지에만 찍히는 제목이라 옮기지 못하면 제목을 빼고 만든다.
        public var required: Bool

        public init(id: UUID, title: String, required: Bool) {
            self.id = id
            self.title = title
            self.required = required
        }
    }

    // 문제집에 제목이 찍히는 노트 가운데 영어 제목이 없는 노트다. 고른 정리가 든 노트가 묶음의 차례로 먼저 오고, 정리 노트의
    // 문제집이면 표지에 찍는 그 노트(`cover`)가 뒤에 온다. 정리가 없는 문제집은 Claude 없이도 만들 수 있어야 해서 표지의 제목은
    // 옮기지 못해도 막지 않는다.
    public static func jobs(notes: [NoteEntry], sets: [ProblemSet], picked: Set<UUID>, cover: UUID? = nil) -> [Job] {
        var listed: [UUID] = []
        for set in sets where set.holdsEnglish && set.problems.contains(where: { picked.contains($0.id) }) {
            if let note = set.noteId, !listed.contains(note) { listed.append(note) }
        }
        let required = Set(listed)
        if let cover, !listed.contains(cover) { listed.append(cover) }
        return listed.compactMap { id in
            guard let entry = notes.first(where: { $0.id == id }), entry.currentEnglishTitle == nil else { return nil }
            return Job(id: id, title: entry.title, required: required.contains(id))
        }
    }
}

extension NoteEntry {
    // 지금 제목을 옮긴 영어 제목이다. 노트의 이름을 바꾸기 전에 옮긴 제목과 받을 수 없는 제목(`ProblemEnglish.heading`)은 쓰지
    // 않는다.
    public var currentEnglishTitle: String? {
        guard let englishTitle, englishTitle.source == title else { return nil }
        return ProblemEnglish.heading(englishTitle.title)
    }

    // 옮긴 제목을 이 노트의 영어 제목으로 만든다. 비었거나 한글이 남아 있으면 nil이다. `source`는 옮긴 쪽이 읽은 제목이고, 빼면
    // 지금의 제목이다.
    public func englishTitle(_ english: String, source: String? = nil) -> NoteEnglishTitle? {
        ProblemEnglish.heading(english).map { NoteEnglishTitle(title: $0, source: source ?? title) }
    }
}
