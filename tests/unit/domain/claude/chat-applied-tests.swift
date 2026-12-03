import FolioDomain
import Foundation
import Testing

struct ChatAppliedTests {
    let device = UUID()

    func chat(_ proposals: [ActionProposal]) -> Chat {
        Chat(device: device, at: .now, messages: [ChatMessage(role: .assistant, text: "", at: .now, proposals: proposals)])
    }

    @Test func aProposalAnotherDeviceAppliedReadsAsApplied() {
        let done = UUID(), open = UUID()
        let marked = chat([
            ActionProposal(id: done, command: "exam add", input: .null, failure: "이미 있는 ID"),
            ActionProposal(id: open, command: "exam add", input: .null),
            ActionProposal(command: "exam add", input: .null),
        ]).markingApplied([done])
        let proposals = marked.messages[0].proposals ?? []
        #expect(proposals.map { $0.applied == true } == [true, false, false])
        #expect(proposals[0].failure == nil)
    }

    @Test func nothingAppliedLeavesTheChat() {
        let c = chat([ActionProposal(id: UUID(), command: "exam add", input: .null)])
        #expect(c.markingApplied([]) == c)
        #expect(c.markingApplied([UUID()]) == c)
    }

    @Test func waitingLeavesOutAppliedDismissedAndSupersededProposals() {
        let target = ["note write": ProposalTarget(arguments: ["note"], effect: .replaces(covers: []))]
        func write(_ note: String) -> ActionProposal { ActionProposal(command: "note write", input: .object(["note": .string(note)])) }
        let first = ChatMessage(
            role: .assistant, text: "", at: .now,
            proposals: [
                write("a"), ActionProposal(command: "exam add", input: .null, applied: true),
                ActionProposal(command: "exam add", input: .null, dismissed: true), ActionProposal(command: "exam add", input: .null),
            ])
        let second = ChatMessage(role: .assistant, text: "", at: .now, proposals: [write("a")])
        let c = Chat(device: device, at: .now, messages: [first, second])
        #expect(c.waiting(targets: target) == [ProposalRef(message: first.id, index: 3), ProposalRef(message: second.id, index: 0)])
        #expect(c.pending(course: UUID(), targets: target).count == 2)
    }

    @Test func dismissingWaitingLeavesAppliedProposalsAndCanBeUndonePerProposal() {
        let c = chat([
            ActionProposal(command: "exam add", input: .null, applied: true), ActionProposal(command: "exam add", input: .null),
        ])
        let dismissed = c.dismissingWaiting(targets: [:])
        #expect(dismissed.messages[0].proposals?.map(\.dismissed) == [nil, true])
        #expect(dismissed.waiting(targets: [:]).isEmpty)
        #expect(dismissed.dismissingWaiting(targets: [:]) == dismissed)
    }
}
