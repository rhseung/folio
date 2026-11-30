import FolioActions
import FolioDomain
import Testing

struct ProposalPhraseTests {
    @Test func aPendingProposalReadsAsSomethingToDo() {
        #expect(ProposalPhrase.pending("노트 'Hall'을(를) 고쳤습니다") == "노트 'Hall'을(를) 고치기")
        #expect(ProposalPhrase.pending("시험 'Quiz 3'을(를) 추가했습니다") == "시험 'Quiz 3'을(를) 추가하기")
        #expect(ProposalPhrase.pending("끝말이 표에 없는 글") == "끝말이 표에 없는 글")
    }

    // 새 액션의 완료 문구가 표에 없는 끝말로 끝나면, 패널이 그 제안을 이미 한 일처럼 보인다.
    @Test func everyActionsDonePhraseHasAToDoForm() {
        let known = Set(ProposalPhrase.endings.keys)
        // 과거형으로 끝나지 않는 완료 문구다. 그대로 보여도 한 일로 읽히지 않는다.
        let plain: Set<String> = ["노트", "이었습니다"]
        for type in Actions.all {
            guard let last = type.spec.done.split(separator: " ").last.map(String.init) else { continue }
            #expect(known.contains(last) || plain.contains(last), "\(type.command): \(last)")
        }
    }
}
