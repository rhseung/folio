import FolioCore
import FolioDomain
import FolioStorage
import Foundation
import Testing

struct DiagnosticStoreTests {
    let store = DiagnosticStore(url: URL.temporaryDirectory.appending(path: UUID().uuidString, directoryHint: .isDirectory))

    func record(at seconds: TimeInterval) -> DiagnosticRecord {
        let date = Date(timeIntervalSince1970: seconds)
        return DiagnosticRecord(
            source: .diagnostic, received: date, span: DateInterval(start: date, duration: 0),
            payload: ["hangDiagnostics": [["diagnosticMetaData": ["hangDuration": "2 sec"]]]])
    }

    @Test func recordsComeBackNewestFirst() throws {
        #expect(store.all().isEmpty)
        let old = record(at: 1_794_000_000), new = record(at: 1_794_100_000)
        try store.add([old])
        try store.add([new])
        #expect(store.all().map(\.id) == [new.id, old.id])
        #expect(store.all().first?.events.first?.detail == "2 sec")
    }

    @Test func aBrokenFileDoesNotHideTheRest() throws {
        let kept = record(at: 1_794_000_000)
        try store.add([kept])
        try Data("{".utf8).write(to: store.url.appending(path: "report-broken.json"))
        #expect(store.all().map(\.id) == [kept.id])
    }

    @Test func seenSurvivesRemovingTheReports() throws {
        #expect(store.seenThrough == nil)
        try store.add([record(at: 1_794_000_000)])
        try store.markSeen(through: Date(timeIntervalSince1970: 1_794_000_000))
        try store.removeAll()
        #expect(store.all().isEmpty)
        #expect(store.seenThrough == Date(timeIntervalSince1970: 1_794_000_000))
    }

    @Test func oldReportsAreTrimmedOnceAndHugeOnesWaitForIt() async throws {
        let store = store
        let old = try await DeepStack.run { () -> Result<DiagnosticRecord, any Error> in
            Result {
                // 줄이기 전 보고는 갈래가 많고 들여 써서 커진다. 0.7.22가 쓰던 꼴로 쓰면 이 트리(갈래가 둘씩인 15단)는 `readLimit`을 넘는다.
                var tree: JSONValue = ["sampleCount": 1, "subFrames": []]
                for _ in 0..<15 {
                    tree = ["sampleCount": 2, "binaryName": "Folio", "binaryUUID": "6F9619FF-8B86-D011", "subFrames": [tree, tree]]
                }
                let roots: JSONValue = ["callStacks": [["callStackRootFrames": [tree]]]]
                var old = DiagnosticRecord(
                    source: .diagnostic, received: .now, span: DateInterval(start: .now, duration: 0),
                    payload: ["hangDiagnostics": [["diagnosticMetaData": ["hangDuration": "2 sec"]]]])
                old.schemaVersion = 1
                old.payload = ["hangDiagnostics": [["callStackTree": roots, "diagnosticMetaData": ["hangDuration": "2 sec"]]]]
                try FileManager.default.createDirectory(at: store.url, withIntermediateDirectories: true)
                try DiagnosticExport.encoder.encode(old).write(to: store.url.appending(path: "report-\(old.id).json"))
                return old
            }
        }.get()
        #expect(store.all().isEmpty)
        #expect(await DeepStack.run { store.trimOld() })
        #expect(store.all().map(\.id) == [old.id])
        #expect(store.all().first?.isTrimmed == true)
        #expect(store.all().first?.events.first?.detail == "2 sec")
        #expect(await !DeepStack.run { store.trimOld() })
    }

    @Test func savedHangsReadBackAndOnlyTheLatestAreKept() throws {
        let hang = HangWatch.Hang(began: 0, duration: .milliseconds(300), samples: [])
        let end = Date(timeIntervalSince1970: 1_794_800_000)
        let records = (0..<5).map { i in
            HangReport.record(hang, ended: end.addingTimeInterval(Double(i)), appVersion: "0.7.25", osVersion: "macOS")
        }
        for record in records { try store.add([record]) }
        try store.add([record(at: 1_794_000_000)])
        #expect(Set(store.all().filter { $0.source == .watchdog }.map(\.id)) == Set(records.map(\.id)))
        store.prune(keepingHangs: 2)
        #expect(Set(store.all().filter { $0.source == .watchdog }.map(\.id)) == Set(records.suffix(2).map(\.id)))
        // MetricKit 보고는 지우지 않는다.
        #expect(store.all().count == 3)
    }
}
