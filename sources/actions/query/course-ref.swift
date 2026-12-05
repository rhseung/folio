import FolioDomain
import FolioStorage
import Foundation

public struct CourseRef: Identifiable, Sendable {
    public var course: Course
    public var store: CourseStore
    public var file: CourseFile
    public var code: String
    public var color = ""

    public var id: UUID { course.id }

    // 과목 인자 뒤의 항목 인자는 `<과목>/<항목>` 하나로도 받는다.
    public func local(_ ref: String) -> String {
        ref.hasPrefix(code + "/") ? String(ref.dropFirst(code.count + 1)) : ref
    }
}
