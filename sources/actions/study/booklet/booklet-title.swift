import FolioCore
import FolioDomain
import FolioStorage
import Foundation

@Action(
    "booklet title", "정리 노트의 제목을 영어로 옮긴 제목 쓰기. 문제집 PDF에는 노트의 제목 대신 이 제목이 찍힌다",
    discussion:
        "문제집의 문제와 머리는 영어로 찍는다. 노트의 영어 제목은 그 노트의 문제집 표지와, 노트의 정리가 든 문제집의 절 제목과 칸 머리에 찍힌다. 인명과 용어는 원어 그대로 두고(기말 02 Tutte와 Petersen 정리: Final 02 Tutte's and Petersen's Theorems) 한글이 남은 제목은 받지 않는다. 노트의 파일 이름과 앱, 목록의 제목은 바뀌지 않는다. 노트의 이름을 바꾸면 이 제목은 예전 이름의 것이 되어 쓰이지 않으므로 다시 쓴다. 영어 제목이 없으면 정리가 든 문제집은 booklet make가 만들지 않고 알리며, 정리가 없는 문제집은 표지에 제목을 빼고 만든다. 지금 값은 booklet show가 보인다.",
    done: "노트 '{note}'의 영어 제목을 썼습니다",
    examples: [#"folio booklet title "EC4207/매칭 정리" "Final 01 Matchings""#],
    phrases: ["노트 영어 제목", "문제집 제목 영어로", "노트 제목 번역"], panel: true)
public struct BookletTitle {
    @Arg var course: Course.ID
    /// 정리 노트
    @Arg var note: Note.ID
    /// 문제집에 찍을 영어 제목(Final 02 Hall's Theorem)
    @Arg var title: String
    /// 옮긴 노트 제목. 빼면 지금 제목을 옮긴 것으로 적는다
    @Hidden var source: String?

    public func run(_ ctx: ActionContext) throws {
        try ctx.edit(course) { f in
            let i = try index(note, in: f.notes, .valueNote)
            guard let english = f.notes[i].englishTitle(title, source: source) else {
                throw ActionError.rule(String(localized: .errorBookletTitleEnglish))
            }
            guard f.notes[i].englishTitle != english else { return }
            f.notes[i].englishTitle = english
            f.notes[i].touch(by: ctx.device, at: ctx.now)
        }
    }
}
