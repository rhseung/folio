import FolioActions
import FolioDomain
import FolioStorage
import Foundation
import Testing

@testable import FolioCLI

struct HistoryCommandTests {
    let h = Harness()

    private struct Copies {
        var command: URL
        var direct: URL
        var change: UUID
    }

    // 변경 기록의 ID는 쓸 때 정해지므로, 한 폴더에서 바꾼 뒤 복사해 두 사본이 같은 기록을 갖게 한다.
    private func changed() throws -> Copies {
        let gist = try Harness.fixtureCopy()
        let r = h.cli(["exam", "add", "EC4207", "퀴즈 9"], gist: gist)
        #expect(r.code == 0, "\(r.err)")
        let change = try #require(try history(gist).entries.first).id
        let copy = FileManager.default.temporaryDirectory.appending(path: "history-\(UUID().uuidString)")
        try FileManager.default.copyItem(at: gist, to: copy)
        return Copies(command: gist, direct: copy, change: change)
    }

    private func history(_ gist: URL) throws -> History {
        try GISTStore(url: gist).log.readAll().history(now: h.now, calendar: Calendar(identifier: .gregorian))
    }

    private func expectSame(_ args: [String], _ action: some Action, in copies: Copies) throws {
        let r = h.cli(args, gist: copies.command)
        #expect(r.code == 0, "\(r.err)")
        try h.direct(action, gist: copies.direct)
        let (a, b) = (try Harness.files(copies.command), try Harness.files(copies.direct))
        #expect(a.keys.sorted() == b.keys.sorted())
        for (path, data) in a { #expect(Harness.canonical(b[path]) == Harness.canonical(data), "\(path)") }
    }

    @Test func undoMatchesTheActionAndIsKept() throws {
        let copies = try changed()
        try expectSame(["history", "undo", copies.change.uuidString], HistoryUndo(change: copies.change), in: copies)
        #expect(try history(copies.command)[copies.change]?.undoneAt != nil)
        #expect(!(try h.file(GISTStore(url: copies.command))).exams.contains { $0.title == "퀴즈 9" })
    }

    @Test func seenMatchesTheAction() throws {
        let copies = try changed()
        try expectSame(["history", "seen", copies.change.uuidString], HistorySeen(changes: [copies.change]), in: copies)
        #expect(try history(copies.command)[copies.change]?.seen == true)
    }

    @Test func listShowsWhatAndWhereWithoutValues() throws {
        let copies = try changed()
        let r = h.cli(["history", "list"], gist: copies.command)
        #expect(r.code == 0 && r.out.contains("퀴즈 9") && r.out.contains(copies.change.uuidString))
        #expect(h.cli(["history", "list", "--claude", "--json"], gist: copies.command).out.contains(copies.change.uuidString) == false)
    }
}
