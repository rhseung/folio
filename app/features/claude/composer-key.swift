#if os(macOS)
import AppKit

// 입력 칸이 제대로 받지 못해, 글 칸에 닿기 전에 가로채는 키다. 키는 키 코드로 읽는다. 한국어 입력 소스에서는 ⌘V의
// `charactersIgnoringModifiers`가 "v"가 아니라 "ㅍ"이라, 글자로 읽으면 한글 상태에서 그림 붙여넣기를 놓친다.
enum ComposerKey: Equatable {
    case paste, lineBreak

    init?(_ event: NSEvent) {
        // Caps Lock이나 fn이 켜져 있어도 같은 키다.
        let flags = event.modifierFlags.intersection([.command, .shift, .option, .control])
        if event.keyCode == 9, flags == .command {
            self = .paste
        } else if event.keyCode == 36 || event.keyCode == 76, flags == .shift {
            self = .lineBreak
        } else {
            return nil
        }
    }

    // 세로로 자라는 글 칸에서 줄을 바꾸는 키는 ⌥Return이고, ⇧Return은 줄을 바꾸지 않는다. 그래서 ⇧Return을 ⌥Return으로
    // 바꿔 보낸다. 글 칸에 줄바꿈을 직접 넣지 않는 것은 입력기를 거치게 하기 위해서다. 직접 넣으면 조합 중인 한글 글자를
    // 입력기가 확정하기 전에 줄바꿈이 그 자리를 덮는다.
    static func lineBreak(from event: NSEvent) -> NSEvent? {
        NSEvent.keyEvent(
            with: .keyDown, location: event.locationInWindow, modifierFlags: event.modifierFlags.subtracting(.shift).union(.option),
            timestamp: event.timestamp, windowNumber: event.windowNumber, context: nil, characters: "\r", charactersIgnoringModifiers: "\r",
            isARepeat: event.isARepeat, keyCode: 36)
    }
}
#endif
