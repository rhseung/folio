import FolioCore
import FolioDomain
import Foundation

// 도구를 정의하고 실행하는 쪽은 FolioActions다. FolioAI는 FolioActions를 모르므로 이 경계 너머로 이름과 입력만 넘긴다.
// 쓰기 도구는 폴더를 바꾸지 않고 제안을 쌓으며, 답이 끝나면 쌓인 제안을 답에 붙인다.
public protocol ToolBox: Sendable {
    var tools: [ToolDefinition] { get }
    func call(_ name: String, input: JSONValue) async -> ToolOutput
    func proposals() async -> [ActionProposal]
}
