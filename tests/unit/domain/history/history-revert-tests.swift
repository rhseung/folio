import FolioCore
import Foundation
import PropertyBased
import Testing

@testable import FolioDomain

private let a = UUID().uuidString, b = UUID().uuidString, c = UUID().uuidString

private func item(_ id: String, _ fields: [String: JSONValue] = [:]) -> JSONValue {
    .object(fields.merging(["id": .string(id)]) { x, _ in x })
}

private func edits(_ before: JSONValue, _ after: JSONValue) -> [HistoryEdit] {
    HistoryDiff.edits(from: before, to: after, in: .transcript)
}

// 로그에 쓴 뒤 다시 읽은 기록으로 되돌린다.
private func logged(_ edits: [HistoryEdit]) throws -> [HistoryEdit] {
    try JSONDecoder().decode([HistoryEdit].self, from: JSONEncoder().encode(edits))
}

@Suite("Reverting a recorded change")
struct HistoryRevertTests {
    @Test("a changed field goes back, and a later change to another field of the item stays")
    func field() throws {
        let before: JSONValue = ["scores": [item(a, ["score": 70, "title": "HW1"])]]
        let after: JSONValue = ["scores": [item(a, ["score": 72, "title": "HW1"])]]
        let change = edits(before, after)
        #expect(change.map(\.path) == [["scores", a, "score"]])
        #expect(change.first?.field == "score")
        let later: JSONValue = ["scores": [item(a, ["score": 72, "title": "HW 1"])]]
        #expect(try HistoryRevert.apply(logged(change), to: later) == ["scores": [item(a, ["score": 70, "title": "HW 1"])]])
    }

    @Test("a value changed again since is not overwritten")
    func conflict() throws {
        let change = edits(["scores": [item(a, ["score": 70])]], ["scores": [item(a, ["score": 72])]])
        let now: JSONValue = ["scores": [item(a, ["score": 80])]]
        #expect(throws: HistoryRevert.Conflict(edit: change[0], current: 80)) { try HistoryRevert.apply(change, to: now) }
        #expect(throws: HistoryRevert.Conflict(edit: change[0], current: nil)) { try HistoryRevert.apply(change, to: ["scores": []]) }
    }

    @Test("an added item goes away unless it was changed since; saving times are not a change")
    func added() throws {
        let change = edits(["scores": []], ["scores": [item(a, ["score": 72, "updatedAt": "1"])]])
        #expect(try HistoryRevert.apply(logged(change), to: ["scores": [item(a, ["score": 72, "updatedAt": "2"])]]) == ["scores": []])
        #expect(throws: HistoryRevert.Conflict.self) { try HistoryRevert.apply(change, to: ["scores": [item(a, ["score": 73])]]) }
    }

    @Test("a removed item comes back whole, in its place")
    func removed() throws {
        let before: JSONValue = ["units": [item(a), item(b, ["title": "Trees"]), item(c)]]
        let change = edits(before, ["units": [item(a), item(c)]])
        #expect(try HistoryRevert.apply(logged(change), to: ["units": [item(a), item(c)]]) == before)
        let only = edits(["units": [item(a)]], [:])
        #expect(try HistoryRevert.apply(logged(only), to: [:]) == ["units": [item(a)]])
    }

    @Test("an order goes back and an item added since keeps its place")
    func order() throws {
        let change = edits(["units": [item(a), item(b)]], ["units": [item(b), item(a)]])
        #expect(change.map(\.reorders) == [true])
        let now: JSONValue = ["units": [item(b), item(c), item(a)]]
        #expect(try HistoryRevert.apply(logged(change), to: now) == ["units": [item(a), item(c), item(b)]])
        #expect(throws: HistoryRevert.Conflict.self) { try HistoryRevert.apply(change, to: ["units": [item(a), item(b)]]) }
    }

    @Test("a cleared field and a field set from nothing survive the log's null")
    func cleared() throws {
        let set = edits(["exams": [item(a)]], ["exams": [item(a, ["date": "2026-10-21"])]])
        #expect(try HistoryRevert.apply(logged(set), to: ["exams": [item(a, ["date": "2026-10-21"])]]) == ["exams": [item(a)]])
        let cleared = edits(["exams": [item(a, ["date": "2026-10-21"])]], ["exams": [item(a, ["date": .null])]])
        #expect(try HistoryRevert.apply(logged(cleared), to: ["exams": [item(a)]]) == ["exams": [item(a, ["date": "2026-10-21"])]])
    }

    @Test("applied proposals stay applied")
    func proposals() {
        #expect(edits(["appliedProposals": []], ["appliedProposals": [.string(a)]]).isEmpty)
    }

    @Test("undoing right away always gives the document from before")
    func roundTrip() async {
        let row = zip(Gen.int(in: 0...6), Gen.int(in: 0...3))
        await propertyCheck(input: row.array(of: 0...6), row.array(of: 0...6)) { old, new in
            func document(_ rows: [(Int, Int)]) -> JSONValue {
                var seen = Set<Int>()
                let items = rows.filter { seen.insert($0.0).inserted }.map { n, value in
                    item("item-\(n)", value == 0 ? [:] : ["value": .number(Double(value)), "tags": .array([.number(Double(value))])])
                }
                return ["items": .array(items)]
            }
            let (before, after) = (document(old), document(new))
            #expect((try? HistoryRevert.apply(logged(edits(before, after)), to: after)) == before)
        }
    }
}
