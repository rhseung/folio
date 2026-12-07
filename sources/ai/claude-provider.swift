import Foundation

public protocol ClaudeProvider: Sendable {
    func send(_ request: MessagesRequest) async throws -> MessagesResponse
    func send(_ request: MessagesRequest, onEvent: @escaping @Sendable (StreamEvent) -> Void) async throws -> MessagesResponse
    // 답을 쓰는 대로 넘긴다. 넘기는 프로바이더는 턴과 도구 호출 이벤트도 스스로 보내므로 도구 반복이 다시 보내지 않는다.
    var streams: Bool { get }
    // 모델이 빈 요청도 받는다. API는 모델 없이는 받지 않고, 모델을 보지 않는 가짜 프로바이더만 받는다.
    var picksModel: Bool { get }
}

extension ClaudeProvider {
    public var streams: Bool { false }
    public var picksModel: Bool { false }

    public func send(_ request: MessagesRequest, onEvent: @escaping @Sendable (StreamEvent) -> Void) async throws -> MessagesResponse {
        try await send(request)
    }
}
