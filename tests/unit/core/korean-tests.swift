import FolioCore
import Testing

struct KoreanTests {
    @Test func particlesFollowTheLastSyllable() {
        #expect(Korean.subject("시험") == "시험이")
        #expect(Korean.subject("과제") == "과제가")
        #expect(Korean.object("항목") == "항목을")
        #expect(Korean.object("ABC") == "ABC를")
    }

    @Test func doubledParticlesTakeTheOneThatFits() {
        #expect(Korean.withParticles("점수 '중간고사'을(를) 추가했습니다") == "점수 '중간고사'를 추가했습니다")
        #expect(Korean.withParticles("단원 '정합'이(가) 없고 회차과(와) 시험은(는)") == "단원 '정합'이 없고 회차와 시험은")
        #expect(Korean.withParticles("과제 'HW3'을(를) 고쳤습니다") == "과제 'HW3'을(를) 고쳤습니다")
    }
}
