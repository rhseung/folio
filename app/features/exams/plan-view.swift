import FolioDomain
import SwiftUI

// 계획 화면이다. 이번 학기 모든 과목의 공부 기간, 오늘의 줄, 다음 날들을 한 판으로 보인다. 블록은 과목의 공부 탭과 같은 `PlanBlock`이다.
struct PlanView: View {
    @State private var model: PlanModel

    init(workspace: Workspace) { _model = State(initialValue: PlanModel(workspace: workspace, scope: .term)) }

    var body: some View {
        // 밤새 열어 둔 페이지가 새 공부일로 넘어가도록 라이브 시계를 따라 다시 그린다.
        LiveTime(model.workspace) { _ in page }
            .navigationTitle(.planTitle)
    }

    var page: some View {
        let board = model.board
        return Page {
            PageHeader(title: String(localized: .planTitle), subtitle: model.summary(board, model.timeline))
            if model.shows(board, model.periods) {
                PlanBlock(model: model)
            } else {
                EmptyCard(systemImage: "checklist", title: String(localized: .planEmpty), detail: String(localized: .planEmptyDetail))
            }
        }
    }
}
