import FolioDomain
import FolioStorage
import Foundation

@Action(
    "course set", "과목의 학점, 평가 방식, 색, 아이콘, 성적, 가정 성적, 재수강, 교수, 분류, 학과 인정 바꾸기. 준 것만 바꾼다", done: "과목 '{course}'을(를) 바꿨습니다",
    phrases: [
        "교수님", "교수 이름", "학점 수정", "학점 바꾸기", "받은 성적", "학점 변경", "과목 색", "교수 지정", "성적 입력", "평가 방식", "재수강", "예상 성적", "가정 성적",
    ],
    cli: .manual(reason: "입력이 바꿀 항목(Field)의 목록이라, 옵션마다 항목 하나를 만들고 색 프리셋과 none을 검사한다"))
public struct CourseSet {
    public enum Field: Codable, Sendable, Equatable {
        case memo(String), credits(Double), gradingMode(GradingMode), instructors([UUID]), categories([UUID]), color(String), icon(String?),
            schedule([ClassTime]), reviews(Bool), finalGrade(UUID?), sharingApproved(Bool), expectedGrade(UUID?), retake(RetakePlan?),
            retakeOf(UUID?)
        // `folio actions --schema`가 모든 케이스를 나열하도록 CaseIterable을 붙인다. Codable 합성은 여전히 이 키를 쓴다.
        enum CodingKeys: CodingKey, CaseIterable {
            case memo, credits, gradingMode, instructors, categories, color, icon, schedule, reviews, finalGrade, sharingApproved,
                expectedGrade, retake, retakeOf
        }
    }
    @Arg var course: Course.ID
    var fields: [Field]

    func apply(to c: inout Course) {
        for field in fields {
            switch field {
            case .memo(let v): c.memo = v
            case .credits(let v): c.credits = v
            case .gradingMode(let v): c.gradingMode = v
            case .instructors(let v): c.instructorIds = v
            case .categories(let v): c.categoryIds = v
            case .color(let v): c.color = v
            // course.json에 `""`를 두지 않고 키를 빼도록 빈 이름도 지운다.
            case .icon(let v): c.icon = v?.isEmpty == false ? v : nil
            case .schedule(let v):
                c.schedule = v.map {
                    var t = $0; t.link = OnlineLink.stored(t.link); return t
                }
            case .reviews(let v): if v != (c.reviews != false) { c.reviews = v ? nil : false }
            case .finalGrade(let v): c.finalGrade = v
            case .sharingApproved(let v): c.sharingApproved = v ? true : nil
            case .expectedGrade(let v): c.expectedGrade = v
            case .retake(let v): c.retake = v
            case .retakeOf(let v): c.retakeOf = v
            }
        }
    }

    public func run(_ ctx: ActionContext) throws {
        try ctx.edit(course) {
            apply(to: &$0.course)
            try refuseRetake($0.course, ctx)
        }
    }

    // 재수강 규정은 두 과목 파일에 걸쳐 있어서 저장할 때의 규칙 검사가 다 보지 못한다. 이 과목이 재수강 과목이면 처음 과목과,
    // 처음 과목이면 이 과목을 다시 듣는 과목과 견준다.
    private func refuseRetake(_ c: Course, _ ctx: ActionContext) throws {
        let touches = fields.contains { field in
            switch field {
            case .finalGrade, .expectedGrade, .retakeOf, .gradingMode: true
            default: false
            }
        }
        guard touches else { return }
        let others = try ctx.gist.allCourses().filter { $0.id != c.id }
        var pairs = others.filter { $0.retakeOf == c.id }.map { (retake: $0, original: c) }
        if let id = c.retakeOf {
            guard let original = others.first(where: { $0.id == id }) else {
                throw ActionError.rule(String(localized: .errorRetakeNotFound))
            }
            pairs.append((c, original))
        }
        let rule = try ctx.transcript().retake
        let catalog = try ctx.catalog()
        for pair in pairs {
            switch rule.refusal(retake: pair.retake, original: pair.original, catalog: catalog) {
            case .originalTooHigh: throw ActionError.rule(String(localized: .errorRetakeOriginalTooHigh(pair.original.title)))
            case .overCap: throw ActionError.rule(String(localized: .errorRetakeOverCap(pair.retake.title)))
            case .modeDiffers: throw ActionError.rule(String(localized: .errorRetakeModeDiffers(pair.retake.title)))
            case nil: continue
            }
        }
    }
}

extension CourseSet {
    public init(course: Course.ID, _ fields: [Field]) { self.init(course: course, fields: fields) }
}
