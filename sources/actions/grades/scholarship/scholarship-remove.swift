import FolioDomain
import FolioStorage
import Foundation

@Action(
    "scholarship rm", "장학금 지우기", effect: .removes, confirm: "장학금 '{name}'과(와) 그 유지 조건을 지웁니다.",
    done: "장학금 '{name}'을(를) 지웠습니다", examples: [#"folio scholarship rm "국가우수장학금(이공계)" --dry-run"#], phrases: ["장학금 삭제"])
public struct ScholarshipRemove {
    /// 장학금 이름
    @Arg var name: String

    public func run(_ ctx: ActionContext) throws {
        try ctx.editTranscript { t in
            guard t.scholarships.contains(where: { $0.name == name }) else {
                throw ActionError.notFound(String(localized: .errorNotFoundScholarship(name)))
            }
            t.scholarships.removeAll { $0.name == name }
        }
    }
}
