import Foundation

// 같은 원인으로 실패한 파일을 한 덩이로 묶는다. 디스크가 가득 차면 모든 파일이 같은 이유로 실패하므로, 파일마다 적으면 창이
// 화면보다 길어진다.
public enum FailureSummary {
    public struct Item: Hashable, Sendable {
        public var name: String
        public var reason: ErrorReason
        public var trace: ErrorTrace

        public init(name: String, reason: ErrorReason, trace: ErrorTrace = ErrorTrace(links: [])) {
            self.name = name
            self.reason = reason
            self.trace = trace
        }
    }

    public static let namesShown = 3

    // 원인마다 문구와 파일 이름을 한 덩이로 돌려준다. 원인의 순서는 처음 나온 순서다.
    public static func blocks(_ items: [Item]) -> [String] {
        var order: [ErrorReason] = []
        var names: [ErrorReason: [String]] = [:]
        for item in items {
            if names[item.reason] == nil { order.append(item.reason) }
            names[item.reason, default: []].append(item.name)
        }
        return order.map { reason in reason.text + "\n" + list(names[reason] ?? []) }
    }

    // iCloud와 APFS는 한글 파일 이름을 자모로 풀어(NFD) 돌려주는 일이 있다. 그대로 보이면 글자가 낱자로 흩어진다.
    public static func list(_ names: [String]) -> String {
        let shown = names.prefix(namesShown).map(\.precomposedStringWithCanonicalMapping).joined(separator: ", ")
        let rest = names.count - namesShown
        return rest > 0 ? String(localized: .errorReasonFilesMore(shown, rest)) : shown
    }
}
