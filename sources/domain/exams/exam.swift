import FolioCore
import Foundation

public struct Exam: Entity {
    public var id: UUID
    public var createdAt: Date
    public var updatedAt: Date
    public var updatedBy: DeviceID

    public var title: String
    public var start: Date?
    public var end: Date?
    public var location: String
    // 범위는 지난 시험 이후 배운 단원으로 계산하고(`CourseFile.scope(of:)`), 사용자가 더하거나 뺀 단원만 저장한다.
    // 범위를 고친 뒤에 배운 단원도 계산값으로 들어온다.
    private var addedScope: [UUID]?
    private var removedScope: [UUID]?
    public var scopeText: String
    public var allowed: String
    public var componentId: UUID?
    public var memo: String
    public var plan: [ExamPlanItem]
    // 공부 기간과 그 기간으로 계획을 놓았을 때의 기준이다. 기준이 지금과 다르면 앱이 다시 놓는다(`needsPlan`).
    public var planPeriod: ExamPlanPeriod?
    public var planBasis: ExamPlanBasis?
    // 폴더 이름을 제목에서 계산하지 않고 저장한다. 그래야 제목을 바꾼 시험도 폴더를 지키고, 제목으로 폴더 이름을 짓기
    // 전에 만든 폴더(중간고사의 `Midterm`)도 계속 그 파일을 가리킨다.
    public var folder: String?
    // 응시하지 않기로 한 시험이다. 다가오는 시험과 공부 계획에서 빠지고, 계획 항목은 지우지 않아 되돌리면 그대로 돌아온다.
    public var skipped: Bool?

    public init(
        id: UUID = NewID.make("exam"), device: DeviceID, at date: Date, title: String, start: Date? = nil, end: Date? = nil,
        location: String = "",
        folder: String? = nil
    ) {
        self.id = id
        self.createdAt = date
        self.updatedAt = date
        self.updatedBy = device
        self.title = title
        self.start = start
        self.end = end
        self.location = location
        self.scopeText = ""
        self.allowed = ""
        self.memo = ""
        self.plan = []
        self.folder = folder
    }
}

extension Exam {
    public var isSkipped: Bool { skipped ?? false }

    public var addedScopeUnitIds: [UUID] {
        get { addedScope ?? [] }
        set { addedScope = newValue.isEmpty ? nil : newValue }
    }

    public var removedScopeUnitIds: [UUID] {
        get { removedScope ?? [] }
        set { removedScope = newValue.isEmpty ? nil : newValue }
    }
}

extension Exam {
    // `plan`은 첫 course.json 파일들보다 나중에 생겼으므로, 키가 없으면 계획이 없다는 뜻이다.
    public init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decode(UUID.self, forKey: .id)
        createdAt = try c.decode(Date.self, forKey: .createdAt)
        updatedAt = try c.decode(Date.self, forKey: .updatedAt)
        updatedBy = try c.decode(DeviceID.self, forKey: .updatedBy)
        title = try c.decode(String.self, forKey: .title)
        start = try c.decodeIfPresent(Date.self, forKey: .start)
        end = try c.decodeIfPresent(Date.self, forKey: .end)
        location = try c.decode(String.self, forKey: .location)
        addedScope = try c.decodeIfPresent([UUID].self, forKey: .addedScope)
        removedScope = try c.decodeIfPresent([UUID].self, forKey: .removedScope)
        scopeText = try c.decode(String.self, forKey: .scopeText)
        allowed = try c.decode(String.self, forKey: .allowed)
        componentId = try c.decodeIfPresent(UUID.self, forKey: .componentId)
        memo = try c.decode(String.self, forKey: .memo)
        plan = try c.decodeIfPresent([ExamPlanItem].self, forKey: .plan) ?? []
        planPeriod = try c.decodeIfPresent(ExamPlanPeriod.self, forKey: .planPeriod)
        planBasis = try c.decodeIfPresent(ExamPlanBasis.self, forKey: .planBasis)
        folder = try c.decodeIfPresent(String.self, forKey: .folder)
        skipped = try c.decodeIfPresent(Bool.self, forKey: .skipped)
    }
}
