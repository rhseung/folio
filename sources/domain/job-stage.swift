import Foundation

// 오래 걸리는 일을 시작한 단추가 지금 무엇을 보이는지다. 누른 직후에는 글자를 그대로 두고 단추만 끈다. 바로 끝나는 일에서 스피너가
// 깜빡이지 않게 하기 위해서다. `spinnerDelay`가 지나면 글자 자리에 스피너를, `stopAfter`가 지나면 멈추기 단추를 더 보인다.
public enum JobStage: Sendable, Equatable {
    case pressed
    case spinning
    case stoppable

    public init(elapsed: TimeInterval, spinnerDelay: TimeInterval, stopAfter: TimeInterval) {
        // 멈추기 단추는 스피너와 함께 보인다. 설정이 스피너보다 이른 시각을 정해도 스피너가 먼저 뜨지 않는 단계는 없다.
        if elapsed >= Swift.max(stopAfter, spinnerDelay) {
            self = .stoppable
        } else if elapsed >= spinnerDelay {
            self = .spinning
        } else {
            self = .pressed
        }
    }

    // 다음 단계로 바뀌기까지 남은 시간이다. 마지막 단계면 nil이다. 화면은 이만큼 기다렸다가 단계를 다시 읽는다.
    public static func untilNext(elapsed: TimeInterval, spinnerDelay: TimeInterval, stopAfter: TimeInterval) -> TimeInterval? {
        switch JobStage(elapsed: elapsed, spinnerDelay: spinnerDelay, stopAfter: stopAfter) {
        case .pressed: spinnerDelay - elapsed
        case .spinning: Swift.max(stopAfter, spinnerDelay) - elapsed
        case .stoppable: nil
        }
    }
}
