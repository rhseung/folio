import Foundation

// MARK: Exam plan row

public enum PlanItemMenuCommand: ItemCommand {
    case advance
    case postpone
    case pickDay
    case done(Bool)
    case moveUp
    case moveDown
    case rename
    // 한 노트의 단계를 한 줄로 합치고, 줄에서 단계 하나를 떼어 따로 세운다.
    case merge
    case detach
    case join
    case split
    case remove

    public var group: MenuGroup {
        switch self {
        case .advance, .postpone, .pickDay: .start
        case .done: .state
        case .moveUp, .moveDown, .rename, .merge, .detach, .join, .split: .arrange
        case .remove: .remove
        }
    }
}
