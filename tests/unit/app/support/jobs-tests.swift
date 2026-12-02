import FolioDomain
import Foundation
import Testing

@testable import Folio

@MainActor
struct JobsTests {
    // 일을 끝내지 않고 붙잡아 두는 신호다. 테스트가 `open`을 켜거나 일이 취소되면 놓아 준다.
    @MainActor final class Gate {
        var open = false
        var ran = 0
        var wrote = false

        func wait() async {
            while !open, !Task.isCancelled { try? await Task.sleep(for: .milliseconds(5)) }
        }
    }

    func until(within limit: Duration = .seconds(10), _ condition: () -> Bool) async throws {
        let deadline = ContinuousClock.now + limit
        while !condition() {
            guard ContinuousClock.now < deadline else { throw CancellationError() }
            try await Task.sleep(for: .milliseconds(5))
        }
    }

    // 쓰기 전에 멈췄는지 보는 일이다. 멈추지 않았을 때만 썼다고 남긴다.
    func work(_ gate: Gate) -> @MainActor () async -> Void {
        {
            gate.ran += 1
            await gate.wait()
            if !Task.isCancelled { gate.wrote = true }
        }
    }

    @Test func aSecondStartOfARunningJobIsIgnored() async throws {
        let workspace = try fixtureWorkspace()
        let gate = Gate()
        let key = Jobs.Key.booklet(note: UUID(), kind: .proof)
        #expect(workspace.jobs.start(key, work(gate)))
        #expect(!workspace.jobs.start(key, work(gate)))
        #expect(workspace.jobs.isRunning(key))

        gate.open = true
        try await until { !workspace.jobs.isRunning(key) }
        #expect(gate.ran == 1 && gate.wrote)
        // 끝나면 다시 시작할 수 있다.
        #expect(workspace.jobs.start(key) {})
    }

    @Test func otherTargetsRunSideBySide() async throws {
        let workspace = try fixtureWorkspace()
        let (one, two) = (Gate(), Gate())
        let note = UUID()
        #expect(workspace.jobs.start(.booklet(note: note, kind: .proof), work(one)))
        #expect(workspace.jobs.start(.booklet(note: note, kind: .solve), work(two)))
        // 같은 대상을 바꾸는 단추는 진행 중인 키로 꺼진다.
        #expect(workspace.jobs.isRunning(.booklet(note: note, kind: .proof)))
        #expect(!workspace.jobs.isRunning(.lms))
        one.open = true
        two.open = true
        try await until { workspace.jobs.running.isEmpty }
        #expect(one.wrote && two.wrote)
    }

    // 멈추면 일은 쓰기 전에 그만두고, 돌아올 때까지 같은 키의 새 일은 시작하지 않는다. 돌아오면 목록에서 빠진다.
    @Test func stoppingCancelsBeforeTheWriteAndClears() async throws {
        let workspace = try fixtureWorkspace()
        let gate = Gate()
        let key = Jobs.Key.texBuild(course: UUID(), path: "Notes/a.tex")
        workspace.jobs.start(key, work(gate))
        let run = try #require(workspace.job(key))
        #expect(!run.stopping && run.stopAfter == TimeInterval(SettingItem.stopAfterSeconds.int))

        run.stop()
        #expect(workspace.job(key)?.stopping == true)
        #expect(!workspace.jobs.start(key) {})
        try await until { !workspace.jobs.isRunning(key) }
        #expect(gate.ran == 1 && !gate.wrote)
        #expect(workspace.job(key) == nil)
    }
}
