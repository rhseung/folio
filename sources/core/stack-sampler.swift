import Darwin

// 다른 스레드를 잠깐 멈추고 그 스레드의 호출 스택(돌아갈 주소들)을 읽는다. 프레임 포인터를 따라가므로 심볼은 읽지 않는다.
public struct StackSampler: Sendable {
    let thread: thread_act_t

    public init(thread: thread_act_t) { self.thread = thread }

    // 부른 스레드를 가리키는 샘플러다. 멈춤 감시는 main thread에서 만들어 main thread를 읽는다.
    public static func current() -> StackSampler { StackSampler(thread: pthread_mach_thread_np(pthread_self())) }

    // arm64e 시스템 라이브러리의 돌아갈 주소에는 포인터 인증 비트가 붙어 있을 수 있다. 사용자 공간 주소는 아래 36비트 안에 있다.
    static let addressMask: UInt = 0x0000_000F_FFFF_FFFF

    // 대상 스레드를 멈춘 동안에는 malloc처럼 잠금을 잡는 일을 하지 않는다. 대상 스레드가 그 잠금을 쥔 채 멈췄으면 이 스레드가
    // 영영 기다린다. 그래서 부르는 쪽이 미리 잡은 버퍼에 주소만 적고, 심볼은 스레드를 다시 돌린 뒤 `StackFrame.frames`로 찾는다.
    // 앞이 가장 안쪽(지금 돌던) 프레임이다. 읽은 주소의 개수를 돌려준다.
    public func sample(into buffer: UnsafeMutableBufferPointer<UInt>) -> Int {
        guard !buffer.isEmpty, thread != pthread_mach_thread_np(pthread_self()) else { return 0 }
        guard thread_suspend(thread) == KERN_SUCCESS else { return 0 }
        defer { thread_resume(thread) }
        guard let (pc, fp) = registers() else { return 0 }
        buffer[0] = pc & Self.addressMask
        var count = 1
        var frame = fp
        // 프레임 기록은 [이전 프레임 포인터, 돌아갈 주소]의 두 칸이다. 깨진 스택에서도 죽지 않도록 `vm_read_overwrite`로 읽는다.
        while count < buffer.count, frame != 0, frame % UInt(MemoryLayout<UInt>.size) == 0 {
            var record: (next: UInt, ret: UInt) = (0, 0)
            var read: vm_size_t = 0
            let kr = withUnsafeMutablePointer(to: &record) { pointer in
                vm_read_overwrite(
                    mach_task_self_, vm_address_t(frame), vm_size_t(MemoryLayout<(UInt, UInt)>.size),
                    vm_address_t(UInt(bitPattern: pointer)), &read)
            }
            let ret = record.ret & Self.addressMask
            guard kr == KERN_SUCCESS, ret != 0 else { break }
            buffer[count] = ret
            count += 1
            // 스택은 아래로 자라므로 부른 쪽의 프레임은 더 높은 주소에 있다. 그렇지 않으면 깨진 사슬이라 멈춘다.
            guard record.next > frame else { break }
            frame = record.next
        }
        return count
    }

    private func registers() -> (pc: UInt, fp: UInt)? {
        #if arch(arm64)
        var state = arm_thread_state64_t()
        var count = mach_msg_type_number_t(MemoryLayout<arm_thread_state64_t>.size / MemoryLayout<natural_t>.size)
        let kr = withUnsafeMutablePointer(to: &state) { pointer in
            pointer.withMemoryRebound(to: natural_t.self, capacity: Int(count)) {
                thread_get_state(thread, ARM_THREAD_STATE64, $0, &count)
            }
        }
        guard kr == KERN_SUCCESS else { return nil }
        return (UInt(state.__pc), UInt(state.__fp))
        #elseif arch(x86_64)
        var state = x86_thread_state64_t()
        var count = mach_msg_type_number_t(MemoryLayout<x86_thread_state64_t>.size / MemoryLayout<natural_t>.size)
        let kr = withUnsafeMutablePointer(to: &state) { pointer in
            pointer.withMemoryRebound(to: natural_t.self, capacity: Int(count)) {
                thread_get_state(thread, x86_THREAD_STATE64, $0, &count)
            }
        }
        guard kr == KERN_SUCCESS else { return nil }
        return (UInt(state.__rip), UInt(state.__rbp))
        #else
        return nil
        #endif
    }
}
