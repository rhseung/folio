import Foundation

// 문제집 PDF에서 문제 칸 하나가 차지할 자리다. 사용자나 Claude가 정한 크기이거나, 정하지 않은 문제에 풀이 분량으로 어림한
// 높이다. 한 쪽의 칸을 같은 크기로 맞추지 않는다. 틀이 칸의 높이를 차례로 더하다가 쪽을 넘으면 다음 쪽으로 넘긴다.
public enum ProblemBox: Equatable, Sendable {
    case sized(ProblemSize)
    // 칸의 높이다. 쪽 높이에 대한 비율이고 문제 글을 포함한다. 글이 이보다 길면 틀이 글 아래에 두세 줄 자리를 더 준다.
    case share(Double)

    // `\prob`의 크기 인자다. 틀은 크기의 이름이 아닌 값을 칸의 비율로 읽는다.
    var argument: String {
        switch self {
        case .sized(let size): size.rawValue
        case .share(let fraction): String(format: "%.3f", fraction)  // strings: data, TeX 숫자
        }
    }
}
