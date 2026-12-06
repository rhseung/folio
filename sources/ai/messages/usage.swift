import FolioDomain
import Foundation

public struct Usage: Codable, Sendable, Equatable {
    public var input_tokens: Int
    public var output_tokens: Int
    public var cache_creation_input_tokens: Int?
    public var cache_read_input_tokens: Int?

    public init(input_tokens: Int, output_tokens: Int, cache_creation_input_tokens: Int? = nil, cache_read_input_tokens: Int? = nil) {
        self.input_tokens = input_tokens
        self.output_tokens = output_tokens
        self.cache_creation_input_tokens = cache_creation_input_tokens
        self.cache_read_input_tokens = cache_read_input_tokens
    }
}

extension Usage {
    // 답의 상한이 세는 토큰이다. 캐시에서 읽은 입력은 뺀다. 도구 반복은 요청마다 앞의 대화를 다시 보내고 그 대부분이 캐시에서
    // 읽히므로, 그것까지 세면 도구를 몇 번만 불러도 상한에 닿는다.
    public var freshTokens: Int { input_tokens + (cache_creation_input_tokens ?? 0) + output_tokens }
    public var totalTokens: Int { freshTokens + (cache_read_input_tokens ?? 0) }

    // 토큰 수를 짧게 읽는 글자다("12만"). 패널의 상한 고리와 설정의 사용량이 같은 모양으로 보인다.
    public static func text(_ tokens: Int) -> String { tokens.formatted(.number.notation(.compactName)) }

    static func += (a: inout Usage, b: Usage) {
        func sum(_ x: Int?, _ y: Int?) -> Int? { x == nil && y == nil ? nil : (x ?? 0) + (y ?? 0) }
        a.input_tokens += b.input_tokens
        a.output_tokens += b.output_tokens
        a.cache_creation_input_tokens = sum(a.cache_creation_input_tokens, b.cache_creation_input_tokens)
        a.cache_read_input_tokens = sum(a.cache_read_input_tokens, b.cache_read_input_tokens)
    }
}
