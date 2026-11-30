import Foundation

// 문제집과 풀이집 PDF를 만들어 Study에 두는 액션이다(`booklet make`, `problem collect`). 앱은 이런 액션을 그대로 돌리지 않는다.
// 그림은 WebKit이 비동기로 그리고 Tectonic 컴파일은 몇 초가 걸려서, 실행하기 전에 화면 밖에서 그리고 빌드한 PDF를 넘긴다
// (`Workspace.prebuilt`). 액션의 필드는 이 모듈 안에서만 보이므로, 그 일에 필요한 것을 액션이 내놓는다.
public protocol CollectionMaking: Action {
    // 빌드해 둔 PDF를 받았다. 받지 않은 액션은 실행할 때 직접 그리고 빌드한다.
    var isBuilt: Bool { get }
    func sketches(_ ctx: ActionContext) throws -> [ProblemCollectionFiles.Sketch]
    func files(_ ctx: ActionContext, art: [UUID: ProblemCollectionFiles.Art]) throws -> ProblemCollectionFiles
    func built(pdf: String, solutionsPDF: String) -> Self
    // 같은 이름의 PDF가 Folio가 만든 것이 아니어도 바꾼다. 화면이 사용자에게 물은 뒤에 쓴다.
    func overwriting() -> Self
}
