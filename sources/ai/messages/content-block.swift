import FolioCore
import FolioDomain
import Foundation

public enum ContentBlock: Codable, Sendable, Equatable {
    case text(String, cache: Bool = false)
    case image(Data, mediaType: String, cache: Bool = false)
    // 문제지와 풀이 PDF를 쪽 그림과 글을 함께 읽게 그대로 보낸다.
    case pdf(Data, cache: Bool = false)
    case toolResult(id: String, content: [ContentBlock], isError: Bool)
    case other(JSONValue)

    enum CodingKeys: String, CodingKey { case type, text, source, cache_control, content }
    enum ToolResultKeys: String, CodingKey { case type, content, toolUseID = "tool_use_id", isError = "is_error" }
    struct ImageSource: Codable { var type = "base64"; var media_type: String; var data: String }

    public func encode(to encoder: any Encoder) throws {
        if case .other(let raw) = self { return try raw.encode(to: encoder) }
        var c = encoder.container(keyedBy: CodingKeys.self)
        switch self {
        case .text(let text, let cache):
            try c.encode("text", forKey: .type)
            try c.encode(text, forKey: .text)
            if cache { try c.encode(CacheControl(), forKey: .cache_control) }
        case .image(let data, let mediaType, let cache):
            try c.encode("image", forKey: .type)
            try c.encode(ImageSource(media_type: mediaType, data: data.base64EncodedString()), forKey: .source)
            if cache { try c.encode(CacheControl(), forKey: .cache_control) }
        case .pdf(let data, let cache):
            try c.encode("document", forKey: .type)
            try c.encode(ImageSource(media_type: "application/pdf", data: data.base64EncodedString()), forKey: .source)
            if cache { try c.encode(CacheControl(), forKey: .cache_control) }
        case .toolResult(let id, let content, let isError):
            var r = encoder.container(keyedBy: ToolResultKeys.self)
            try r.encode("tool_result", forKey: .type)
            try r.encode(id, forKey: .toolUseID)
            try r.encode(content, forKey: .content)
            if isError { try r.encode(true, forKey: .isError) }
        case .other:
            break
        }
    }

    public init(from decoder: any Decoder) throws {
        let raw = try JSONValue(from: decoder)
        if raw["type"] == .string("text"), case .string(let text)? = raw["text"] {
            self = .text(text)
        } else {
            self = .other(raw)
        }
    }
}

extension ContentBlock {
    // 답의 블록은 받은 그대로(`other`) 다음 요청에 돌려보낸다. 생각 블록의 서명 같은 칸을 고치면 API가 거절하기 때문이다.
    public var toolUse: ToolUse? {
        guard case .other(let raw) = self, raw["type"] == .string("tool_use"), case .string(let id)? = raw["id"],
            case .string(let name)? = raw["name"]
        else { return nil }
        return ToolUse(id: id, name: name, input: raw["input"] ?? [:])
    }
}
