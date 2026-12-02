import Foundation

// 단추가 시작한 일이 도는 중이라는 값이다. 단추는 이 값으로 스피너와 멈추기 단추를 보일 때를 정한다(`JobStage`).
struct JobRun {
    var started: Date
    var stopAfter: TimeInterval
    // 멈추기를 누른 뒤 일이 돌아오기를 기다리는 중이다. 이때는 멈추기 단추를 다시 보이지 않는다.
    var stopping = false
    var stop: @MainActor () -> Void
}
