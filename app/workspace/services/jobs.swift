import FolioDomain
import Foundation
import Observation

// 지금 도는 오래 걸리는 일(제안 적용, 문제집과 노트 빌드, LMS 읽기)의 목록이다. 일은 대상을 이름 짓는 키 하나에 하나만 돈다. 그래서
// 같은 단추를 두 번 눌러도 두 번 돌지 않고, 같은 대상을 바꾸는 다른 단추는 `isRunning`으로 꺼진다.
@MainActor @Observable
final class Jobs {
    enum Key: Hashable, Sendable {
        // 대화 하나의 제안 적용이다. 적용하는 동안 그 대화의 다른 제안도 적용하거나 거절할 수 없다.
        case proposals(chat: UUID)
        case booklet(note: UUID, kind: ProblemKind)
        // 과목의 연습 문제집(`problem collect`)이다.
        case practice(course: UUID)
        case texBuild(course: UUID, path: String)
        case lms
    }

    struct Job {
        fileprivate let id: UUID
        let started: Date
        // 멈추기를 눌렀지만 일이 아직 돌아오지 않았다. 일은 쓰기 전에 멈추므로 쓰다 만 파일을 남기지 않지만, 돌아올 때까지는
        // 같은 키의 새 일을 시작하지 않는다. 멈춘 TeX 컴파일과 새 컴파일이 같은 빌드 폴더에 함께 쓰면 안 되기 때문이다.
        var stopping = false
        fileprivate let task: Task<Void, Never>
    }

    private(set) var running: [Key: Job] = [:]

    func isRunning(_ key: Key) -> Bool { running[key] != nil }

    func task(_ key: Key) -> Task<Void, Never>? { running[key]?.task }

    // 이미 같은 키의 일이 돌고 있으면 시작하지 않고 false를 돌려준다. 일은 main actor에서 시작하고, 끝나면 목록에서 빠진다.
    // 멈추면 일의 Task가 취소된다. 일은 기다린 뒤 쓰기 전에 `Task.isCancelled`를 보고 그만둔다.
    @discardableResult
    func start(_ key: Key, at now: Date = .now, _ work: @escaping @MainActor () async -> Void) -> Bool {
        guard running[key] == nil else { return false }
        let id = UUID()
        // Task는 이 함수가 돌아온 뒤에야 main actor에서 시작하므로, 끝나서 빼기 전에 목록에 들어가 있다.
        let task = Task { @MainActor [weak self] in
            await work()
            if self?.running[key]?.id == id { self?.running[key] = nil }
        }
        running[key] = Job(id: id, started: now, task: task)
        return true
    }

    func cancel(_ key: Key) {
        guard var job = running[key], !job.stopping else { return }
        job.stopping = true
        running[key] = job
        job.task.cancel()
    }
}
