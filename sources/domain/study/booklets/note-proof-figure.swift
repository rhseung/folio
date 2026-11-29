import Foundation

// 노트의 증명 안에 있던 그림의 자리다. 풀이는 LaTeX 본문이라 그림을 담지 못해서, 노트의 증명을 풀이로 읽을 때 그림을
// `\notefigure{<노트에 쓴 경로>}`로 남긴다. 사용자는 풀이를 그림과 함께 읽으므로(2026-11-29 결정) 풀이집은 그 자리에 그림을
// 넣는다. 그림은 풀이마다 하나로 정하지 않고 노트에 있는 만큼, 쓴 자리에 넣는다. 화면과 Claude에게 주는 글에서는 뺀다.
// 화면의 `LaTeXText`도 이 명령을 그리지 않는다.
public enum NoteProofFigure {
    static let command = "\\notefigure"  // strings: data, 풀이의 그림 자리 명령

    // 경로를 명령의 인자로 그대로 둘 수 없으면 자리를 남기지 않는다. 중괄호나 역슬래시가 든 경로는 인자를 깨뜨리고, 주소(`https:`)는
    // 과목 폴더의 파일이 아니다.
    public static func mark(_ path: String) -> String {
        let path = path.trimmingCharacters(in: .whitespaces)
        guard !path.isEmpty, !path.contains(where: { "{}\\\n".contains($0) }), !path.contains("://"), !path.hasPrefix("data:") else {
            return ""
        }
        return "\(command){\(path)}"
    }

    // 저장 프로퍼티로 두면 Regex가 Sendable이 아니라 Swift 6이 받지 않는다.
    static var pattern: Regex<(Substring, Substring)> { /\\notefigure\{([^{}\n]*)\}/ }

    public static func paths(in text: String?) -> [String] {
        (text ?? "").matches(of: pattern).map { String($0.1) }
    }

    // 자리마다 `place`가 준 TeX을 넣고, nil이면 자리를 지운다. 지운 자리가 문단 하나였으면 빈 줄이 겹치지 않게 줄인다.
    public static func placing(in text: String, _ place: (String) -> String?) -> String {
        guard text.contains(command) else { return text }
        let placed = text.replacing(pattern) { place(String($0.1)) ?? "" }
        return placed.replacing(/\n[ \t]*\n(?:[ \t]*\n)+/, with: "\n\n").trimmingCharacters(in: .whitespacesAndNewlines)
    }

    public static func stripped(_ text: String) -> String { placing(in: text) { _ in nil } }
}
