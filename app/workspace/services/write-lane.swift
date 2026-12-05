import Foundation

// 액션은 문서를 읽고 고친 뒤 다시 쓴다. 두 액션이 겹쳐 돌면 늦게 쓴 쪽이 먼저 쓴 쪽의 변경을 덮는다. 예전에는 모든 쓰기가
// main actor에서 돌아 겹칠 일이 없었는데, 제안 적용을 main actor 밖으로 옮기면서 쓰기를 이 잠금 하나로 줄 세운다. 화면의
// 쓰기(`Workspace.runThrowing`)는 동기로 두고 이 잠금만 잡으므로, 제안을 적용하는 중이면 그 제안 하나가 끝날 때까지 기다린다.
// 그래서 컴파일이나 그림 그리기처럼 오래 걸리는 일은 잠금 밖에서 먼저 끝내고 넘긴다(`Workspace.prebuilt`, `compiled`).
final class WriteLane: Sendable {
    private let lock = NSLock()

    func run<T>(_ body: () throws -> T) rethrows -> T {
        lock.lock()
        defer { lock.unlock() }
        return try body()
    }
}
