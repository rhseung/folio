import FolioCore
import Foundation

public struct APIProvider: ClaudeProvider {
    let apiKey: @Sendable () -> String?
    let session: URLSession
    let maxRetries: Int

    public init(apiKey: @escaping @Sendable () -> String?, session: URLSession = .shared, maxRetries: Int = 2) {
        self.apiKey = apiKey
        self.session = session
        self.maxRetries = maxRetries
    }

    func urlRequest(for request: MessagesRequest) throws -> URLRequest {
        guard let key = apiKey(), !key.isEmpty else { throw ClaudeError.missingAPIKey }
        var r = URLRequest(url: ClaudeAPI.endpoint)
        r.httpMethod = "POST"
        r.timeoutInterval = 600
        r.setValue("application/json", forHTTPHeaderField: "content-type")
        r.setValue(key, forHTTPHeaderField: "x-api-key")
        r.setValue(ClaudeAPI.version, forHTTPHeaderField: "anthropic-version")
        if !request.betas.isEmpty { r.setValue(request.betas.joined(separator: ","), forHTTPHeaderField: "anthropic-beta") }
        r.httpBody = try JSONEncoder().encode(request)
        return r
    }

    public var streams: Bool { true }

    // 이 키가 쓸 수 있는 모델을 모두 읽는다. 한 쪽에 다 들어오지 않으면 `after_id`로 이어 읽는다.
    public func models() async throws -> [ModelInfo] {
        guard let key = apiKey(), !key.isEmpty else { throw ClaudeError.missingAPIKey }
        var found: [ModelInfo] = []
        var after: String?
        while true {
            var parts = URLComponents(url: ClaudeAPI.models, resolvingAgainstBaseURL: false)
            parts?.queryItems =
                [URLQueryItem(name: "limit", value: "1000")] + (after.map { [URLQueryItem(name: "after_id", value: $0)] } ?? [])
            guard let url = parts?.url else { return found }
            var r = URLRequest(url: url)
            r.setValue(key, forHTTPHeaderField: "x-api-key")
            r.setValue(ClaudeAPI.version, forHTTPHeaderField: "anthropic-version")
            let (data, response) = try await session.data(for: r)
            let status = (response as? HTTPURLResponse)?.statusCode ?? 0
            guard status == 200 else { throw ClaudeError.from(status: status, body: data) }
            let page = try JSONDecoder().decode(JSONValue.self, from: data)
            guard case .array(let rows)? = page["data"] else { return found }
            found += rows.compactMap(ModelInfo.init)
            guard page["has_more"] == .bool(true), case .string(let last)? = page["last_id"] else { return found }
            after = last
        }
    }

    public func send(_ request: MessagesRequest) async throws -> MessagesResponse {
        let urlRequest = try urlRequest(for: request)
        var attempt = 0
        while true {
            let (data, response) = try await session.data(for: urlRequest)
            let status = (response as? HTTPURLResponse)?.statusCode ?? 0
            if status == 200 { return try JSONDecoder().decode(MessagesResponse.self, from: data) }
            try await wait(after: response, status: status, body: data, attempt: &attempt)
        }
    }

    public func send(_ request: MessagesRequest, onEvent: @escaping @Sendable (StreamEvent) -> Void) async throws -> MessagesResponse {
        var streamed = request
        streamed.stream = true
        let urlRequest = try urlRequest(for: streamed)
        var attempt = 0
        while true {
            let (bytes, response) = try await session.bytes(for: urlRequest)
            let status = (response as? HTTPURLResponse)?.statusCode ?? 0
            guard status == 200 else {
                var body = Data()
                for try await byte in bytes { body.append(byte) }
                try await wait(after: response, status: status, body: body, attempt: &attempt)
                continue
            }
            // Anthropic의 SSE는 `event:` 줄 하나와 `data:` 줄 하나로 이벤트 하나를 보낸다. `lines`는 빈 줄을 건너뛰므로 빈 줄이
            // 아니라 `data:` 줄에서 이벤트를 끝낸다.
            var stream = MessageStream()
            var event = ""
            for try await line in bytes.lines {
                if line.hasPrefix("event:") {
                    event = line.dropFirst("event:".count).trimmingCharacters(in: .whitespaces)
                } else if line.hasPrefix("data:") {
                    let data = Data(line.dropFirst("data:".count).trimmingCharacters(in: .whitespaces).utf8)
                    for e in try stream.take(event, data) { onEvent(e) }
                }
            }
            return try stream.response()
        }
    }

    // 429와 5xx는 retry-after만큼 기다렸다가 다시 보낸다. 그 밖이거나 횟수를 다 쓰면 응답 본문과 함께 던진다.
    func wait(after response: URLResponse, status: Int, body: Data, attempt: inout Int) async throws {
        let error = ClaudeError.from(status: status, body: body)
        guard status == 429 || status >= 500, attempt < maxRetries, error != .spendLimit else { throw error }
        attempt += 1
        let after = (response as? HTTPURLResponse)?.value(forHTTPHeaderField: "retry-after").flatMap(Double.init) ?? Double(attempt * 2)
        try await Task.sleep(for: .seconds(min(after, 30)))
    }
}
