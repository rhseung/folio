import FolioDomain
import Foundation
import PropertyBased
import Testing

struct FailureSummaryTests {
    static func items(_ count: Int, _ reason: ErrorReason = .diskFull) -> [FailureSummary.Item] {
        (1...count).map { FailureSummary.Item(name: "file-\($0).json", reason: reason) }
    }

    @Test func oneReasonForManyFilesIsOneBlock() {
        let blocks = FailureSummary.blocks(Self.items(37))
        #expect(blocks.count == 1)
        #expect(blocks[0].hasPrefix(ErrorReason.diskFull.text + "\n"))
        #expect(blocks[0].contains("file-1.json, file-2.json, file-3.json"))
        #expect(blocks[0].contains("34"))
        #expect(!blocks[0].contains("file-4.json"))
    }

    @Test func reasonsKeepTheOrderTheyFirstAppearedIn() {
        let items = [
            FailureSummary.Item(name: "a.json", reason: .damaged), FailureSummary.Item(name: "b.json", reason: .diskFull),
            FailureSummary.Item(name: "c.json", reason: .damaged),
        ]
        #expect(
            FailureSummary.blocks(items) == [
                ErrorReason.damaged.text + "\na.json, c.json", ErrorReason.diskFull.text + "\nb.json",
            ])
    }

    // iCloud가 돌려준 폴더 이름은 자모로 풀려 있을 수 있다.
    @Test func hangulNamesAreShownComposed() {
        let name = "EC4207 그래프 이론"
        let block = FailureSummary.blocks([FailureSummary.Item(name: name.decomposedStringWithCanonicalMapping, reason: .missing)])[0]
        #expect(block.unicodeScalars.elementsEqual((ErrorReason.missing.text + "\n" + name).unicodeScalars))
    }

    // 이름에 숫자가 없어야 남은 개수만 숫자로 보인다.
    @Test func atMostThreeNamesAreShownAndTheRestAreCounted() async {
        await propertyCheck(input: Gen.int(in: 1...60)) { count in
            let list = FailureSummary.list(Array(repeating: "x.json", count: count))
            let shown = Array(repeating: "x.json", count: min(count, FailureSummary.namesShown)).joined(separator: ", ")
            #expect(list.hasPrefix(shown))
            #expect(list.components(separatedBy: "x.json").count - 1 == min(count, FailureSummary.namesShown))
            if count > FailureSummary.namesShown {
                #expect(list.contains(String(count - FailureSummary.namesShown)))
            } else {
                #expect(list == shown)
            }
        }
    }
}
