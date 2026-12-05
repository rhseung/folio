import Darwin

// 호출 스택의 한 프레임이다. MetricKit 보고의 프레임과 같은 값(바이너리 이름, 그 바이너리 안의 오프셋)을 두어, 같은 방법으로
// 심볼을 찾는다.
public struct StackFrame: Hashable, Sendable {
    public var address: UInt
    public var binary: String?
    public var offset: UInt?
    public var symbol: String?

    public init(address: UInt, binary: String? = nil, offset: UInt? = nil, symbol: String? = nil) {
        self.address = address
        self.binary = binary
        self.offset = offset
        self.symbol = symbol
    }

    // `dladdr`은 dyld의 잠금을 잡으므로 샘플을 읽는 동안이 아니라 대상 스레드를 다시 돌린 뒤에 부른다.
    public static func frame(at address: UInt) -> StackFrame {
        var info = Dl_info()
        guard let pointer = UnsafeRawPointer(bitPattern: address), dladdr(pointer, &info) != 0 else {
            return StackFrame(address: address)
        }
        // 바이너리는 경로가 아니라 이름만 둔다. 앱의 경로에는 사용자 이름이 들어간다.
        let binary = info.dli_fname.map { String(cString: $0).split(separator: "/").last.map(String.init) ?? "" }
        let base = info.dli_fbase.map { UInt(bitPattern: $0) }
        return StackFrame(
            address: address, binary: binary, offset: base.map { address &- $0 }, symbol: info.dli_sname.map { String(cString: $0) })
    }
}
