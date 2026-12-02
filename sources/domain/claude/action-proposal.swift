import FolioCore
import Foundation

// 승인하면 `command`의 액션을 `input`으로 실행하는 제안 하나다.
public struct ActionProposal: Codable, Hashable, Sendable {
    // 제안을 만들 때 정한다. 두 기기가 같은 제안을 승인해도 대상 문서에 남은 이 ID로 한 번만 적용한다. 이 ID가 생기기
    // 전의 대화 파일에는 없다.
    public var id: UUID?
    public var command: String
    public var input: JSONValue
    public var applied: Bool?
    public var failure: String?
    public var after: [Int]?
    // 사용자가 거절했다. 승인을 기다리는 목록에서 빠지고, 되돌리면 다시 기다린다. 이 값이 생기기 전의 대화 파일에는 없다.
    public var dismissed: Bool?
    // 적용하기 직전에 만든 완료 문구다. 지우는 제안은 적용한 뒤에 대상이 없어 이름을 찾지 못하고 UUID를 보이기 때문이다.
    public var done: String?

    public init(
        id: UUID? = nil, command: String, input: JSONValue, applied: Bool? = nil, failure: String? = nil, after: [Int]? = nil,
        dismissed: Bool? = nil, done: String? = nil
    ) {
        self.id = id
        self.command = command
        self.input = input
        self.applied = applied
        self.failure = failure
        self.after = after
        self.dismissed = dismissed
        self.done = done
    }

    // 이 그룹은 GIST 폴더 밖에 쓰거나(백업, 정리의 백업 사본, 가져오기의 원본) 오디오를 다시 쓴다. 사본의 쓰기
    // 제한은 조정된 쓰기만 막으므로, 이 그룹은 사본에서도 미리 실행만 한다.
    public static func stages(_ command: String) -> Bool {
        command.split(separator: " ").first.map { !unstaged.contains(String($0)) } ?? false
    }

    static let unstaged: Set<String> = ["backup", "cleanup", "import", "recording"]

    public static let marker = "folio-proposal:"

    public var text: String {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys, .withoutEscapingSlashes]
        return Self.marker + String(decoding: (try? encoder.encode(self)) ?? Data(), as: UTF8.self)
    }

    public init?(text: String) {
        guard text.hasPrefix(Self.marker),
            let p = try? JSONDecoder().decode(Self.self, from: Data(text.dropFirst(Self.marker.count).utf8))
        else { return nil }
        self = p
    }

    // 인자가 없는 변경을 다른 변경으로 잘못 보지 않도록, 인자가 없으면 nil을 돌려준다.
    public func target(_ arguments: [String]) -> JSONValue? {
        guard !arguments.isEmpty else { return nil }
        return .object(Dictionary(uniqueKeysWithValues: arguments.map { ($0, input[$0] ?? .null) }))
    }
}

extension Chat {
    public func supersededProposals(targets: [String: ProposalTarget]) -> Set<ProposalRef> {
        var superseded = Set<ProposalRef>()
        for (m, message) in messages.enumerated() {
            // 거절한 뒤 제안은 앞 제안을 대체하지 않는다. 새 안을 거절했으면 앞의 안이 다시 살아난다.
            let later = messages[(m + 1)...].flatMap { $0.proposals ?? [] }.filter { $0.dismissed != true }
                .compactMap { p in targets[p.command].map { (p, $0) } }
            for (i, p) in (message.proposals ?? []).enumerated() where p.applied != true {
                if later.contains(where: { q, target in target.overrides(p, with: q) }) {
                    superseded.insert(ProposalRef(message: message.id, index: i))
                }
            }
        }
        return superseded
    }
}

extension ChatMessage {
    public enum Waiting: Equatable, Sendable {
        case earlier([Int])
        case blocked([Int])
    }

    public func waiting(_ index: Int, refused: (Int) -> Bool) -> Waiting? {
        guard let proposals, proposals.indices.contains(index) else { return nil }
        let pending = Set(proposals[index].after ?? []).filter { $0 < index && $0 >= 0 && proposals[$0].applied != true }.sorted()
        guard !pending.isEmpty else { return nil }
        let dead = pending.filter { j in
            guard refused(j) else { return false }
            if case .earlier? = waiting(j, refused: refused) { return false }
            return true
        }
        return dead.isEmpty ? .earlier(pending) : .blocked(dead)
    }
}
