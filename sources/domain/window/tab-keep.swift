import Foundation

public enum TabKeep {
    public struct Policy: Equatable, Sendable {
        public var limit: Int
        public var idle: TimeInterval

        public init(limit: Int, idle: TimeInterval) {
            self.limit = limit
            self.idle = idle
        }
    }

    // 뒤에 살려 둘 탭의 수를 기기 메모리에서 정한다. 버린 탭은 돌아올 때 화면을 다시 만들어 노트와 PDF가 1초쯤 늦게 뜨므로,
    // 메모리가 넉넉한 기기는 더 남긴다. 탭 하나를 가장 비싼 노트(약 270MB)로 보고 메모리의 1/8까지 쓴다. 8GB에서 셋,
    // 16GB에서 일곱이고, 열 개를 넘기지 않는다. 메모리가 모자라면 시스템의 압박 알림이 뒤의 탭을 모두 버린다.
    public static func limit(memory bytes: UInt64) -> Int {
        let budget = Double(bytes) / 8
        return Swift.min(10, Swift.max(3, Int(budget / 270_000_000)))
    }

    // 녹음을 재생하는 탭을 버리면 듣던 것이 멈추므로, 재생 중인 탭은 시간이나 메모리 압박과 상관없이 남기고 다른
    // 탭이 나눠 쓰는 `limit`에도 세지 않는다.
    public static func alive<ID: Hashable>(
        selected: ID, alive: Set<ID>, left: [ID: Date], now: Date, policy: Policy,
        pressure: Bool = false, playing: Set<ID> = []
    ) -> Set<ID> {
        let playing = playing.intersection(alive).union([selected])
        guard !pressure else { return playing }
        let behind = alive.subtracting(playing)
            .map { (id: $0, left: left[$0] ?? now) }
            .filter { now.timeIntervalSince($0.left) < policy.idle }
            .sorted { $0.left > $1.left }
            .prefix(max(0, policy.limit))
        return Set(behind.map(\.id)).union(playing)
    }
}
