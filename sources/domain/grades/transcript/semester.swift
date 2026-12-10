import FolioCore
import Foundation

public struct Semester: Entity {
    public var id: UUID
    public var createdAt: Date
    public var updatedAt: Date
    public var updatedBy: DeviceID

    public var year: Int
    public var term: Term
    public var start: LocalDate?
    public var end: LocalDate?
    public var order: Int { year * 10 + (term.folderNumber ?? 0) }
    public var creditedHours: Double?
    public var source: String?
    public var memo: String
    public var midtermWeek: Int?
    public var finalWeek: Int?
    // 휴학한 학기의 사유다("군휴학"). 값이 있으면 휴학 학기이고 과목과 평점이 없다.
    public var leave: String?

    public init(
        id: UUID = NewID.make("semester"), device: DeviceID, at date: Date,
        year: Int, term: Term, start: LocalDate? = nil, end: LocalDate? = nil,
        creditedHours: Double? = nil, source: String? = nil, memo: String = ""
    ) {
        self.id = id
        self.createdAt = date
        self.updatedAt = date
        self.updatedBy = device
        self.year = year
        self.term = term
        self.start = start
        self.end = end
        self.creditedHours = creditedHours
        self.source = source
        self.memo = memo
    }

    // GIST의 정규 학기는 16주이고 시험 주가 하나씩 있다. 중간고사는 8주차, 기말고사는 마지막 주이다.
    public var defaultExamWeeks: (midterm: Int, final: Int)? {
        term == .spring || term == .fall ? (8, 16) : nil
    }

    public var examWeeks: Set<Int> {
        Set([midtermWeek ?? defaultExamWeeks?.midterm, finalWeek ?? defaultExamWeeks?.final].compactMap { $0 })
    }

    public var isLeave: Bool { leave != nil }

    // 장학금과 평점 기준을 심사하는 학기다. 계절학기, 인정학기, 휴학 학기는 아니다.
    public var isRegular: Bool { (term == .spring || term == .fall) && !isLeave }

    public var folder: SemesterFolder? {
        SemesterFolder(year: year, term: term)
    }

    public var coursesFolder: String? {
        folder?.name ?? source.flatMap(StandardLayout.creditedFolder(source:))
    }
}
