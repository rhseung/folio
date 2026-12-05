import FolioCore
import Foundation

public struct ToolSpec: Sendable, Equatable {
    public var name: String
    public var command: String
    public var summary: String
    public var inputSchema: JSONValue
    public var write: Bool
    // 지우거나 옮기는 액션이다. MCP는 이것을 `destructiveHint`로 알린다.
    public var removes: Bool
    // Claude 패널에 처음부터 여는 도구다. 나머지는 `action_search`로 찾아 `action_run`으로 부른다.
    public var panel: Bool
    // 답이 쌓은 제안의 사본에서 읽는다. 이 기기의 검색 색인처럼 사본에 없는 것을 읽는 도구만 끈다(`LocalIndexRead`).
    public var staged = true
    // 짧은 이름이다. 없으면 `summary`를 쓴다.
    public var title: String?
    public var phrases: [String] = []
    public var examples: [String] = []
}
