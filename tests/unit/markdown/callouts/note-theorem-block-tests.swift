import Foundation
import Testing

@testable import FolioMarkdown

struct NoteTheoremBlockTests {
    static let note = """
        ---
        kind: topic
        ---
        # 안정 매칭

        > [!definition] 막는 쌍
        > 서로를 지금 짝보다 좋아하는 두 사람이다.

        > [!theorem] 4.1 Gale–Shapley
        > 어떤 선호 목록에서도 안정 매칭이 있다.
        > 제안은 많아야 $n^2$ 번이다. ^gs

        > [!proof]
        > 제안하는 쪽이 차례로 제안한다.
        >
        > 거절당한 상대에게는 다시 제안하지 않는다.

        > [!lemma]
        > 거절당한 상대는 어떤 안정 매칭에서도 짝이 아니다.

        본문 한 줄.

        > [!proof]
        > 위 보조정리와 떨어진 증명이다.
        """

    @Test func aTheoremTakesTheProofRightAfterIt() {
        let blocks = NoteTheoremBlock.all(in: Self.note)
        #expect(blocks.map(\.type) == ["theorem", "lemma"])
        // 블록 ID는 본문이 아니다.
        #expect(blocks[0].body == "어떤 선호 목록에서도 안정 매칭이 있다.\n제안은 많아야 $n^2$ 번이다.")
        #expect(blocks[0].proof == "제안하는 쪽이 차례로 제안한다.\n\n거절당한 상대에게는 다시 제안하지 않는다.")
        // 사이에 다른 블록이 끼면 그 증명은 이 정리의 것이 아니다.
        #expect(blocks[1].proof == nil)
    }

    @Test func namesFollowThePreviewsLabelsAndNeverRepeat() {
        // 적은 번호는 그대로 쓰고, 번호가 없는 블록은 종류마다 차례로 센다. 명제는 번호를 세지 않는 종류다.
        let text = """
            > [!theorem] 4.1 Gale–Shapley
            > 본문

            > [!theorem] Hall
            > 본문

            > [!lemma]
            > 본문

            > [!lemma]
            > 본문

            > [!proposition]
            > 본문

            > [!proposition]
            > 본문
            """
        #expect(
            NoteTheoremBlock.all(in: text).map(\.name) == [
                "Theorem 4.1 Gale–Shapley", "Theorem 1 Hall", "Lemma 1", "Lemma 2", "Proposition", "Proposition (2)",
            ])
        #expect(NoteTheoremBlock.all(in: Self.note).map(\.name) == ["Theorem 4.1 Gale–Shapley", "Lemma 1"])
    }

    @Test func definitionsProofsAndEmptyBlocksAreNotProblems() {
        #expect(NoteTheoremBlock.all(in: "> [!definition] 매칭\n> 간선의 집합\n\n> [!proof]\n> 증명만 있다\n").isEmpty)
        #expect(NoteTheoremBlock.all(in: "```markdown\n> [!theorem] 예시\n> 본문\n```\n").isEmpty)
        // 본문이 없는 블록은 문제가 아니지만 미리보기처럼 번호는 쓴다.
        #expect(NoteTheoremBlock.all(in: "> [!theorem] 제목만 있다\n\n> [!theorem]\n> 본문\n").map(\.name) == ["Theorem 2"])
    }

    @Test func calloutsInsideListsCountLikeThePlanCountsThem() {
        let text = "- 항목\n\n  > [!corollary] 따름\n  > 따름정리의 본문\n\n  > [!proof]\n  > 바로 따른다.\n"
        #expect(CalloutScan.hasProvable(text))
        #expect(
            NoteTheoremBlock.all(in: text) == [
                NoteTheoremBlock(type: "corollary", name: "Corollary 1 따름", body: "따름정리의 본문", proof: "바로 따른다.")
            ])
    }

    @Test func kindsAddedInSettingsFollowTheirProvableFlag() {
        let table = CalloutTable(adding: [CalloutKind("claim", .theorem, provable: true), CalloutKind("theorem", .theorem)])
        let blocks = NoteTheoremBlock.all(in: "> [!claim]\n> 주장\n\n> [!theorem]\n> 정리\n", callouts: table)
        #expect(blocks.map(\.name) == ["Claim"])
    }
}
