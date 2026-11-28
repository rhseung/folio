import FolioCore
import FolioDomain
import Foundation

public struct NoteEnglishTitleDraft: StructuredResult, Encodable, Equatable {
    public var title: String

    public init(title: String) {
        self.title = title
    }

    public static let schema = Schema.object(["title": Schema.string])
}
