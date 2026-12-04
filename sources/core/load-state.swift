import Foundation

public struct LoadState<Value: Sendable>: Sendable {
    public enum Phase: Equatable, Sendable {
        case waiting, ready, refreshing, failed
    }

    public private(set) var value: Value?
    public private(set) var failure: String?
    public private(set) var loading = false
    // 읽기를 시작할 때마다 하나씩 올린다. 앞선 읽기가 늦게 끝나 새 읽기의 결과를 옛 값으로 덮지 않게, 끝난 읽기가 가진 번호가
    // 지금 번호와 다르면 결과를 버린다.
    private var generation = 0

    public init(_ value: Value? = nil) { self.value = value }

    public var phase: Phase {
        if loading { return value == nil ? .waiting : .refreshing }
        if failure != nil, value == nil { return .failed }
        return value == nil ? .waiting : .ready
    }

    public mutating func start() -> Int {
        generation += 1
        loading = true
        return generation
    }

    @discardableResult
    public mutating func finish(_ result: Result<Value, any Error>, of started: Int) -> Bool {
        guard started == generation else { return false }
        loading = false
        switch result {
        case .success(let new): value = new; failure = nil
        case .failure(let error): failure = String(describing: error)
        }
        return true
    }

    // 읽기를 main actor 밖에서 한다. 화면은 이 동안 그대로 그려지고, 결과만 `finish`로 돌아온다.
    public static func read(_ body: @escaping @Sendable () throws -> Value) async -> Result<Value, any Error> {
        await Task.detached(priority: .userInitiated) { Result { try body() } }.value
    }
}
