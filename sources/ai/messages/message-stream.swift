import FolioCore
import Foundation

// Messages API의 SSE 이벤트를 받는 대로 넘기고, 끝나면 한 번에 받은 것과 같은 응답으로 모은다
// (https://platform.claude.com/docs/en/build-with-claude/streaming). 도구를 돌 때 응답의 블록을 그대로 돌려보내야 하므로
// 생각 블록의 서명과 도구 입력도 빠짐없이 모은다.
struct MessageStream {
    private var message: JSONValue?
    private var blocks: [Int: JSONValue] = [:]
    private var inputs: [Int: String] = [:]

    mutating func take(_ type: String, _ data: Data) throws -> [StreamEvent] {
        let event = try JSONDecoder().decode(JSONValue.self, from: data)
        let index = if case .number(let n)? = event["index"] { Int(n) } else { 0 }
        switch type {
        case "message_start":
            message = event["message"]
            return [.turn]
        case "content_block_start":
            guard let block = event["content_block"] else { return [] }
            blocks[index] = block
            if block["type"] == .string("tool_use"), case .string(let name)? = block["name"] {
                inputs[index] = ""
                return [.tool(name)]
            }
            return []
        case "content_block_delta":
            guard let delta = event["delta"] else { return [] }
            switch delta["type"] {
            case .string("text_delta"):
                guard case .string(let piece)? = delta["text"] else { return [] }
                append(piece, to: "text", at: index)
                return [.text(piece)]
            case .string("input_json_delta"):
                guard case .string(let piece)? = delta["partial_json"] else { return [] }
                inputs[index, default: ""] += piece
                return [.toolInput(piece)]
            case .string("thinking_delta"):
                if case .string(let piece)? = delta["thinking"] { append(piece, to: "thinking", at: index) }
            case .string("signature_delta"):
                if let signature = delta["signature"] { blocks[index]?["signature"] = signature }
            default: break
            }
            return []
        case "content_block_stop":
            // 입력이 없는 도구 호출은 조각을 보내지 않으므로 빈 객체다.
            if let json = inputs.removeValue(forKey: index) {
                blocks[index]?["input"] = json.isEmpty ? [:] : try JSONDecoder().decode(JSONValue.self, from: Data(json.utf8))
            }
            return []
        case "message_delta":
            if let reason = event["delta"]?["stop_reason"] { message?["stop_reason"] = reason }
            // 사용량은 이 이벤트의 값이 누적값이라 덮어쓴다.
            if case .object(let usage)? = event["usage"] {
                for (key, value) in usage where value != .null { message?["usage"]?[key] = value }
            }
            return []
        case "error":
            // 스트림 중의 오류는 HTTP 상태 없이 온다. 화면이 상태로 이유를 고르므로 같은 오류의 HTTP 상태로 바꾼다.
            let status =
                switch event["error"]?["type"] {
                case .string("overloaded_error"): 529
                case .string("rate_limit_error"): 429
                case .string("request_too_large"): 413
                default: 500
                }
            throw ClaudeError.http(status: status, body: String(bytes: data, encoding: .utf8) ?? "")
        default:
            return []
        }
    }

    func response() throws -> MessagesResponse {
        guard var message else { throw ClaudeError.invalidOutput("stream ended before message_start") }
        message["content"] = .array(blocks.sorted { $0.key < $1.key }.map(\.value))
        return try JSONDecoder().decode(MessagesResponse.self, from: JSONEncoder().encode(message))
    }

    private mutating func append(_ piece: String, to key: String, at index: Int) {
        let before = if case .string(let s)? = blocks[index]?[key] { s } else { "" }
        blocks[index]?[key] = .string(before + piece)
    }
}
