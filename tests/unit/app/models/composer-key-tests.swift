import AppKit
import Testing

@testable import Folio

struct ComposerKeyTests {
    static func key(_ code: UInt16, _ characters: String, plain: String, _ flags: NSEvent.ModifierFlags) throws -> NSEvent {
        try #require(
            NSEvent.keyEvent(
                with: .keyDown, location: .zero, modifierFlags: flags, timestamp: 0, windowNumber: 0, context: nil, characters: characters,
                charactersIgnoringModifiers: plain, isARepeat: false, keyCode: code))
    }

    // 두벌식에서 ⌘V는 `characters`가 "v"이고 `charactersIgnoringModifiers`가 "ㅍ"이다.
    @Test func commandVIsPasteInTheKoreanInputSourceToo() throws {
        #expect(ComposerKey(try Self.key(9, "v", plain: "ㅍ", .command)) == .paste)
        #expect(ComposerKey(try Self.key(9, "v", plain: "v", .command)) == .paste)
        #expect(ComposerKey(try Self.key(9, "v", plain: "v", [.command, .capsLock])) == .paste)
        #expect(ComposerKey(try Self.key(9, "V", plain: "v", [.command, .shift])) == nil)
        #expect(ComposerKey(try Self.key(9, "ㅍ", plain: "ㅍ", [])) == nil)
    }

    @Test func shiftReturnIsSentOnAsOptionReturn() throws {
        let pressed = try Self.key(36, "\r", plain: "\r", .shift)
        #expect(ComposerKey(pressed) == .lineBreak)
        #expect(ComposerKey(try Self.key(76, "\u{3}", plain: "\u{3}", .shift)) == .lineBreak)
        #expect(ComposerKey(try Self.key(36, "\r", plain: "\r", [])) == nil)
        #expect(ComposerKey(try Self.key(36, "\r", plain: "\r", [.shift, .command])) == nil)
        let sent = try #require(ComposerKey.lineBreak(from: pressed))
        #expect(sent.keyCode == 36)
        #expect(sent.modifierFlags.intersection([.command, .shift, .option, .control]) == .option)
        #expect(ComposerKey(sent) == nil)
    }
}
