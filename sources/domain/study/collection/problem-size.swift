import Foundation

// 문제집 PDF에서 문제 칸에 정해 두는 크기다. 답을 쓰는 데 필요한 만큼만 자리를 준다. 쪽 수가 늘어서 좋을 것이 없기 때문이다.
// fit은 문제 글의 높이만 쓰고(쓸 자리가 없다), quarter, third, half는 한 쪽의 그만큼을 쓰며, full은 쪽의 남은 자리를 다 쓴다.
// 문제 뽑기에서 Claude가 답을 쓰는 분량을 보고 정한다.
public enum ProblemSize: String, Codable, Sendable, CaseIterable {
    case fit, quarter, third, half, full

    // 크기를 정하지 않은 문제(노트의 정리, 크기가 생기기 전에 뽑은 문제, Claude가 쓴 문제)의 칸이다. 참·거짓과 객관식은 네모를
    // 칠하거나 보기에 표시하면 되어서 쓸 자리를 두지 않고, 단답은 한두 줄 자리가 남는 칸을 준다. 서술은 풀이 줄 수에 비례하는
    // 칸을 준다. `halfLines`줄이 반 쪽 칸이다. 풀이가 없으면 분량을 모르므로 쪽을 다 준다. 좁은 칸에 둔 풀이가 칸을 넘는 것보다
    // 쪽이 남는 편이 낫기 때문이다. 한 쪽에 가까운 칸은 쪽을 다 준다.
    public static func fallback(for format: ProblemFormat, solution: String? = nil, halfLines: Int = SettingItem.studyHalfPageLines.int)
        -> ProblemBox
    {
        switch format {
        case .trueFalse, .choice: return .sized(.fit)
        case .short: return .share(smallShare)
        case .written:
            let lines = solutionLines(solution ?? "")
            guard lines > 0 else { return .sized(.full) }
            let share = Double(lines) / Double(max(halfLines, 1)) * halfShare
            return share > 2 * halfShare ? .sized(.full) : .share(max(share, smallShare))
        }
    }

    // 칸의 높이는 쪽 높이에 대한 비율이다. `halfShare`는 틀의 반 쪽 칸(half)과 같은 값이라, 풀이가 `halfLines`줄인 문제 둘이 한
    // 쪽에 든다. `smallShare`는 한두 줄짜리 문제 글 아래에 값 하나와 두세 줄을 손으로 쓸 자리가 남는 높이다.
    static let halfShare = 0.465
    static let smallShare = 0.15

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
