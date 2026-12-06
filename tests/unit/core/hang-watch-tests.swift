import CoreFoundation
import Darwin
import Foundation
import Synchronization
import Testing

@testable import FolioCore

// 테스트의 main thread는 run loop를 돌지 않으므로, run loop를 도는 스레드를 따로 띄워 감시한다.
@Suite(.serialized)
struct HangWatchTests {
    @Test func aBlockedRunLoopIsAHangWithItsStack() async throws {
        let loop = LoopThread()
        let found = Found()
        let watch = HangWatch(runLoop: loop.runLoop, sampler: loop.sampler, breadcrumbs: Breadcrumbs(), found: found.add)
        watch.start()
        loop.perform { usleep(600_000) }
        try await found.wait()
        watch.stop()
        let hang = try #require(found.hangs.first)
        #expect(found.hangs.count == 1)
        #expect(hang.duration >= .milliseconds(550) && hang.duration < .milliseconds(900))
        // 바쁜 CI 러너에서는 감시 스레드가 50ms마다 깨지 못해 샘플 수가 들쭉날쭉하다. 스택이 잡혔는지만 본다.
        #expect(!hang.samples.isEmpty)
        #expect(hang.samples.contains { $0.contains { $0.symbol?.contains("sleep") == true } })
    }

    @Test func shortWorkAndIdleTimeAreNotHangs() async throws {
        let loop = LoopThread()
        let found = Found()
        let watch = HangWatch(runLoop: loop.runLoop, sampler: loop.sampler, breadcrumbs: Breadcrumbs(), found: found.add)
        watch.start()
        for _ in 0..<4 {
            loop.perform { usleep(120_000) }
            try await Task.sleep(for: .milliseconds(200))
        }
        watch.stop()
        #expect(found.hangs.isEmpty)
    }

    @Test func theHangCarriesTheWorkInProgressAndRecentMarks() async throws {
        let loop = LoopThread()
        let found = Found()
        let crumbs = Breadcrumbs()
        let watch = HangWatch(runLoop: loop.runLoop, sampler: loop.sampler, breadcrumbs: crumbs, found: found.add)
        watch.start()
        loop.perform {
            crumbs.mark("screen course")
            crumbs.during("action NoteAdd") { usleep(600_000) }
        }
        try await found.wait()
        watch.stop()
        let hang = try #require(found.hangs.first)
        #expect(hang.crumbs.map(\.what) == ["screen course", "action NoteAdd"])
        #expect(hang.active == ["action NoteAdd"])
    }

    // 감시 스레드와 main thread가 따로 적은 시각을 빼므로 끝이 시작보다 이를 수 있다. 그때 넘쳐서 앱이 죽었다.
    @Test func elapsedTimeStopsAtZeroWhenTheClocksCross() {
        #expect(HangWatch.elapsed(from: 100, to: 350) == 250)
        #expect(HangWatch.elapsed(from: 350, to: 100) == 0)
        #expect(HangWatch.elapsed(from: .max, to: 0) == 0)
    }

    // 짧은 단계가 쉬지 않고 바뀌는 동안 감시가 단계의 시각을 계속 읽어도 멈추지 않고, 멈춤으로 세지도 않는다.
    @Test func aRunLoopThatTurnsOverConstantlyKeepsTheWatchAlive() async throws {
        let loop = LoopThread()
        let found = Found()
        let watch = HangWatch(runLoop: loop.runLoop, sampler: loop.sampler, breadcrumbs: Breadcrumbs(), found: found.add)
        watch.start()
        let clock = ContinuousClock()
        let end = clock.now + .milliseconds(800)
        while clock.now < end {
            loop.perform {}
            await Task.yield()
        }
        watch.stop()
        #expect(found.hangs.isEmpty)
    }

    @Test func breadcrumbsKeepOnlyTheLatestMarks() {
        let crumbs = Breadcrumbs()
        for i in 0..<40 { crumbs.mark("mark \(i)") }
        let snapshot = crumbs.snapshot()
        #expect(snapshot.crumbs.count == 32)
        #expect(snapshot.crumbs.last?.what == "mark 39")
        let active = crumbs.during("reload") { crumbs.snapshot().active }
        #expect(active == ["reload"])
        #expect(crumbs.snapshot().active.isEmpty)
    }

    // 감시 비용의 대부분은 멈춘 동안의 샘플이다. 한 번에 1ms를 넘으면 50ms마다 읽는 동안 감시가 멈춤을 늘린다.
    @Test func aSampleIsCheap() {
        let loop = LoopThread()
        let buffer = UnsafeMutableBufferPointer<UInt>.allocate(capacity: 256)
        defer { buffer.deallocate() }
        let clock = ContinuousClock()
        var depth = 0
        let elapsed = clock.measure {
            for _ in 0..<200 { depth = loop.sampler.sample(into: buffer) }
        }
        #expect(depth > 2)
        #expect(elapsed / 200 < .milliseconds(1))
    }

    @Test func aThreadDoesNotSampleItself() {
        let buffer = UnsafeMutableBufferPointer<UInt>.allocate(capacity: 16)
        defer { buffer.deallocate() }
        #expect(StackSampler.current().sample(into: buffer) == 0)
    }

    @Test func framesNameTheirBinary() throws {
        let usleep = try #require(dlsym(UnsafeMutableRawPointer(bitPattern: -2), "usleep"))
        let frame = StackFrame.frame(at: UInt(bitPattern: usleep))
        #expect(frame.binary?.hasPrefix("libsystem") == true)
        #expect(frame.offset != nil)
        #expect(frame.symbol == "usleep")
    }
}

private final class Found: Sendable {
    private let state = Mutex<[HangWatch.Hang]>([])
    var hangs: [HangWatch.Hang] { state.withLock { $0 } }
    func add(_ hang: HangWatch.Hang) { state.withLock { $0.append(hang) } }

    // 멈춤은 끝난 뒤에 알려진다. 바쁜 CI 러너에서는 감시 스레드가 늦게 돌아서 고정된 시간만 기다리면 놓친다.
    func wait(upTo limit: Duration = .seconds(5)) async throws {
        let deadline = ContinuousClock.now + limit
        while hangs.isEmpty, ContinuousClock.now < deadline { try await Task.sleep(for: .milliseconds(50)) }
        // 같은 멈춤이 두 번 알려지지 않는지 볼 수 있게 조금 더 기다린다.
        try await Task.sleep(for: .milliseconds(200))
    }
}

private final class LoopThread: Sendable {
    nonisolated(unsafe) let runLoop: CFRunLoop
    let sampler: StackSampler

    init() {
        let ready = DispatchSemaphore(value: 0)
        let box = Box()
        let thread = Thread {
            box.value.withLock { $0 = (CFRunLoopGetCurrent(), StackSampler.current()) }
            // 소스가 없는 run loop는 곧바로 끝난다.
            RunLoop.current.add(NSMachPort(), forMode: .common)
            ready.signal()
            RunLoop.current.run()
        }
        thread.start()
        ready.wait()
        guard let made = box.value.withLock({ $0 }) else { preconditionFailure("the run loop thread did not start") }
        (runLoop, sampler) = made
    }

    func perform(_ body: @escaping () -> Void) {
        CFRunLoopPerformBlock(runLoop, CFRunLoopMode.commonModes.rawValue, body)
        CFRunLoopWakeUp(runLoop)
    }
}

private final class Box: Sendable {
    let value = Mutex<(CFRunLoop, StackSampler)?>(nil)
}
