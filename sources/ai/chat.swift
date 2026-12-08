import FolioCore
import FolioDomain
import Foundation

extension ContextBuilder {
    public static let chatBudgetTokens = 150_000

    public static func rules(_ text: String) -> ContextItem {
        ContextItem(id: "rules", title: "노트 작성 규칙", tier: .userRules, text: text)
    }

    // 경로와 ID를 글에 넣지 않으면 Claude가 어느 파일인지 몰라, 비슷한 노트를 열린 노트로 잘못 짚었다.
    public static func note(id: UUID, title: String, path: String, body: String, images: [ContextItem.Image] = [], open: Bool)
        -> ContextItem
    {
        ContextItem(
            id: "note:\(id)", title: open ? "열린 노트: \(title)" : "노트: \(title)", tier: open ? .focus : .related,
            text: "경로: \(path)\nID: \(id.uuidString)\n\n\(body)", images: images)
    }

    // 화면에서 고른 글이다. 어디서 골랐는지 함께 실어 Claude가 그 자리를 찾을 수 있게 한다.
    public static func selection(_ text: String, in source: String) -> ContextItem {
        let lines = text.split(separator: "\n", omittingEmptySubsequences: false).count
        return ContextItem(id: selectionID, title: "선택: \(source) \(lines)줄", tier: .focus, text: "고른 곳: \(source)\n\n\(text)")
    }

    public static let selectionID = "selection"

    // 과목 밖 대화의 맥락이다. 과목마다의 요약을 통째로 싣지 않고 이번 학기 과목 목록과 오늘 할 일만 싣는다. 나머지는 Claude가
    // 도구로 읽는다. 과목 목록은 캐시되는 앞부분이라 정렬하고 날짜를 넣지 않는다. 오늘 할 일은 날마다 바뀌므로 뒤쪽 층에 둔다.
    public static func generalItems(
        courses: [CourseFile], settings: Settings, panes: ContextItem? = nil, added: [ContextItem], removed: Set<String>, now: Date,
        calendar: Calendar = .current
    ) -> [ContextItem] {
        let sorted = courses.sorted { $0.course.title < $1.course.title }
        let list = ["이번 학기 과목:"] + sorted.map { "- \($0.course.title) (ID: \($0.course.id.uuidString))" }
        var items = [
            ContextItem(id: "semester", title: "이번 학기 과목", tier: .courseSummary, text: list.joined(separator: "\n")),
            rules(settings.noteRules),
        ]
        if let panes { items.append(panes) }

        let today = TodaySummary.build(courses: courses, now: now, settings: settings, calendar: calendar)
        let name = Dictionary(courses.map { ($0.course.id, $0.course.title) }, uniquingKeysWith: { first, _ in first })
        func day(_ date: Date?) -> String { date.map { " " + $0.formatted(.iso8601.year().month().day()) } ?? "" }
        var lines: [String] = []
        lines += today.classesToday.map { "- 수업: \(name[$0.courseId] ?? "")" }
        lines += (today.overdue + today.deadlines).map {
            "- 마감: \(name[$0.courseId] ?? "") \($0.assignment.title)\(day($0.assignment.due))"
        }
        lines += today.exams.map { "- 시험: \(name[$0.courseId] ?? "") \($0.exam.title) D-\($0.dDay)" }
        if !lines.isEmpty {
            items.append(ContextItem(id: "today", title: "오늘 할 일", tier: .focus, text: (["오늘 할 일:"] + lines).joined(separator: "\n")))
        }
        for item in added where !items.contains(where: { $0.id == item.id }) { items.append(item) }
        return items.filter { !removed.contains($0.id) }
    }

    // 끌어다 놓거나 붙여 넣은 과목 밖의 파일이다. 글이나 그림 하나를 싣는다.
    public static func attachment(name: String, text: String?, image: Data?) -> ContextItem {
        ContextItem(
            id: "attachment:\(name)", title: "붙인 것: \(name)", tier: .focus, text: text ?? "",
            images: image.map { [ContextItem.Image(name: name, data: $0)] } ?? [])
    }

    public static func material(path: String, text: String) -> ContextItem {
        ContextItem(id: "material:\(path)", title: "자료: \(path)", tier: .related, text: text)
    }

    // `page`는 사용자와 앱 링크(`#page=N`)가 세는 대로 1부터 센다. 슬라이드의 글만 보내면 그림과 수식이 빠지므로 그림도
    // 함께 보낸다.
    public static func materialPage(id: UUID, path: String, page: Int, text: String, image: ContextItem.Image?) -> ContextItem {
        ContextItem(
            id: "material:\(path)#page=\(page)", title: "자료: \(path) \(page)쪽", tier: .focus,
            text: "경로: \(path)\nID: \(id.uuidString)\n쪽: \(page)\n\n\(text)", images: image.map { [$0] } ?? [])
    }

    // 노트의 한 절이다. 카드를 이은 절처럼 근거가 노트의 한 부분일 때, 노트 전체 대신 그 절만 싣는다.
    public static func noteSection(id: UUID, title: String, path: String, section: String, body: String) -> ContextItem {
        ContextItem(
            id: "note:\(id)#\(section)", title: "노트: \(title) › \(section)", tier: .focus,
            text: "경로: \(path)\nID: \(id.uuidString)\n절: \(section)\n\n\(body)")
    }

    // 사용자가 맞는지 물은 카드다. 고친 카드를 같은 ID로 제안할 수 있도록 `card add`가 받는 JSON을 그대로 싣는다. 손으로 옮겨 적은
    // 카드에서는 이은 노트, 절, 출처 같은 칸이 빠진다.
    public static func card(_ card: StudyCard, unit: String?, note: String?, source: String?) -> ContextItem {
        let kind =
            switch card.kind {
            case .flip: "앞뒤"
            case .trueFalse: "참거짓"
            case .choice: "객관식"
            }
        var lines = ["ID: \(card.id.uuidString)", "형식: \(kind)"]
        if let unit { lines.append("단원: \(unit)") }
        switch card.kind {
        case .flip: lines += ["앞: \(card.front)", "뒤: \(card.back)"]
        case .trueFalse: lines += ["문장: \(card.front)", "답: \(card.answer == true ? "참" : "거짓")", "이유: \(card.back)"]
        case .choice:
            let options = (card.options ?? []).enumerated().map { i, option in "\(i + 1). \(option)" + (i == card.correct ? " (정답)" : "") }
            lines += ["물음: \(card.front)"] + options + ["이유: \(card.back)"]
        }
        if let note { lines.append("이은 노트: \(note)" + (card.noteSection.map { ", 절: \($0)" } ?? "")) }
        if let source { lines.append("출처: \(source)" + (card.page.map { " \($0)쪽" } ?? "")) }
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys, .withoutEscapingSlashes]
        encoder.dateEncodingStrategy = .iso8601
        if let data = try? encoder.encode(card), let json = String(bytes: data, encoding: .utf8) {
            lines += ["", "card add에 넣는 JSON이다. 같은 id로 넣으면 이 카드를 바꾼다.", json]
        }
        let front = card.front.count > cardTitle ? card.front.prefix(cardTitle) + "…" : card.front
        return ContextItem(id: "card:\(card.id)", title: "카드: \(front)", tier: .focus, text: lines.joined(separator: "\n"))
    }

    static let cardTitle = 24

    public struct Pane: Sendable, Equatable {
        public var address: String
        public var shows: String?
        public var focused: Bool

        public init(address: String, shows: String?, focused: Bool) {
            self.address = address
            self.shows = shows
            self.focused = focused
        }
    }

    public static func panes(_ panes: [Pane]) -> ContextItem? {
        guard panes.count > 1 else { return nil }
        let ordered = panes.filter(\.focused) + panes.filter { !$0.focused }
        let lines = ordered.map { pane in
            guard let shows = pane.shows else { return "- (접힘) \(pane.address)" }
            return "- \(pane.focused ? "[초점] " : "")\(shows): \(pane.address)"
        }
        return ContextItem(
            id: "panes", title: "열린 칸 \(panes.count)개", tier: .focus,
            text: "창의 탭에 나란히 열린 칸이다. 초점 칸이 사용자가 지금 보는 칸이다.\n" + lines.joined(separator: "\n"))
    }

    public static func chatItems(
        course: CourseFile, rules: String, panes: ContextItem? = nil, openNote: ContextItem?,
        alsoOpen: [ContextItem] = [], added: [ContextItem], removed: Set<String>, now: Date
    ) -> [ContextItem] {
        var items = [courseSummary(course, now: now), Self.rules(rules)]
        if let panes { items.append(panes) }
        if let openNote { items.append(openNote) }
        for item in alsoOpen where !items.contains(where: { $0.id == item.id }) { items.append(item) }
        for item in added where !items.contains(where: { $0.id == item.id }) { items.append(item) }
        return items.filter { !removed.contains($0.id) }
    }
}

extension ClaudeClient {
    static let chatInstructions = """
        You are a study assistant inside Folio, a university student's course notebook. Use the course context you are \
        given and say so when the answer is not in it. Answer in Korean unless asked otherwise. Write math as LaTeX in $…$ \
        and $$…$$, one display equation per block. When writing note content, follow the note-writing rules and Folio's \
        note syntax: callouts `> [!type] title` (`[!type]-` starts folded), links `[[note:<ID>|name]]` and \
        `[[material:<ID>#page=N|name]]`, diagrams in ```mermaid fences. Before writing an SVG figure or a widget, read \
        note_format once and look at your drafts with note_figure_render or note_widget_render. Change Folio's data only \
        by calling a tool: a tool call written out in the answer text, as a command name with JSON, changes nothing and \
        the user sees it as raw text. After an answer that proposed changes, the next user turn opens with a \
        <proposal_states> block written by Folio; rely on it rather than guessing whether a change was made. \
        Put the whole answer in your final message. Write nothing between tool calls: only the final message is kept and \
        shown as the answer. To read a lecture or a textbook PDF, skim it first with material_read and titles (page \
        titles, word counts and its outline), then read the text of only the pages you need, and ask for page pictures \
        (images) only where the text says too little: figures, formulas, scans. Read a class's recording with \
        recording_transcript and a note's pictures or handwriting photos with note_images. Each read stops at a limit and \
        says where the next one starts; read on only as far as the question needs.
        """

    // 제안의 상태를 답의 글 끝에 붙이지 않고 다음 사용자 차례에 둔다. assistant 차례에 "명령 {JSON}: 상태" 줄이 있으면
    // 모델이 그 모양을 따라 도구를 부르지 않고 같은 줄을 답에 글로 써서, 제안 카드가 아니라 날 JSON이 보인다.
    static func proposalStates(_ message: ChatMessage, superseded: Set<Int> = []) -> String? {
        guard let proposals = message.proposals, !proposals.isEmpty else { return nil }
        let lines = proposals.enumerated().map { i, p in
            let state =
                p.applied == true
                ? "applied"
                : p.dismissed == true
                    ? "not applied; the user rejected it"
                    : p.failure.map { "the user applied it and it failed: \($0)" }
                        ?? (superseded.contains(i)
                            ? "not applied; superseded by a later proposal" : "not applied; the user has not approved it")
            return "- \(p.command) \(brief(p.input)): \(state)"
        }
        return """
            <proposal_states>
            Folio's record of the changes your previous answer proposed through tool calls, and what became of each:
            \(lines.joined(separator: "\n"))
            </proposal_states>
            """
    }

    // API는 빈 text 블록을 받지 않는다. 글 없이 제안만 한 답은 이 자리표시로 보낸다.
    static let wordlessAnswer = "(This answer had no text.)"

    static func history(_ past: [ChatMessage], superseded: Set<ProposalRef> = []) -> (messages: [Message], states: [String]) {
        var messages: [Message] = []
        var states: [String] = []
        for m in past {
            if m.role == .user {
                messages.append(Message(role: .user, content: states.map { .text($0) } + [.text(m.text)]))
                states = []
            } else {
                messages.append(Message(role: .assistant, content: [.text(m.text.isEmpty ? wordlessAnswer : m.text)]))
                let replaced = Set(superseded.filter { $0.message == m.id }.map(\.index))
                if let state = proposalStates(m, superseded: replaced) { states.append(state) }
            }
        }
        return (messages, states)
    }

    static func brief(_ input: JSONValue) -> String {
        func cut(_ v: JSONValue) -> JSONValue {
            switch v {
            case .string(let s) where s.count > 80: .string(String(s.prefix(80)) + "… (\(s.count) characters)")
            case .object(let o): .object(o.mapValues(cut))
            case .array(let a): .array(a.map(cut))
            default: v
            }
        }
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys, .withoutEscapingSlashes]
        return String(decoding: (try? encoder.encode(cut(input))) ?? Data(), as: UTF8.self)
    }

    public func reply(
        to chat: Chat, context: BuiltContext, targets: [String: ProposalTarget] = [:], tools: (any ToolBox)? = nil,
        budget: AnswerBudget? = nil, onEvent: (@Sendable (StreamEvent) -> Void)? = nil
    ) async throws -> MessagesResponse {
        guard let last = chat.messages.last, last.role == .user else { throw ClaudeError.invalidOutput("no question to answer") }
        let past = Self.history(Array(chat.messages.dropLast()), superseded: chat.supersededProposals(targets: targets))
        // 지난 대화는 질문마다 그대로이므로 그 끝에 캐시 지점을 둔다. 그 뒤의 맥락은 화면에 따라 바뀌어 지점 뒤에 둔다.
        var messages = past.messages.cachedToEnd
        messages.append(Message(role: .user, content: context.userBlocks + past.states.map { .text($0) } + [.text(last.text)]))
        return try await text(
            .chat, system: [.text(Self.chatInstructions)] + context.system, messages: messages, tools: tools, budget: budget,
            onEvent: onEvent)
    }
}
