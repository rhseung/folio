import Foundation

public enum SearchKind: String, Codable, CaseIterable, Sendable {
    case note, material, assignment, exam, session, unit, card
}
