import FolioCore
import FolioDomain
import Foundation
import PropertyBased
import Testing

struct DiagnosticTrimTests {
    func frame(_ offset: Int, samples: Int, _ children: [JSONValue] = []) -> JSONValue {
        [
            "binaryName": "Folio", "offsetIntoBinaryTextSegment": .number(Double(offset)), "sampleCount": .number(Double(samples)),
            "subFrames": .array(children),
        ]
    }

    func tree(_ roots: [JSONValue]) -> JSONValue {
        [
            "hangDiagnostics": [
                [
                    "callStackTree": ["callStacks": [["callStackRootFrames": .array(roots)]]],
                    "diagnosticMetaData": ["hangDuration": "2 sec"],
                ]
            ]
        ]
    }

    func hang(_ payload: JSONValue) -> JSONValue? {
        guard case .array(let items)? = payload["hangDiagnostics"] else { return nil }
        return items.first
    }

    func roots(_ payload: JSONValue) -> [JSONValue] {
        guard case .array(let stacks)? = hang(payload)?["callStackTree"]?["callStacks"],
            case .array(let roots)? = stacks.first?["callStackRootFrames"]
        else { return [] }
        return roots
    }

    // 프레임 번호를 뿌리부터 적는다. 덜어 낸 자리는 -1이다.
    func path(_ root: JSONValue) -> [Int] {
        var offsets: [Int] = []
        var next: JSONValue? = root
        while let frame = next {
            if case .number(let n)? = frame["offsetIntoBinaryTextSegment"] { offsets.append(Int(n)) } else { offsets.append(-1) }
            guard case .array(let children)? = frame["subFrames"] else { break }
            #expect(children.count <= 1)
            next = children.first
        }
        return offsets
    }

    @Test func eachRootKeepsItsHeaviestBranch() {
        let root = frame(1, samples: 10, [frame(2, samples: 3, [frame(4, samples: 3)]), frame(3, samples: 7, [frame(5, samples: 7)])])
        let trimmed = DiagnosticTrim.trim(tree([root, frame(9, samples: 1)]))
        #expect(roots(trimmed).map(path) == [[1, 3, 5], [9]])
        #expect(hang(trimmed)?["diagnosticMetaData"] == ["hangDuration": "2 sec"])
    }

    @Test func aTieKeepsTheFirstBranch() {
        let root = frame(1, samples: 4, [frame(2, samples: 2), frame(3, samples: 2)])
        #expect(roots(DiagnosticTrim.trim(tree([root]))).map(path) == [[1, 2]])
    }

    @Test func aDeepRecursionKeepsBothEnds() async {
        let kept = await DeepStack.run {
            var chain = frame(999, samples: 1)
            for depth in (0..<999).reversed() { chain = frame(depth, samples: 1, [chain]) }
            return roots(DiagnosticTrim.trim(tree([chain]))).map(path)
        }
        #expect(kept == [Array(0..<64) + [-1] + Array(936...999)])
    }

    @Test func trimmingKeepsEveryRootAndIsStable() async {
        // 앞에서 만든 프레임 몇 개를 다음 프레임의 자식으로 묶어 갈래가 여럿인 숲을 만든다.
        await propertyCheck(input: Gen.int(in: 1...9).array(of: 1...60), Gen.int(in: 0...3).array(of: 1...60)) { samples, widths in
            var forest: [JSONValue] = []
            for (i, count) in samples.enumerated() {
                let take = min(widths[i % widths.count], forest.count)
                forest = forest.dropLast(take) + [frame(i, samples: count, Array(forest.suffix(take)))]
            }
            let once = DiagnosticTrim.trim(tree(forest))
            #expect(roots(once).count == forest.count)
            #expect(roots(once).allSatisfy { path($0).count <= 129 })
            #expect(DiagnosticTrim.trim(once) == once)
        }
    }
}
