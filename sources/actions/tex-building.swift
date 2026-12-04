import Foundation

// LaTeX 자료나 노트를 PDF로 만드는 액션이다(`material build`, `note build`). Tectonic 컴파일은 몇 초가 걸리므로, 앱은 이런
// 액션을 그대로 돌리지 않고 컴파일을 main actor 밖에서 먼저 한 뒤 그 PDF를 넘긴다. 그대로 돌리면 Claude 패널이 제안을
// 적용하는 동안 앱이 컴파일 시간만큼 멈춘다. 액션의 필드는 이 모듈 안에서만 보이므로, 그 일에 필요한 것을 액션이 내놓는다.
public protocol TexBuilding: Action {
    var isBuilt: Bool { get }
    func source(_ ctx: ActionContext) throws -> URL
    func built(pdf: String) -> Self
}

extension TexBuilding {
    public static func compile(_ source: URL, at now: Date, calendar: Calendar) throws -> URL {
        try MaterialBuild.compile(source, now, calendar)
    }
}
