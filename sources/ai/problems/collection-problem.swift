import FolioCore
import FolioDomain
import Foundation

// 문제집에 넣은 문제 하나다. `set`은 문제집에 찍힌 묶음 이름이고, Claude는 칸 머리의 이름표(`label`)로 낸 PDF에서 풀이를 찾는다.
public struct CollectionProblem: Sendable, Equatable {
    public var set: String
    public var problem: Problem
    public var stems: [ProblemGroup]
    // 노트의 정리다. 칸 머리에 묶음 이름 없이 정리의 이름만 찍힌다(`ProblemCollection.Section.named`).
    public var named: Bool

    public init(set: String, problem: Problem, stems: [ProblemGroup] = [], named: Bool = false) {
        self.set = set
        self.problem = problem
        self.stems = stems
        self.named = named
    }

    public var label: String { ProblemCollection.problemLabel(set: set, number: problem.number, named: named) }
}
