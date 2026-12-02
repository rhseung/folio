import FolioDomain
import Foundation
import PropertyBased
import Testing

struct JobStageTests {
    let delay = 0.3
    let stop = Double(SettingItem.stopAfterSeconds.int)

    func stage(_ elapsed: TimeInterval) -> JobStage { JobStage(elapsed: elapsed, spinnerDelay: delay, stopAfter: stop) }

    @Test func theSpinnerWaitsForTheDelay() {
        #expect(stage(0) == .pressed)
        #expect(stage(0.299) == .pressed)
        #expect(stage(0.3) == .spinning)
        #expect(stage(0.301) == .spinning)
    }

    @Test func theStopButtonComesAtTheSetting() {
        #expect(stop == 10)
        #expect(stage(9.999) == .spinning)
        #expect(stage(10) == .stoppable)
        #expect(stage(60) == .stoppable)
    }

    // 설정이 스피너보다 이르면 스피너와 멈추기 단추가 함께 뜬다. 멈추기 단추만 있는 단계는 없다.
    @Test func aStopEarlierThanTheSpinnerWaitsForIt() {
        #expect(JobStage(elapsed: 0.2, spinnerDelay: delay, stopAfter: 0.1) == .pressed)
        #expect(JobStage(elapsed: 0.3, spinnerDelay: delay, stopAfter: 0.1) == .stoppable)
    }

    @Test func untilNextReachesTheNextStage() {
        #expect(JobStage.untilNext(elapsed: 0.1, spinnerDelay: delay, stopAfter: stop) == 0.3 - 0.1)
        #expect(JobStage.untilNext(elapsed: 4, spinnerDelay: delay, stopAfter: stop) == 6)
        #expect(JobStage.untilNext(elapsed: 10, spinnerDelay: delay, stopAfter: stop) == nil)
    }

    // 기다린 뒤에 다시 읽으면 언제나 다음 단계이고, 단계는 거꾸로 가지 않는다. 뺄셈의 반올림 오차만큼 더 기다린다.
    @Test func waitingUntilNextAlwaysMovesOn() async {
        await propertyCheck(input: Gen.int(in: 0...30_000), Gen.int(in: 1...2_000), Gen.int(in: 0...120_000)) { ms, delayMs, stopMs in
            let (elapsed, delay, stop) = (Double(ms) / 1000, Double(delayMs) / 1000, Double(stopMs) / 1000)
            let now = JobStage(elapsed: elapsed, spinnerDelay: delay, stopAfter: stop)
            guard let wait = JobStage.untilNext(elapsed: elapsed, spinnerDelay: delay, stopAfter: stop) else {
                #expect(now == .stoppable)
                return
            }
            #expect(wait > 0)
            let next = JobStage(elapsed: elapsed + wait + 1e-9, spinnerDelay: delay, stopAfter: stop)
            #expect(next != now && next != .pressed)
        }
    }
}
