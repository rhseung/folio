import Foundation

// 탭 하나가 과목마다 패널 모델 하나를 든다. 패널을 닫거나 다른 과목의 칸으로 초점을 옮겼다 돌아와도 같은 모델을 받는다.
// 과목 밖 대화의 모델은 `nil` 아래에 있다.
@MainActor
final class ClaudeModels {
    private var models: [UUID?: ClaudeModel] = [:]

    func model(for course: UUID?, workspace: Workspace) -> ClaudeModel {
        if let model = models[course] { return model }
        let model = ClaudeModel(workspace: workspace)
        models[course] = model
        return model
    }

    func load(_ course: UUID?, workspace: Workspace) async {
        await model(for: course, workspace: workspace).load(course.flatMap { workspace.course($0) })
    }
}
