import Foundation

// 문제집은 증명과 문제풀이 둘이고(#577), 문제는 그 가운데 하나에 들어간다. 정리를 외우고 이해해야 문제에 쓸 수 있어서 증명
// 문제집을 먼저 푼다.
public enum ProblemKind: String, Codable, Sendable, CaseIterable {
    case proof, solve

    // 계획의 단계 가운데 문제집으로 하는 단계다. 정독은 카드로 한다.
    public var stage: PlanStage {
        switch self {
        case .proof: .proof
        case .solve: .solve
        }
    }

    public init?(stage: PlanStage) {
        switch stage {
        case .read: return nil
        case .proof: self = .proof
        case .solve: self = .solve
        }
    }

    // 종류를 적지 않은 문제(종류가 생기기 전에 뽑은 문제, 번호만 넣은 문제)를 가르는 어림이다. 증명하라는 말이 있는 서술형만
    // 증명으로 보고 나머지는 문제풀이로 본다. 답이 정해진 형식(참·거짓, 객관식, 단답)은 증명이 아니다. 어림이 틀리면 사용자가
    // 문제집 만들기의 목록에서 옮기고, 옮긴 값은 문제에 적혀 어림보다 앞선다.
    public static func guess(text: String, format: ProblemFormat) -> ProblemKind {
        guard format == .written else { return .solve }
        let lowered = text.lowercased()
        return proofWords.contains { lowered.contains($0) } ? .proof : .solve
    }

    static let proofWords = ["prove", "proof", "show that", "증명", "보이시오", "보이라", "보여라", "보이기"]  // strings: data, 문제 글에서 찾는 낱말
}
