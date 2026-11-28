import Foundation

public enum ProblemMenuCommand: ItemCommand {
    // `moveKind`는 문제를 증명 문제집과 문제풀이 문제집 가운데 다른 쪽으로 옮긴다.
    case openPage, solve, moveKind, edit, remove

    public var group: MenuGroup {
        switch self {
        case .openPage: .open
        case .solve: .start
        case .moveKind, .edit: .edit
        case .remove: .remove
        }
    }

    // 노트의 정리 묶음(`fromNote`)의 문제는 노트의 블록을 따라가므로 옮기거나 고치거나 지우지 않는다. 노트를 고친다.
    public static func commands(hasPage: Bool, fromNote: Bool = false) -> [ProblemMenuCommand] {
        (hasPage ? [.openPage] : []) + [.solve] + (fromNote ? [] : [.moveKind, .edit, .remove])
    }
}
