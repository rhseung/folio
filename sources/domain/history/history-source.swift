import Foundation

// 변경을 시킨 곳이다. 파일에 남는 값이라 바꾸지 않는다.
public enum HistorySource: String, Codable, Sendable, CaseIterable {
    case app
    // 앱 안의 Claude 패널에서 승인한 제안이다.
    case panel
    case cli
    // 앱 밖의 Claude다. `mcp`는 같은 Mac의 `folio mcp`, `remote`는 원격 MCP 서버를 거친 것이다.
    case mcp
    case remote

    public var isClaude: Bool { self != .app && self != .cli }
    // 사용자가 화면에서 보지 않은 변경이다. 오늘 화면의 띠가 이것만 보인다.
    public var isOutsideClaude: Bool { self == .mcp || self == .remote }
}

extension HistorySource {
    public var text: String {
        switch self {
        case .app: String(localized: .historySourceApp)
        case .panel: String(localized: .historySourcePanel)
        case .cli: String(localized: .historySourceCli)
        case .mcp, .remote: String(localized: .historySourceClaude)
        }
    }
}
