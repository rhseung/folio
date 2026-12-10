import SwiftUI

// 과목의 성적을 고르는 칸이다. 평점이 있는 평어는 단계 슬라이더로, S/U처럼 평점이 없는 평어뿐이면 누를 때마다 바뀌는 토글로
// 고른다. 평어가 한둘인 S/U를 슬라이더로 그리면 멈출 자리가 하나뿐인 줄이 된다.
struct GradePicker: View {
    struct Grade: Identifiable {
        let id: UUID
        let symbol: String
        // 평점이 있는 평어다.
        let scored: Bool
        // 학점을 받는 평어다.
        let earns: Bool
    }

    @Binding var selection: UUID?
    let grades: [Grade]

    var body: some View {
        if grades.contains(where: \.scored) {
            GradeSteps(selection: $selection, grades: grades.map { ($0.id, $0.symbol, $0.scored) })
        } else {
            StepToggle(
                selection: $selection,
                options: [.init(value: nil, label: String(localized: .designUndecided), tint: Theme.Palette.textTertiary)]
                    + grades.map {
                        .init(value: $0.id, label: $0.symbol, tint: $0.earns ? Theme.Palette.success : Theme.Palette.textSecondary)
                    },
                ordered: false)
        }
    }
}
