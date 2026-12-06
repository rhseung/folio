import CoreFoundation
import Darwin
import Foundation
import Synchronization

// 한 스레드의 run loop가 한 단계에 250ms 넘게 머물면 멈춤으로 본다. 250ms는 Apple이 멈춤(hang)으로 세는 기준이다.
// run loop 관찰자가 단계가 바뀐 시각만 적고, 감시 스레드가 그 시각을 보고 멈춘 동안 대상 스레드의 호출 스택을 샘플로 읽는다.
// 대상 스레드에 신호를 보내 답을 기다리는 방식은 쉬는 앱의 main thread를 1초에 여러 번 깨우므로 쓰지 않는다.
public final class HangWatch: Sendable {
    public struct Hang: Sendable {
        public var began: UInt64
        public var duration: Duration
        // 샘플마다 앞이 가장 안쪽 프레임이다.
        public var samples: [[StackFrame]]
        public var crumbs: [Breadcrumbs.Crumb]
        public var active: [String]

        public init(
            began: UInt64, duration: Duration, samples: [[StackFrame]], crumbs: [Breadcrumbs.Crumb] = [], active: [String] = []
        ) {
            self.began = began
            self.duration = duration
            self.samples = samples
            self.crumbs = crumbs
            self.active = active
        }
    }

    public static let threshold: Duration = .milliseconds(250)
    // 쉬는 동안에는 드물게 보고, 멈춘 동안에는 샘플을 자주 읽는다.
    static let idleTick: Duration = .milliseconds(100)
    static let sampleTick: Duration = .milliseconds(50)
    // 10초 넘게 멈추면 그 뒤의 샘플은 같은 자리를 되풀이할 뿐이라 읽지 않는다.
    static let sampleLimit = 200
    static let depthLimit = 256

    // CFRunLoop은 어느 스레드에서 관찰자를 더하고 빼도 된다.
    nonisolated(unsafe) private let runLoop: CFRunLoop
    private let sampler: StackSampler
    private let breadcrumbs: Breadcrumbs
    private let found: @Sendable (Hang) -> Void
    private let phase = PhaseClock()
    private let stopped = Atomic(false)
    nonisolated(unsafe) private let observer: CFRunLoopObserver

    // `runLoop`은 `sampler`가 가리키는 스레드의 run loop여야 한다.
    public init(
        runLoop: CFRunLoop, sampler: StackSampler, breadcrumbs: Breadcrumbs = .shared, found: @escaping @Sendable (Hang) -> Void
    ) {
        self.runLoop = runLoop
        self.sampler = sampler
        self.breadcrumbs = breadcrumbs
        self.found = found
        observer = CFRunLoopObserverCreateWithHandler(nil, CFRunLoopActivity.allActivities.rawValue, true, 0) {
            [phase] _, activity in phase.moved(to: activity)
        }
    }

    @MainActor
    public static func mainThread(found: @escaping @Sendable (Hang) -> Void) -> HangWatch {
        HangWatch(runLoop: CFRunLoopGetMain(), sampler: .current(), found: found)
    }

    // 잠든 동안을 세지 않는 시계다. 덮개를 닫았다 연 시간을 멈춤으로 세지 않는다.
    public static func uptime() -> UInt64 { clock_gettime_nsec_np(CLOCK_UPTIME_RAW) }

    public func start() {
        CFRunLoopAddObserver(runLoop, observer, .commonModes)
        let thread = Thread { [self] in watch() }
        thread.name = "Folio hang watch"  // strings: data, thread name
        // utility 이하의 스레드는 커널이 타이머를 몰아 깨워서 100ms 잠이 수백 ms가 되고, 400ms짜리 멈춤을 놓쳤다.
        thread.qualityOfService = .userInitiated
        thread.start()
    }

    public func stop() {
        stopped.store(true, ordering: .relaxed)
        CFRunLoopObserverInvalidate(observer)
    }

    private func watch() {
        let buffer = UnsafeMutableBufferPointer<UInt>.allocate(capacity: Self.depthLimit)
        defer { buffer.deallocate() }
        var hang: (generation: UInt64, start: UInt64)?
        var samples: [[UInt]] = []
        var context: (crumbs: [Breadcrumbs.Crumb], active: [String]) = ([], [])
        while !stopped.load(ordering: .relaxed) {
            Thread.sleep(forTimeInterval: Self.seconds(hang == nil ? Self.idleTick : Self.sampleTick))
            // 지금 시각은 lock 안에서 읽는다. 밖에서 먼저 읽으면 그 사이에 main thread가 더 늦은 시작 시각을 적어서 `now`가 시작보다
            // 이를 수 있다.
            let (now, current) = phase.state.withLock { (Self.uptime(), $0) }
            if let open = hang {
                if current.generation != open.generation {
                    let end = current.ended.flatMap { $0.generation == open.generation ? $0.end : nil } ?? current.start
                    report(began: open.start, end: end, samples: samples, context: context)
                    (hang, samples) = (nil, [])
                } else if samples.count < Self.sampleLimit {
                    samples.append(sample(into: buffer))
                }
            } else if current.busy, Self.elapsed(from: current.start, to: now) >= Self.nanoseconds(Self.threshold) {
                hang = (current.generation, current.start)
                // 표지는 멈춘 일이 끝나기 전에 읽어야 그 일이 진행 중인 일로 남는다. 대상 스레드를 멈추기 전에 읽는다.
                context = breadcrumbs.snapshot()
                samples = [sample(into: buffer)]
            }
        }
    }

    // 샘플을 읽는 동안에는 배열을 만들지 않는다(`StackSampler.sample`). 대상 스레드를 다시 돌린 뒤에 복사한다.
    private func sample(into buffer: UnsafeMutableBufferPointer<UInt>) -> [UInt] {
        let count = sampler.sample(into: buffer)
        return Array(buffer.prefix(count))
    }

    private func report(
        began: UInt64, end: UInt64, samples: [[UInt]], context: (crumbs: [Breadcrumbs.Crumb], active: [String])
    ) {
        // 디버거가 멈춰 둔 시간은 멈춤이 아니다.
        guard !Self.debuggerAttached() else { return }
        var symbols: [UInt: StackFrame] = [:]
        let frames = samples.map { addresses in
            addresses.map { address in
                if let known = symbols[address] { return known }
                let frame = StackFrame.frame(at: address)
                symbols[address] = frame
                return frame
            }
        }
        found(
            Hang(
                began: began, duration: .nanoseconds(Int64(clamping: Self.elapsed(from: began, to: end))),
                samples: frames.filter { !$0.isEmpty },
                crumbs: context.crumbs, active: context.active))
    }

    static func debuggerAttached() -> Bool {
        var info = kinfo_proc()
        var size = MemoryLayout<kinfo_proc>.stride
        var name: [Int32] = [CTL_KERN, KERN_PROC, KERN_PROC_PID, getpid()]
        guard sysctl(&name, u_int(name.count), &info, &size, nil, 0) == 0 else { return false }
        return info.kp_proc.p_flag & P_TRACED != 0
    }

    public static func nanoseconds(_ duration: Duration) -> UInt64 {
        let (seconds, attoseconds) = duration.components
        return UInt64(seconds) * 1_000_000_000 + UInt64(attoseconds / 1_000_000_000)
    }

    // 두 스레드가 적은 시각을 빼므로 순서가 뒤집혀도 앱을 멈추지 않게 0에서 멈춘다. `UInt64`를 그냥 빼면 넘쳐서 앱이 죽었다.
    static func elapsed(from start: UInt64, to end: UInt64) -> UInt64 { end > start ? end - start : 0 }

    static func seconds(_ duration: Duration) -> TimeInterval { TimeInterval(nanoseconds(duration)) / 1e9 }
}

// run loop 관찰자는 단계가 바뀔 때마다 main thread에서 불리므로 시각만 적는다.
private final class PhaseClock: Sendable {
    struct Phase {
        var generation: UInt64 = 0
        var start: UInt64 = 0
        var busy = false
        // 바로 전에 끝난 긴 단계다. 감시 스레드가 한 tick 늦게 보아도 정확한 끝 시각을 쓴다.
        var ended: (generation: UInt64, end: UInt64)?
    }

    let state = Mutex(Phase())

    func moved(to activity: CFRunLoopActivity) {
        let now = HangWatch.uptime()
        state.withLock { phase in
            if phase.busy, HangWatch.elapsed(from: phase.start, to: now) >= HangWatch.nanoseconds(HangWatch.threshold) {
                phase.ended = (phase.generation, now)
            }
            phase.generation &+= 1
            phase.start = now
            // 기다리기 직전부터 깨어날 때까지는 할 일이 없어 쉬는 중이다.
            phase.busy = activity != .beforeWaiting && activity != .exit
        }
    }
}
