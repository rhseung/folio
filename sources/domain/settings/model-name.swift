import Foundation

// 모델 ID를 사람이 읽는 이름으로 바꾼다("claude-opus-5-5" → "Opus 5.5"). 앱에 모델 이름 표를 두지 않으므로, 작업 표에 처음 보는
// 모델이 들어와도 같은 규칙으로 읽는다. 끝의 날짜(`-20260101`)는 판을 가르는 값이라 이름에서 뺀다.
public enum ModelName {
    public static func display(_ id: String) -> String {
        var parts = id.split(separator: "-").map(String.init)
        if parts.first == "claude" { parts.removeFirst() }
        if let last = parts.last, last.count == 8, last.allSatisfy(\.isNumber) { parts.removeLast() }
        guard let family = parts.first, parts.count > 1 else { return id }
        let version = parts.dropFirst()
        guard version.allSatisfy({ $0.allSatisfy(\.isNumber) }) else { return id }
        return family.prefix(1).uppercased() + family.dropFirst() + " " + version.joined(separator: ".")
    }
}
