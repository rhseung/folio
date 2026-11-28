import FolioCore
import FolioDomain
import Foundation

public struct ProblemEnglishDraft: StructuredResult, Encodable, Equatable {
    public var text: String
    public var solution: String?

    public init(text: String, solution: String? = nil) {
        self.text = text
        self.solution = solution
    }

    public static let schema = Schema.object(["text": Schema.string, "solution": Schema.nullable(Schema.string)])
}
