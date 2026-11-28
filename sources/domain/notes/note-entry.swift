import FolioCore
import Foundation

public struct NoteEntry: Entity {
    public var id: UUID
    public var createdAt: Date
    public var updatedAt: Date
    public var updatedBy: DeviceID

    public var path: String
    public var kind: NoteKind
    public var unitIds: [UUID]
    public var examId: UUID?
    public var tags: [String]
    public var math: MathSyntax
    public var builtHash: String?
    // 문제집 PDF에 노트의 제목 대신 찍는 영어 제목이다. 옮긴 적이 없는 노트에는 없다.
    public var englishTitle: NoteEnglishTitle?

    public init(id: UUID, device: DeviceID, at date: Date, path: String, meta: NoteMeta) {
        self.id = id
        createdAt = date
        updatedAt = date
        updatedBy = device
        self.path = path
        kind = meta.kind
        unitIds = []
        tags = []
        math = meta.math
        apply(meta)
    }

    public mutating func apply(_ meta: NoteMeta) {
        kind = meta.kind
        unitIds = meta.kind == .unit ? meta.unitIds : []
        examId = meta.examId
        tags = meta.tags
        math = meta.math
    }
}
