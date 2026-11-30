import Foundation

public struct ChatMessage: Codable, Sendable, Equatable, Identifiable {
    public enum Role: String, Codable, Sendable { case user, assistant }

    public var id: UUID
    public var role: Role
    public var text: String
    public var at: Date
    public var context: [String]
    public var proposals: [ActionProposal]?
    // 답하면서 부른 읽기 도구의 이름이다("note show"). 이 값이 생기기 전의 대화 파일에는 없다.
    public var reads: [String]?

    public init(
        id: UUID = UUID(), role: Role, text: String, at: Date, context: [String] = [], proposals: [ActionProposal]? = nil,
        reads: [String]? = nil
    ) {
        self.id = id
        self.role = role
        self.text = text
        self.at = at
        self.context = context
        self.proposals = proposals
        self.reads = reads
    }
}
