import FolioCore
import FolioDomain
import Foundation
import Testing

struct HangReportTests {
    static let ended = Date(timeIntervalSince1970: 1_794_800_000)
    static let second: UInt64 = 1_000_000_000

    static func frame(_ address: UInt, _ symbol: String) -> StackFrame {
        StackFrame(address: address, binary: "Folio", offset: address - 0x1000, symbol: symbol)
    }

    static let start = frame(0x1100, "start")
    static let render = frame(0x1200, "render")
    static let layout = frame(0x1300, "layout")
    static let parse = frame(0x1400, "parse")

    static let hang = HangWatch.Hang(
        began: 10 * second, duration: .milliseconds(610),
        samples: [[layout, render, start], [parse, render, start], [layout, render, start]],
        crumbs: [
            Breadcrumbs.Crumb(at: 8 * second, what: "screen course"), Breadcrumbs.Crumb(at: 9_500_000_000, what: "action NoteAdd"),
        ],
        active: ["action NoteAdd"])

    @Test func aHangIsOneHangEventThatDoesNotRaiseTheNotice() {
        let record = HangReport.record(Self.hang, ended: Self.ended, appVersion: "0.7.25", osVersion: "macOS 26.1")
        #expect(record.source == .watchdog)
        #expect(record.events == [DiagnosticEvent(kind: .hang, date: Self.ended, appVersion: "0.7.25", detail: "0.61 sec")])
        #expect(abs(record.span.duration - 0.61) < 1e-6)
        #expect(!record.notifies)
    }

    // 세 샘플 중 둘이 지난 경로(start → render → layout)만 남는다.
    @Test func theStackKeepsTheMostSampledPath() throws {
        let record = HangReport.record(Self.hang, ended: Self.ended, appVersion: "0.7.25", osVersion: "macOS 26.1")
        let tree = try #require(record.payload["watchdogHang"]?["callStackTree"]?["callStacks"])
        guard case .array(let stacks) = tree, case .array(let roots)? = stacks.first?["callStackRootFrames"] else {
            Issue.record("no call stack")
            return
        }
        #expect(roots.count == 1)
        var path: [String] = []
        var next = roots.first
        while let frame = next {
            if case .string(let symbol)? = frame["symbolName"] { path.append(symbol) }
            #expect(frame["binaryName"] == "Folio")
            next = if case .array(let children)? = frame["subFrames"] { children.first } else { nil }
        }
        #expect(path == ["start", "render", "layout"])
        #expect(roots.first?["sampleCount"] == 3)
    }

    @Test func breadcrumbsReadAsSecondsBeforeTheHang() {
        let record = HangReport.record(Self.hang, ended: Self.ended, appVersion: "0.7.25", osVersion: "macOS 26.1")
        let hang = record.payload["watchdogHang"]
        #expect(
            hang?["breadcrumbs"]
                == [["what": "screen course", "secondsBefore": 2], ["what": "action NoteAdd", "secondsBefore": .number(0.5)]])
        #expect(hang?["active"] == ["action NoteAdd"])
        #expect(hang?["thread"] == "main")
    }

    @Test func aLongTaskInThePreviewNamesTheWebProcess() {
        let context = HangReport.Context(crumbs: [], active: [], appVersion: "0.7.25", osVersion: "macOS 26.1")
        let record = HangReport.web(
            duration: .milliseconds(400), during: ["scroll"], reported: 20 * Self.second, ended: Self.ended, context: context)
        #expect(record.events.map(\.detail) == ["0.40 sec, WebContent"])
        #expect(record.payload["watchdogHang"]?["during"] == ["scroll"])
        #expect(!record.notifies)
    }
}
