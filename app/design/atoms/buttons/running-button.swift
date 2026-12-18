import FolioDomain
import SwiftUI

// 오래 걸리는 일을 시작하는 단추다. 일이 도는 동안(`run`) 다시 눌리지 않고, `Theme.Motion.spinnerDelay`가 지나면 글자 자리에
// 스피너를 보인다. 글자는 지우지 않고 투명하게 두어 단추 폭이 바뀌지 않는다. 설정한 시간(`stopAfterSeconds`)이 지나면 옆에 멈추기
// 단추가 선다. 마우스 올림 없이 누르기만으로 멈추므로 터치에서도 같다. 모양은 둘러싼 `buttonStyle`을 따르고, 멈추기 단추만
// `secondary`다.
struct RunningButton<Content: View>: View {
    let run: JobRun?
    // 일과 상관없이 단추를 끄는 조건이다. 단추 밖에 `.disabled`를 걸면 멈추기 단추까지 꺼지므로 여기로 받는다.
    var disabled = false
    let action: () -> Void
    @ViewBuilder let label: () -> Content
    @State private var stage = JobStage.pressed

    init(run: JobRun?, disabled: Bool = false, action: @escaping () -> Void, @ViewBuilder label: @escaping () -> Content) {
        self.run = run
        self.disabled = disabled
        self.action = action
        self.label = label
    }

    private var spins: Bool { run != nil && stage != .pressed }

    var body: some View {
        HStack(spacing: Theme.Space.s) {
            if let run, stage == .stoppable, !run.stopping {
                // 둘러싼 단추의 키(⌘B 빌드)가 멈추기 단추에 붙지 않게 지운다.
                Button(.commonStop) { run.stop() }.buttonStyle(.secondary).keyboardShortcut(nil)
            }
            Button(action: action) {
                label()
                    .opacity(spins ? 0 : 1)
                    .overlay {
                        if spins { ProgressView().controlSize(.small) }
                    }
            }
            .disabled(disabled || run != nil)
            .accessibilityValue(run == nil ? Text(verbatim: "") : Text(.commonWorking))
        }
        .task(id: run?.started) { await follow() }
    }

    // 다음 단계가 올 때까지 잠들었다가 단계를 다시 읽는다. 일이 끝나 `run`이 바뀌면 SwiftUI가 이 Task를 취소한다.
    private func follow() async {
        guard let run else {
            stage = .pressed
            return
        }
        while !Task.isCancelled {
            let elapsed = Date.now.timeIntervalSince(run.started)
            stage = JobStage(elapsed: elapsed, spinnerDelay: Theme.Motion.spinnerDelay, stopAfter: run.stopAfter)
            guard let wait = JobStage.untilNext(elapsed: elapsed, spinnerDelay: Theme.Motion.spinnerDelay, stopAfter: run.stopAfter)
            else { return }
            try? await Task.sleep(for: .seconds(wait))
        }
    }
}

extension RunningButton where Content == Text {
    init(_ title: String, run: JobRun?, disabled: Bool = false, action: @escaping () -> Void) {
        self.init(run: run, disabled: disabled, action: action) { Text(title) }
    }
}

extension RunningButton where Content == Label<Text, Image> {
    init(_ title: LocalizedStringResource, systemImage: String, run: JobRun?, disabled: Bool = false, action: @escaping () -> Void) {
        self.init(run: run, disabled: disabled, action: action) { Label(title, systemImage: systemImage) }
    }
}
