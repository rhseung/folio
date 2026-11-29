import FolioCore
import FolioDomain
import Foundation

public struct ProblemEnglishDraft: StructuredResult, Encodable, Equatable {
    // 칸 머리에 찍는 정리의 영어 이름이다.
    public var name: String
    public var text: String

    public init(name: String, text: String) {
        self.name = name
        self.text = text
    }

    public static let schema = Schema.object(["name": Schema.string, "text": Schema.string])
}
