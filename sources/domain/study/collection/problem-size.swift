import Foundation

// 문제집 PDF에서 문제 칸의 크기다. half 두 개가 한 쪽에 들어가고 full은 한 쪽을 다 쓴다. 문제 뽑기에서 Claude가 풀이 분량을 보고
// 정한다. 문제 형식으로 정하지 않는 것은 짧은 증명도 반 쪽에 들어가기 때문이다.
public enum ProblemSize: String, Codable, Sendable, CaseIterable {
    case half, full

    // Claude가 크기를 정하지 않은 문제(노트의 정리, 크기가 생기기 전에 뽑은 문제, Claude가 쓴 문제)의 크기다. 답이 짧은 형식은 반
    // 쪽을 준다. 서술은 풀이가 `halfLines`줄 안에 들면 반 쪽을 주고, 풀이가 없으면 분량을 모르므로 쪽을 다 준다. 반 쪽에 둔 풀이가
    // 칸을 넘는 것보다 쪽이 남는 편이 낫기 때문이다.
    public static func fallback(for format: ProblemFormat, solution: String? = nil, halfLines: Int = SettingItem.studyHalfPageLines.int)
        -> ProblemSize
    {
        guard format == .written else { return .half }
        let lines = solutionLines(solution ?? "")
        return lines > 0 && lines <= halfLines ? .half : .full
    }

    // 풀이집 한 줄에 들어가는 글자 수다. 풀이집의 본문 폭(A4에서 좌우 18mm를 뺀 174mm)에 11pt 영문이 이만큼 들어가고, 한글은
    // 영문 두 글자 폭이다.
    static let lineUnits = 90

    // 풀이가 풀이집에서 차지할 줄 수의 어림이다. 원문의 줄(빈 줄, `\\`, 목록의 항목)마다 글자 폭을 세어 줄로 나눈다. LaTeX 명령은
    // 기호 하나로, 환경의 `\begin`과 `\end`는 없는 것으로 센다. 증명 안의 그림 자리는 손으로 쓰는 분량이 아니라서 뺀다.
    public static func solutionLines(_ solution: String) -> Int {
        let rows = NoteProofFigure.stripped(solution).replacing("\\\\", with: "\n").split(separator: "\n")
        return rows.reduce(0) { lines, row in
            let plain = String(row).replacing(/\\(?:begin|end)\{[^{}]*\}/, with: "").replacing(/\\[A-Za-z]+\*?/, with: "x")
                .filter { !"{}$&_^\\[]".contains($0) }.trimmingCharacters(in: .whitespaces)
            guard !plain.isEmpty else { return lines }
            let units = plain.unicodeScalars.reduce(0) { $0 + (isWide($1) ? 2 : 1) }
            return lines + (units + lineUnits - 1) / lineUnits
        }
    }

    // 한글, 한자, 가나다. 본문 글꼴에서 영문 두 글자 폭을 차지한다.
    private static func isWide(_ scalar: Unicode.Scalar) -> Bool {
        switch scalar.value {
        case 0x1100...0x11FF, 0x3040...0x30FF, 0x3130...0x318F, 0x4E00...0x9FFF, 0xAC00...0xD7A3: true
        default: false
        }
    }
}
