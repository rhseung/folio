import Foundation

// 모델 ID를 사람이 읽는 이름으로 바꾼다("claude-opus-5-5" → "Opus 5.5"). 앱에 모델 이름 표를 두지 않으므로, 작업 표에 처음 보는
// 모델이 들어와도 같은 규칙으로 읽는다. 끝의 날짜(`-20260101`)는 판을 가르는 값이라 이름에서 뺀다.
public enum ModelName {
    // 로고를 고르는 모델의 계열이다. OpenRouter의 ID는 `openai/gpt-…`처럼 제공자가 앞에 붙으므로 그것을 쓴다.
    public static func family(_ id: String) -> String {
        if let slash = id.firstIndex(of: "/") {
            let rest = id[id.index(after: slash)...]
            return rest.hasPrefix("claude") ? "claude" : String(id[..<slash])
        }
        return String(id.prefix { $0 != "-" })
    }

    public static func display(_ id: String) -> String {
        let id = id.firstIndex(of: "/").map { String(id[id.index(after: $0)...]) } ?? id
        var parts = id.split(separator: "-").map(String.init)
        if parts.first == "claude" { parts.removeFirst() }
        if let last = parts.last, last.count == 8, last.allSatisfy(\.isNumber) { parts.removeLast() }
        guard let family = parts.first, parts.count > 1 else { return id }
        let version = parts.dropFirst()
        guard version.allSatisfy({ $0.allSatisfy(\.isNumber) }) else { return id }
        return family.prefix(1).uppercased() + family.dropFirst() + " " + version.joined(separator: ".")
    }
}
