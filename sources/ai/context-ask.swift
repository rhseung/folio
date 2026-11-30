import Foundation

// 화면이 Claude 패널에 넘기는 요청이다. 맥락에 실을 항목들과, 있으면 패널이 열리면서 바로 보낼 글이다. 글이 없으면 맥락만 싣고
// 질문은 사용자가 쓴다.
public struct ContextAsk: Sendable, Equatable {
    public var items: [ContextItem]
    public var question: String?

    public init(items: [ContextItem], question: String? = nil) {
        self.items = items
        self.question = question
    }
}
