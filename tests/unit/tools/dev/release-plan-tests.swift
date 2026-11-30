import FolioDomain
import Testing

@testable import FolioDev

struct ReleasePlanTests {
    typealias V = PatchNotes.Version
    typealias Step = ReleasePlan.Step
    typealias Plan = ReleasePlan.Plan

    static let minor = ReleasePlan.minorLabel
    static let patch = ReleasePlan.patchLabel

    static func pr(_ number: Int, notes: Bool, labels: [String] = []) -> ReleasePlan.PR {
        ReleasePlan.PR(
            merged: PatchNotes.Merged(number: number, title: "pr", body: notes ? "## 패치 노트\n- fix: 칸 닫기" : "## 확인\n- 테스트"),
            labels: labels, commit: "c\(number)")
    }

    static func feature(_ number: Int, labels: [String] = []) -> ReleasePlan.PR {
        ReleasePlan.PR(
            merged: PatchNotes.Merged(number: number, title: "pr", body: "## 패치 노트\n- fix: 칸 닫기\n- feat: 회차 표"),
            labels: labels, commit: "c\(number)")
    }

    @Test func everyMergeWithPatchNotesIsItsOwnVersionAtItsCommit() {
        let prs = [Self.pr(3, notes: true), Self.pr(1, notes: false), Self.pr(2, notes: true)]
        #expect(
            ReleasePlan.plan(after: V(0, 5, 0), prs: prs)
                == Plan(steps: [
                    Step(version: V(0, 5, 1), commit: "c3", prs: [3]),
                    Step(version: V(0, 5, 2), commit: "c2", prs: [1, 2]),
                ]))
    }

    @Test func mergesWithoutPatchNotesWaitForTheNextOne() {
        #expect(ReleasePlan.plan(after: V(0, 5, 0), prs: [Self.pr(1, notes: false)]) == Plan())
        #expect(ReleasePlan.plan(after: V(0, 5, 0), prs: []) == Plan())
        #expect(ReleasePlan.plan(after: V(0, 5, 0), prs: [Self.pr(1, notes: false, labels: [Self.minor])]) == Plan())
        #expect(ReleasePlan.plan(after: nil, prs: [Self.pr(1, notes: true)]).steps == [Step(version: V(0, 1, 0), commit: "c1", prs: [1])])
    }

    @Test func theMinorLabelRaisesItsOwnOrTheNextRelease() {
        let labelled = [Self.pr(1, notes: true), Self.pr(2, notes: true, labels: ["area/ops", Self.minor]), Self.pr(3, notes: true)]
        #expect(ReleasePlan.plan(after: V(0, 5, 7), prs: labelled).steps.map(\.version) == [V(0, 5, 8), V(0, 6, 0), V(0, 6, 1)])
        let carried = [Self.pr(1, notes: false, labels: [Self.minor]), Self.pr(2, notes: true)]
        #expect(ReleasePlan.plan(after: V(0, 4, 0), prs: carried).steps.map(\.version) == [V(0, 5, 0)])
    }

    @Test func aFeatureIsMinorOrPatchByItsLabel() {
        let prs = [Self.feature(1, labels: [Self.minor]), Self.feature(2, labels: [Self.patch]), Self.pr(3, notes: true)]
        #expect(
            ReleasePlan.plan(after: V(1, 2, 3), prs: prs)
                == Plan(steps: [
                    Step(version: V(1, 3, 0), commit: "c1", prs: [1]),
                    Step(version: V(1, 3, 1), commit: "c2", prs: [2]),
                    Step(version: V(1, 3, 2), commit: "c3", prs: [3]),
                ]))
    }

    @Test func aFeatureWithoutALabelHoldsThePlanFromThere() {
        let prs = [Self.pr(1, notes: true), Self.pr(2, notes: false), Self.feature(3), Self.pr(4, notes: true), Self.feature(5)]
        #expect(
            ReleasePlan.plan(after: V(1, 0, 0), prs: prs)
                == Plan(steps: [Step(version: V(1, 0, 1), commit: "c1", prs: [1])], undecided: [3, 5]))
        #expect(ReleasePlan.plan(after: V(1, 0, 0), prs: [Self.feature(1)]) == Plan(undecided: [1]))
    }

    @Test func bothLabelsDecideNothing() {
        #expect(ReleasePlan.level(feature: true, labels: [Self.minor, Self.patch]) == nil)
        #expect(ReleasePlan.level(feature: false, labels: [Self.minor, Self.patch]) == nil)
        let both = Self.pr(1, notes: true, labels: [Self.patch, Self.minor])
        #expect(ReleasePlan.plan(after: V(1, 0, 0), prs: [both]) == Plan(undecided: [1]))
    }

    @Test func onlyAFeatureNeedsALabel() {
        #expect(ReleasePlan.level(feature: false, labels: []) == .patch)
        #expect(ReleasePlan.level(feature: false, labels: ["area/ops"]) == .patch)
        #expect(ReleasePlan.level(feature: false, labels: [Self.minor]) == .minor)
        #expect(ReleasePlan.level(feature: true, labels: []) == nil)
        #expect(ReleasePlan.level(feature: true, labels: ["release/minor-later"]) == nil)
        #expect(ReleasePlan.level(feature: true, labels: [Self.patch]) == .patch)
        #expect(ReleasePlan.level(feature: true, labels: [Self.minor]) == .minor)
    }

    @Test func theHoldNamesEachUndecidedPR() {
        let hold = ReleasePlan.hold([612, 627])
        #expect(hold.contains("- #612\n- #627\n"))
        #expect(hold.contains(Self.minor) && hold.contains(Self.patch))
        #expect(ReleasePlan.hold([]).isEmpty)
    }

    @Test func unpublishedTagsComeFirstInOrder() {
        let tags = [V(0, 6, 0), V(0, 5, 0), V(0, 5, 1)]
        #expect(ReleasePlan.pending(tags: tags, published: [V(0, 5, 0)]) == [V(0, 5, 1), V(0, 6, 0)])
        #expect(ReleasePlan.pending(tags: tags, published: Set(tags)).isEmpty)
    }

    @Test func thePreviousTagIsByVersionSoTwoTagsOnACommitWork() {
        let tags = [V(0, 1, 0), V(0, 5, 4), V(0, 6, 0), V(0, 2, 0)]
        #expect(ReleasePlan.previous(before: V(0, 6, 0), among: tags) == V(0, 5, 4))
        #expect(ReleasePlan.previous(before: V(0, 3, 0), among: tags) == V(0, 2, 0))
        #expect(ReleasePlan.previous(before: V(0, 1, 0), among: tags) == nil)
    }

    @Test func aDropRangeCanReachTheEndOfAMinor() throws {
        let tags = [V(0, 1, 0), V(0, 1, 1), V(0, 1, 8), V(0, 1, 9), V(0, 1, 10), V(0, 2, 0)]
        #expect(try ReleaseCommand.Renumber.range("0.1.1-0.1.x", among: tags) == [V(0, 1, 1), V(0, 1, 8), V(0, 1, 9), V(0, 1, 10)])
        #expect(try ReleaseCommand.Renumber.range("0.1.1-0.1.8", among: tags) == [V(0, 1, 1), V(0, 1, 8)])
        #expect(try ReleaseCommand.Renumber.range("0.1.9", among: tags) == [V(0, 1, 9)])
        #expect(throws: DevError.self) { try ReleaseCommand.Renumber.range("0.1.x", among: tags) }
    }

    @Test func theTableShowsEachVersionsPRApartFromTheQuietOnes() {
        let steps = [
            Step(version: V(0, 5, 1), commit: "c1", prs: [544]),
            Step(version: V(0, 6, 0), commit: "c3", prs: [550, 552, 554]),
        ]
        let table = ReleaseCommand.table(pending: [V(0, 5, 0)], steps: steps)
        #expect(table.contains("| 0.5.0 | 게시되지 않은 태그 | |"))
        #expect(table.contains("| 0.5.1 | #544 |  |"))
        #expect(table.contains("| 0.6.0 | #554 | #550 #552 |"))
    }
}
