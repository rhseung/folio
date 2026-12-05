import FolioCore
import Foundation

public struct Chat: Entity {
    public var id: UUID
    public var createdAt: Date
    public var updatedAt: Date
    public var updatedBy: DeviceID

    public var title: String
    public var messages: [ChatMessage]
    // 이 대화만 쓰는 모델이다. 없으면 설정의 패널 대화 모델을 쓴다. 설정을 바꾸지 않고 덮어써야, 한 대화를 위해 비싼 모델로 바꾼
    // 것이 다음 새 대화에 남지 않는다.
    public var model: String?

    public init(id: UUID = UUID(), device: DeviceID, at date: Date, title: String = "새 대화", messages: [ChatMessage] = []) {
        self.id = id
        createdAt = date
        updatedAt = date
        updatedBy = device
        self.title = title
        self.messages = messages
    }

    // 다른 기기가 먼저 적용한 제안은 이 기기의 대화 파일에 적용 표시가 없다. 과목 문서에 남은 제안 ID로 적용된 것으로
    // 읽는다. 그러지 않으면 새 항목을 더하는 제안은 미리 실행에서 ID가 겹쳐 거절된 것으로 보인다.
    public func markingApplied(_ applied: Set<UUID>) -> Chat {
        guard !applied.isEmpty else { return self }
        var chat = self
        for m in chat.messages.indices {
            for i in (chat.messages[m].proposals ?? []).indices {
                guard let id = chat.messages[m].proposals?[i].id, applied.contains(id) else { continue }
                chat.messages[m].proposals?[i].applied = true
                chat.messages[m].proposals?[i].failure = nil
            }
        }
        return chat
    }
}

extension Chat {
    // 승인을 기다리는 제안이다. 적용하지도 거절하지도 않았고 뒤 제안에 대체되지 않았다. 다른 기기가 적용한 제안을 빼려면
    // 먼저 `markingApplied`를 거친다.
    public func waiting(targets: [String: ProposalTarget]) -> [ProposalRef] {
        let superseded = supersededProposals(targets: targets)
        return messages.flatMap { m in
            (m.proposals ?? []).indices.compactMap { i -> ProposalRef? in
                let ref = ProposalRef(message: m.id, index: i)
                guard let p = m.proposals?[i], p.applied != true, p.dismissed != true, !superseded.contains(ref) else { return nil }
                return ref
            }
        }
    }

    public func pending(course: UUID, targets: [String: ProposalTarget]) -> [Proposal] {
        waiting(targets: targets).compactMap { ref -> Proposal? in
            guard let p = messages.first(where: { $0.id == ref.message })?.proposals?[ref.index] else { return nil }
            let source = ChatProposal(course: course, chat: id, chatTitle: title, message: ref.message, index: ref.index, proposal: p)
            return Proposal(kind: .claude, source: .claude(source), action: p)
        }
    }

    // 기다리는 제안을 모두 거절한다. 거절은 대화에만 남고 되돌릴 수 있다.
    public func dismissingWaiting(targets: [String: ProposalTarget]) -> Chat {
        var chat = self
        for ref in waiting(targets: targets) {
            guard let m = chat.messages.firstIndex(where: { $0.id == ref.message }) else { continue }
            chat.messages[m].proposals?[ref.index].dismissed = true
        }
        return chat
    }
}
