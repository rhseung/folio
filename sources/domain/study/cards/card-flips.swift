import FolioCore
import Foundation

// 카드 한 장의 넘긴 줄에서 무른 줄을 빼고 세는 줄만 남긴다. 카드의 상태, 넘긴 수, 정독의 진행이 모두 이 줄을 센다.
// 무르기는 잘못 누른 답을 그 자리에서 고치는 것이라, 무를 수 있는 것은 가장 최근 줄 하나이고 그 줄을 넘긴 공부일 안에서만 무른다.
// 지난 공부일의 줄을 무르면 그날 한 양과 그 뒤의 오답 판단(`WrongFlow`)이 뒤늦게 바뀐다. 무른 뒤에는 다시 넘길 때까지 무를 줄이 없다.
public struct CardFlips: Sendable, Equatable {
    public struct Flip: Sendable, Equatable {
        // 로그 줄의 ID다. ID 없이 지어낸 줄은 무를 수 없다.
        public var id: UUID?
        public var day: LocalDate
        public var known: Bool
        // 객관식 카드에서 고른 보기다(`CardFlipEvent.pick`).
        public var pick: Int?

        public init(id: UUID? = nil, day: LocalDate, known: Bool, pick: Int? = nil) {
            self.id = id
            self.day = day
            self.known = known
            self.pick = pick
        }
    }

    public struct Undo: Sendable, Equatable {
        public var flipId: UUID
        // 무른 줄을 쓴 공부일이다.
        public var day: LocalDate

        public init(flipId: UUID, day: LocalDate) {
            self.flipId = flipId
            self.day = day
        }
    }

    public private(set) var kept: [Flip]
    // 가장 최근에 넘긴 줄이다. 그 줄을 이미 물렀으면 nil이다.
    public private(set) var last: Flip?

    // `flips`는 시각 순이어야 한다. 가리킨 줄이 없거나 그 줄을 넘긴 공부일이 아닌 날에 쓴 무른 줄은 아무것도 무르지 않는다.
    public init(flips: [Flip], undos: [Undo]) {
        let undone = Set(undos.filter { undo in flips.contains { $0.id == undo.flipId && $0.day == undo.day } }.map(\.flipId))
        func isUndone(_ flip: Flip) -> Bool { flip.id.map(undone.contains) ?? false }
        kept = flips.filter { !isUndone($0) }
        last = flips.last.flatMap { isUndone($0) ? nil : $0 }
    }

    // 지금 무를 수 있는 줄의 ID다.
    public func undoable(on day: LocalDate) -> UUID? { last?.day == day ? last?.id : nil }
}
