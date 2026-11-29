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

        ![거절당한 상대](assets/rejected.svg)

        1. 그림의 빨간 간선이 거절이다.

        > [!proof]
        > 그림과 설명 뒤에 둔 증명이다.
        """

    @Test func aTheoremTakesTheProofThatFollowsIt() {
        let blocks = NoteTheoremBlock.all(in: Self.note)
        #expect(blocks.map(\.type) == ["theorem", "lemma"])
        // 블록 ID는 본문이 아니다.
        #expect(blocks[0].body == "어떤 선호 목록에서도 안정 매칭이 있다.\n제안은 많아야 $n^2$ 번이다.")
        #expect(blocks[0].proof == "제안하는 쪽이 차례로 제안한다.\n\n거절당한 상대에게는 다시 제안하지 않는다.")
        // 정리 노트는 정리와 증명 사이에 그림과 그 설명을 둔다. 그 증명도 이 정리의 것이다.
        #expect(blocks[1].proof == "그림과 설명 뒤에 둔 증명이다.")
    }

    @Test func aProofBehindAnotherCalloutOrAHeadingIsNotTheTheorems() {
        // 다른 콜아웃이 먼저 나오면 그 뒤의 증명은 앞 정리의 것이 아니다. 증명 하나가 두 정리에 붙지 않는다.
        let two = "> [!theorem] 가\n> 본문\n\n문단\n\n> [!lemma] 나\n> 본문\n\n- 설명\n\n> [!proof]\n> 나의 증명\n"
        #expect(NoteTheoremBlock.all(in: two).map(\.proof) == [nil, "나의 증명"])
        let example = "> [!theorem] 가\n> 본문\n\n> [!example] 예\n> 예의 본문\n\n> [!proof]\n> 예 뒤의 증명\n"
        #expect(NoteTheoremBlock.all(in: example).map(\.proof) == [nil])
        let heading = "> [!theorem] 가\n> 본문\n\n## 다음 절\n\n> [!proof]\n> 다른 절의 증명\n"
        #expect(NoteTheoremBlock.all(in: heading).map(\.proof) == [nil])
        let rule = "> [!theorem] 가\n> 본문\n\n---\n\n> [!proof]\n> 가로줄 뒤의 증명\n"
        #expect(NoteTheoremBlock.all(in: rule).map(\.proof) == [nil])
        // 목록 안에 든 콜아웃도 사이에 낀 콜아웃이다. 목록 뒤의 증명은 앞 정리의 것도, 목록 안 정리의 것도 아니다.
        let nested = "> [!theorem] 가\n> 본문\n\n- 설명\n\n  > [!lemma] 나\n  > 본문\n\n> [!proof]\n> 목록 뒤의 증명\n"
        #expect(NoteTheoremBlock.all(in: nested).map(\.name) == ["Theorem 1 가", "Lemma 1 나"])
        #expect(NoteTheoremBlock.all(in: nested).map(\.proof) == [nil, nil])
        let listed = "> [!theorem] 가\n> 본문\n\n1. 설명\n\n   > [!example] 예\n   > 예의 본문\n\n> [!proof]\n> 예 뒤의 증명\n"
        #expect(NoteTheoremBlock.all(in: listed).map(\.proof) == [nil])
        // 콜아웃이 없는 목록은 건너뛴다.
        let plain = "> [!theorem] 가\n> 본문\n\n- 설명\n  - 더 자세한 설명\n\n> [!proof]\n> 목록 뒤의 증명\n"
        #expect(NoteTheoremBlock.all(in: plain).map(\.proof) == ["목록 뒤의 증명"])
        // 콜아웃이 아닌 인용문은 본문이라 건너뛴다.
        let quote = "> [!theorem] 가\n> 본문\n\n> 그냥 인용문\n\n> [!proof]\n> 인용문 뒤의 증명\n"
        #expect(NoteTheoremBlock.all(in: quote).map(\.proof) == ["인용문 뒤의 증명"])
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
