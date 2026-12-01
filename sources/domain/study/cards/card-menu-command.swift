import Foundation

public enum CardMenuCommand: ItemCommand {
    // `source`는 카드의 출처(카드를 만든 노트 블록이나 카드를 이은 절)를 노트에서 연다. `dispute`는 카드의 답이나 이유가
    // 틀렸다고 볼 때 Claude에게 확인을 맡긴다.
    case source, flip, edit, dispute, share, remove

    public var group: MenuGroup {
        switch self {
        case .source: .open
        case .flip: .start
        case .edit, .dispute: .edit
        case .share: .share
        case .remove: .remove
        }
    }

    // 노트에 잇지 않았거나 그 노트를 지운 카드에는 열 출처가 없다(`CourseFile.hasSource`).
    public static func commands(hasNote: Bool) -> [CardMenuCommand] {
        (hasNote ? [.source] : []) + [.flip, .edit, .dispute, .share, .remove]
    }
}
