import FolioDomain
import FolioStorage
import Foundation

@Action(
    "scholarship add", "받는 장학금과 유지 조건 적기",
    discussion:
        "정규학기(봄, 가을)마다 조건을 심사한다. 평점 기준과 백분위 기준을 둘 다 주면 하나만 채워도 된다. 이수학점은 학점을 받은 과목만 센다. 미달 한도에 이르면 자격을 잃는다.",
    effect: .creates, done: "장학금 '{name}'을(를) 추가했습니다",
    examples: [#"folio scholarship add "국가우수장학금(이공계)" --min-gpa 3.5 --min-percentile 87 --min-credits 12 --max-failures 2"#],
    phrases: ["장학금 추가", "장학금 유지 조건", "계속지원 기준"])
public struct ScholarshipAdd {
    /// 장학금 이름
    @Arg var name: String
    /// 학기 평점 기준
    var minGPA: Double?
    /// 학기 백분위 기준
    var minPercentile: Double?
    /// 최소 이수학점
    var minCredits: Double?
    /// 자격을 잃는 누적 미달 횟수
    var maxFailures: Int?
    /// 메모
    var memo: String?

    public func run(_ ctx: ActionContext) throws {
        let name = name.trimmingCharacters(in: .whitespaces)
        try ctx.editTranscript { t in
            guard !name.isEmpty, !t.scholarships.contains(where: { $0.name == name }) else {
                throw ActionError.rule(String(localized: .errorScholarshipExists(name)))
            }
            t.scholarships.append(
                Scholarship(
                    name: name, minGPA: minGPA, minPercentile: minPercentile, minCredits: minCredits ?? 0, maxFailures: maxFailures,
                    memo: memo ?? ""))
        }
    }
}
