import Synchronization

// 멈춤이 났을 때 앱이 무엇을 하고 있었는지 남기는 표지다. 최근 표지 몇 개와 지금 진행 중인 일을 든다.
// 표지에는 화면 종류나 액션 이름처럼 코드에 적힌 이름만 넣는다. 파일 이름, 과목 이름, 노트 내용은 넣지 않는다.
public final class Breadcrumbs: Sendable {
    public struct Crumb: Hashable, Sendable {
        // 잠든 시간을 세지 않는 시각(`HangWatch.uptime()`)이다. 멈춘 구간과 같은 시계로 비교한다.
        public var at: UInt64
        public var what: String

        public init(at: UInt64, what: String) {
            self.at = at
            self.what = what
        }
    }

    public static let shared = Breadcrumbs()

    static let limit = 32

    private struct State {
        var crumbs: [Crumb] = []
        var active: [Int: String] = [:]
        var next = 0
    }

    private let state = Mutex(State())

    public init() {}

    public func mark(_ what: String) {
        let crumb = Crumb(at: HangWatch.uptime(), what: what)
        state.withLock { state in
            state.crumbs.append(crumb)
            if state.crumbs.count > Self.limit { state.crumbs.removeFirst(state.crumbs.count - Self.limit) }
        }
    }

    // 일이 끝날 때까지 진행 중인 일로 둔다. 멈춤이 이 일 안에서 났으면 보고의 `active`에 남는다.
    public func during<T>(_ what: String, _ body: () throws -> T) rethrows -> T {
        mark(what)
        let key = state.withLock { state in
            defer { state.next += 1 }
            state.active[state.next] = what
            return state.next
        }
        defer { _ = state.withLock { $0.active.removeValue(forKey: key) } }
        return try body()
    }

    public func snapshot() -> (crumbs: [Crumb], active: [String]) {
        state.withLock { state in (state.crumbs, state.active.sorted { $0.key < $1.key }.map(\.value)) }
    }
}
