import FolioDomain
import FolioStorage
import Foundation

@Action(
    "scholarship set", "장학금의 이름과 유지 조건 바꾸기. 준 것만 바꾼다", done: "장학금 '{name}'을(를) 바꿨습니다",
    examples: [#"folio scholarship set "국가우수장학금(이공계)" --min-credits 12 --max-failures none"#],
    phrases: ["장학금 기준 바꾸기", "장학금 조건 수정"])
public struct ScholarshipSet {
    /// 장학금 이름
    @Arg var name: String
    /// 새 이름
    var rename: Patch<String>
    /// 학기 평점 기준
    var minGPA: Patch<Double?>
    /// 학기 백분위 기준
    var minPercentile: Patch<Double?>
    /// 최소 이수학점
    var minCredits: Patch<Double>
    /// 자격을 잃는 누적 미달 횟수
    var maxFailures: Patch<Int?>
    /// 메모
    var memo: Patch<String>

    public func run(_ ctx: ActionContext) throws {
        try ctx.editTranscript { t in
            guard let i = t.scholarships.firstIndex(where: { $0.name == name }) else {
                throw ActionError.notFound(String(localized: .errorNotFoundScholarship(name)))
            }
            if let new = rename.value?.trimmingCharacters(in: .whitespaces), new != name {
                guard !new.isEmpty, !t.scholarships.contains(where: { $0.name == new }) else {
                    throw ActionError.rule(String(localized: .errorScholarshipExists(new)))
                }
                t.scholarships[i].name = new
            }
            minGPA.apply(&t.scholarships[i].minGPA)
            minPercentile.apply(&t.scholarships[i].minPercentile)
            minCredits.apply(&t.scholarships[i].minCredits)
            maxFailures.apply(&t.scholarships[i].maxFailures)
            memo.apply(&t.scholarships[i].memo)
        }
    }
}
