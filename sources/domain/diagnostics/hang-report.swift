import FolioCore
import Foundation

// 앱이 스스로 잡은 멈춤(`HangWatch`)과 노트 미리보기의 긴 작업을 진단 기록 하나로 만든다. MetricKit의 멈춤 보고와 같은 이름의
// 칸(`hangDuration`, `callStackTree`, 프레임의 `binaryName`과 `offsetIntoBinaryTextSegment`)을 써서 같은 방법으로 읽는다.
public enum HangReport {
    public enum Origin: String, Sendable {
        case main
        // 노트 미리보기의 WebContent 프로세스다. 앱의 main thread와 따로 돌아서 앱의 감시로는 보이지 않는다.
        case web
    }

    static let key = "watchdogHang"  // strings: data, report JSON key

    public struct Context: Sendable {
        public var crumbs: [Breadcrumbs.Crumb]
        public var active: [String]
        public var appVersion: String
        public var osVersion: String

        public init(crumbs: [Breadcrumbs.Crumb], active: [String], appVersion: String, osVersion: String) {
            self.crumbs = crumbs
            self.active = active
            self.appVersion = appVersion
            self.osVersion = osVersion
        }
    }

    public static func record(_ hang: HangWatch.Hang, ended: Date, appVersion: String, osVersion: String) -> DiagnosticRecord {
        let context = Context(crumbs: hang.crumbs, active: hang.active, appVersion: appVersion, osVersion: osVersion)
        var fields = self.fields(.main, duration: hang.duration, began: hang.began, context: context)
        fields["sampleCount"] = .number(Double(hang.samples.count))
        fields["callStackTree"] = [
            "callStackPerThread": true,
            "callStacks": [["threadAttributed": true, "callStackRootFrames": .array(tree(hang.samples))]],
        ]
        return make(fields, duration: hang.duration, ended: ended)
    }

    // 페이지는 긴 작업이 끝난 뒤에 알리므로, 그 작업이 시작한 때는 알린 때에서 길이를 뺀 때다.
    public static func web(
        duration: Duration, during: [String], reported: UInt64, ended: Date, context: Context
    ) -> DiagnosticRecord {
        let began = reported &- HangWatch.nanoseconds(duration)
        var fields = self.fields(.web, duration: duration, began: began, context: context)
        fields["during"] = .array(during.map(JSONValue.string))
        return make(fields, duration: duration, ended: ended)
    }

    static func fields(_ origin: Origin, duration: Duration, began: UInt64, context: Context) -> [String: JSONValue] {
        [
            "thread": .string(origin.rawValue),
            "hangDuration": .string(text(duration)),
            "appVersion": .string(context.appVersion),
            "osVersion": .string(context.osVersion),
            "active": .array(context.active.map(JSONValue.string)),
            // 표지의 시각은 기기의 uptime이라 다른 곳에서 뜻이 없다. 멈춤이 시작하기 몇 초 전이었는지로 바꿔 둔다.
            "breadcrumbs": .array(
                context.crumbs.map { crumb in
                    ["what": .string(crumb.what), "secondsBefore": .number(seconds(Int64(began) - Int64(crumb.at)))]
                }),
        ]
    }

    static func make(_ fields: [String: JSONValue], duration: Duration, ended: Date) -> DiagnosticRecord {
        let span = DateInterval(start: ended.addingTimeInterval(-seconds(duration)), end: ended)
        return DiagnosticRecord(source: .watchdog, received: ended, span: span, payload: [key: .object(fields)])
    }

    // MetricKit이 멈춘 길이를 적는 꼴("3.2 sec")과 같게 적는다.
    static func text(_ duration: Duration) -> String {
        String(format: "%.2f sec", seconds(duration))  // strings: data, MetricKit duration format
    }

    static func seconds(_ duration: Duration) -> Double { Double(HangWatch.nanoseconds(duration)) / 1e9 }
    static func seconds(_ nanoseconds: Int64) -> Double { (Double(nanoseconds) / 1e6).rounded() / 1e3 }

    // 샘플을 부른 쪽(바깥)부터 쌓은 트리로 만든다. 같은 경로를 지난 샘플이 한 갈래로 모여, `DiagnosticTrim`이 가장 많이 잡힌
    // 경로 하나를 남긴다.
    static func tree(_ samples: [[StackFrame]]) -> [JSONValue] {
        let root = Node(frame: StackFrame(address: 0))
        for sample in samples {
            var node = root
            for frame in sample.reversed() {
                node = node.child(frame)
                node.samples += 1
            }
        }
        return root.children.map(\.json)
    }

    private final class Node {
        let frame: StackFrame
        var samples = 0
        var children: [Node] = []
        private var index: [UInt: Node] = [:]

        init(frame: StackFrame) { self.frame = frame }

        func child(_ frame: StackFrame) -> Node {
            if let known = index[frame.address] { return known }
            let node = Node(frame: frame)
            index[frame.address] = node
            children.append(node)
            return node
        }

        // 깊이는 샘플의 깊이(`HangWatch.depthLimit`)를 넘지 않는다.
        var json: JSONValue {
            var fields: [String: JSONValue] = [
                "address": .number(Double(frame.address)), "sampleCount": .number(Double(samples)),
                "subFrames": .array(children.map(\.json)),
            ]
            if let binary = frame.binary { fields["binaryName"] = .string(binary) }
            if let offset = frame.offset { fields["offsetIntoBinaryTextSegment"] = .number(Double(offset)) }
            if let symbol = frame.symbol { fields["symbolName"] = .string(symbol) }
            return .object(fields)
        }
    }
}
