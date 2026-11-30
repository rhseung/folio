import FolioCore
import PropertyBased
import Testing

struct TextDiffTests {
    @Test func aChangedLineReadsAsRemovedThenAdded() {
        #expect(TextDiff.lines(from: "a\nb\nc\n", to: "a\nB\nc\n") == [.same("a"), .removed("b"), .added("B"), .same("c")])
    }

    @Test func nothingChangedIsEmpty() {
        #expect(TextDiff.lines(from: "a\nb\n", to: "a\nb\n").isEmpty)
        #expect(TextDiff.lines(from: "", to: "").isEmpty)
    }

    @Test func aNewOrEmptiedNoteIsAllAddedOrRemoved() {
        #expect(TextDiff.lines(from: "", to: "# 제목\n본문\n") == [.added("# 제목"), .added("본문")])
        #expect(TextDiff.lines(from: "x\ny", to: "") == [.removed("x"), .removed("y")])
    }

    @Test func theFinalNewline() {
        #expect(TextDiff.split("a\nb\n") == ["a", "b"])
        #expect(TextDiff.split("a\nb") == ["a", "b"])
        #expect(TextDiff.split("a\n\n") == ["a", ""])
        #expect(TextDiff.lines(from: "a\nb", to: "a\nb\n").isEmpty)
    }

    @Test func longUnchangedRunsFoldWithContextKept() {
        let old = (1...20).map { "line \($0)" }
        var new = old
        new[9] = "changed"
        let lines = TextDiff.fold(TextDiff.full(from: old, to: new), context: 2)
        #expect(
            lines == [
                .skipped(7), .same("line 8"), .same("line 9"), .removed("line 10"), .added("changed"),
                .same("line 11"), .same("line 12"), .skipped(8),
            ])
    }

    @Test func aRunBetweenTwoChangesKeepsContextOnBothSides() {
        let old = (1...10).map(String.init)
        var new = old
        new[0] = "x"
        new[9] = "y"
        #expect(
            TextDiff.fold(TextDiff.full(from: old, to: new), context: 1)
                == [.removed("1"), .added("x"), .same("2"), .skipped(6), .same("9"), .removed("10"), .added("y")])
    }

    @Test func aSingleHiddenLineIsShown() {
        #expect(
            TextDiff.lines(from: "a\nb\nc\nd", to: "a\nb\nc\nD", context: 2) == [
                .same("a"), .same("b"), .same("c"), .removed("d"), .added("D"),
            ])
        #expect(
            TextDiff.lines(from: "a\nb\nc\nd\ne", to: "a\nb\nc\nd\nE", context: 2) == [
                .skipped(2), .same("c"), .same("d"), .removed("e"), .added("E"),
            ])
    }

    @Test func anEditedLineMarksOnlyTheMiddleThatChanged() {
        let span = TextDiff.changed(from: "기저는 |X| = 1인 경우다.", to: "기저는 |X| = 0인 경우다.")
        #expect(span?.old == 10..<11 && span?.new == 10..<11)
        // 글자를 끼워 넣기만 했으면 옛 줄에는 강조할 구간이 없다.
        let inserted = TextDiff.changed(from: "증가 경로를 찾는다", to: "증가 경로를 하나 찾는다")
        #expect(inserted?.old == 7..<7 && inserted?.new == 7..<10)
        // 덧붙인 문장이 옛 줄보다 길어도 옛 줄이 통째로 남았으면 고친 줄이다.
        let appended = TextDiff.changed(from: "귀납법으로 보인다.", to: "귀납법으로 보인다. 기저는 조건에서 바로 나오고 귀납 단계는 두 경우로 나눈다.")
        #expect(appended?.old == 10..<10 && appended?.new == 10..<44)
        // 한글은 글자 단위로 센다. 자모나 UTF-16 단위로 세면 자리가 어긋난다.
        #expect(TextDiff.changed(from: "가👨‍👩‍👧나", to: "가👩‍👧나")?.old == 1..<2)
    }

    @Test func linesWithLittleInCommonAreNotMarked() {
        #expect(TextDiff.changed(from: "- 항목 A", to: "- 전혀 다른 긴 설명을 새로 쓴 줄") == nil)
        #expect(TextDiff.changed(from: "", to: "새 줄") == nil)
        #expect(TextDiff.changed(from: "같다", to: "같다") == nil)
    }

    @Test func removedAndAddedRunsOfTheSameLengthPairUp() {
        let rows = TextDiff.rows([.same("a"), .removed("x = 1"), .removed("y = 2"), .added("x = 3"), .added("y = 4"), .skipped(3)])
        #expect(rows.map(\.changed) == [nil, 4..<5, 4..<5, 4..<5, 4..<5, nil])
        // 수가 다르면 어느 줄이 어느 줄이 됐는지 알 수 없다.
        let uneven = TextDiff.rows([.removed("x = 1"), .added("x = 3"), .added("y = 4")])
        #expect(uneven.allSatisfy { $0.changed == nil })
        #expect(TextDiff.rows([.added("x = 3"), .removed("x = 1")]).allSatisfy { $0.changed == nil })
    }

    static let text = Gen.int(in: 0...3).array(of: 0...12).map { $0.map(String.init) }

    @Test func theMarkedMiddleIsAllThatDiffers() async {
        let word = Gen.int(in: 0...2).array(of: 0...8).map { $0.map(String.init).joined() }
        await propertyCheck(input: word, word) { old, new in
            guard let span = TextDiff.changed(from: old, to: new) else { return }
            let a = Array(old), b = Array(new)
            #expect(a[..<span.old.lowerBound] == b[..<span.new.lowerBound])
            #expect(a[span.old.upperBound...] == b[span.new.upperBound...])
            #expect(!span.old.isEmpty || !span.new.isEmpty)
        }
    }

    @Test func rowsKeepEveryLineInOrder() async {
        await propertyCheck(input: Self.text, Self.text) { old, new in
            let lines = TextDiff.full(from: old, to: new)
            #expect(TextDiff.rows(lines).map(\.line) == lines)
        }
    }

    @Test func theFullDiffGivesBackBothTexts() async {
        await propertyCheck(input: Self.text, Self.text) { old, new in
            let lines = TextDiff.full(from: old, to: new)
            let before = lines.compactMap { line -> String? in
                switch line {
                case .same(let s), .removed(let s): s
                default: nil
                }
            }
            let after = lines.compactMap { line -> String? in
                switch line {
                case .same(let s), .added(let s): s
                default: nil
                }
            }
            #expect(before == old)
            #expect(after == new)
        }
    }

    @Test func foldingKeepsEveryChangeAndCountsEveryLine() async {
        await propertyCheck(input: Self.text, Self.text, Gen.int(in: 0...3)) { old, new, context in
            let full = TextDiff.full(from: old, to: new)
            let folded = TextDiff.fold(full, context: context)
            func changes(_ lines: [TextDiff.Line]) -> [TextDiff.Line] {
                lines.filter { if case .same = $0 { false } else if case .skipped = $0 { false } else { true } }
            }
            #expect(changes(folded) == changes(full))
            if changes(full).isEmpty {
                #expect(folded.isEmpty)
            } else {
                let counted = folded.reduce(0) { n, line in if case .skipped(let k) = line { n + k } else { n + 1 } }
                #expect(counted == full.count)
                #expect(
                    !zip(folded, folded.dropFirst()).contains { a, b in
                        if case .skipped = a, case .skipped = b { true } else { false }
                    })
            }
        }
    }
}
