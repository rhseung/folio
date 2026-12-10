import FolioDomain
import FolioStorage
import Foundation

@Action(
    "requirement set", "졸업 요건, 재수강 규정, 백분위 식, 학생 정보 바꾸기. 준 것만 바꾼다",
    discussion:
        "과정은 major, doubleMajor, minor, intensive. 재수강 규정의 기본값은 GIST 학사편람이다. 평점 2.0(C0) 이하나 학점을 주지 않는 성적(U)만 다시 들을 수 있고, 다시 받은 성적은 평점 3.5(B+)를 넘지 못한다. 백분위는 기준 + 평점 × 배수이고 기본값은 55 + 평점 × 10이다.",
    done: "졸업 요건을 바꿨습니다",
    examples: [
        "folio requirement set --admission-year 2023", "folio requirement set --total-credits 130 --min-gpa 2.0",
        "folio requirement set --program major:EC --program minor:GS --dry-run",
        "folio requirement set --retake-cap 3.5 --retake-eligible 2.0 --percentile-base 55 --percentile-per-point 10",
    ],
    phrases: ["복수전공 추가", "부전공", "전공 추가", "입학 연도", "전공 선언", "복수전공", "재수강 규정", "백분위 환산"])
public struct GraduationSet {
    /// 졸업 학점
    var totalCredits: Patch<Double>
    /// 최저 평점
    var minGPA: Patch<Double>
    /// 입학 연도(학번)
    var admissionYear: Patch<Int?>
    /// 교수에게 메일을 보낼 계정
    var email: Patch<String>
    /// 선언한 과정과 그 학과의 강의 코드. 주면 목록 전체를 바꾼다
    @CLIName("program") @Parsed("program", "과정:강의 코드 앞부분. major:EC") var programs: Patch<[StudentProgram]>
    /// 재수강할 수 있는 성적의 최고 평점
    var retakeEligible: Patch<Double>
    /// 재수강 성적의 상한 평점
    var retakeCap: Patch<Double>
    /// 백분위 식의 기준
    var percentileBase: Patch<Double>
    /// 백분위 식에서 평점에 곱하는 수
    var percentilePerPoint: Patch<Double>

    public func run(_ ctx: ActionContext) throws {
        try ctx.editTranscript { t in
            totalCredits.apply(&t.graduation.totalCredits)
            minGPA.apply(&t.graduation.minGPA)
            admissionYear.apply(&t.graduation.admissionYear)
            email.apply(&t.graduation.email)
            programs.apply(&t.graduation.programs)
            retakeEligible.apply(&t.retake.eligibleMaxPoints)
            retakeCap.apply(&t.retake.capPoints)
            percentileBase.apply(&t.percentile.base)
            percentilePerPoint.apply(&t.percentile.perPoint)
        }
    }
}
