import FolioCore
import FolioDomain
import Foundation

public struct ProblemEnglishDraft: StructuredResult, Encodable, Equatable {
    // 칸 머리에 찍는 정리의 영어 이름이다.
    public var name: String
    public var text: String
    public var solution: String?

    public init(name: String, text: String, solution: String? = nil) {
        self.name = name
        self.text = text
        self.solution = solution
    }

    public static let schema = Schema.object([
        "name": Schema.string, "text": Schema.string, "solution": Schema.nullable(Schema.string),
    ])
}
