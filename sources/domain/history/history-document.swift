import Foundation

// 변경이 닿은 문서다. 과목 폴더는 이름이 바뀌므로 경로가 아니라 과목 ID로 가리킨다. `kind`는 파일에 남는 값이라 바꾸지 않는다.
public struct HistoryDocument: Codable, Hashable, Sendable {
    public enum Kind: String, Codable, Sendable { case course, cards, transcript, catalog, settings }

    public var kind: Kind
    public var course: UUID?
    // 카드 파일은 단원(또는 정리 노트)마다 하나다.
    public var unit: UUID?

    public static func course(_ id: UUID) -> HistoryDocument { HistoryDocument(kind: .course, course: id) }
    public static func cards(_ course: UUID, unit: UUID) -> HistoryDocument { HistoryDocument(kind: .cards, course: course, unit: unit) }
    public static let transcript = HistoryDocument(kind: .transcript)
    public static let catalog = HistoryDocument(kind: .catalog)
    public static let settings = HistoryDocument(kind: .settings)
}
