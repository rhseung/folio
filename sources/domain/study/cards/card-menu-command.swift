import Foundation

public enum CardMenuCommand: ItemCommand {
    // `dispute`는 카드의 답이나 이유가 틀렸다고 볼 때 Claude에게 확인을 맡긴다.
    case flip, edit, dispute, share, remove

    public var group: MenuGroup {
        switch self {
        case .flip: .start
        case .edit, .dispute: .edit
        case .share: .share
        case .remove: .remove
        }
    }

    public static let all: [CardMenuCommand] = [.flip, .edit, .dispute, .share, .remove]
}
