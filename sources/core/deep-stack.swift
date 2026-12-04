import Foundation

// 줄이기 전의 MetricKit 호출 스택 트리는 중첩이 500단을 넘는다. 이런 `JSONValue`는 읽고 비교하고 해제할 때마다 단마다
// 재귀하므로, 스택이 512KB인 GCD와 Swift 동시성의 스레드에서는 넘친다(디버그 빌드의 테스트에서 SIGBUS로 죽었다). 그래서 그런
// 값을 다루는 일은 스택을 크게 잡은 스레드에서 한다.
public enum DeepStack {
    static let size = 64 << 20

    public static func run<T: Sendable>(_ body: @escaping @Sendable () -> T) async -> T {
        await withCheckedContinuation { finished in
            let thread = Thread { finished.resume(returning: body()) }
            thread.stackSize = size
            thread.start()
        }
    }
}
