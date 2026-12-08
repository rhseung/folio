import FolioCore
import Foundation

// 계획의 한 줄이다. 정리 노트 하나가 한 줄이고 그날 할 단계가 그 줄의 칩이다. 단계마다 한 줄이면 하루가 노트 수의 세 배로 길어진다.
public struct PlanRow: Sendable, Equatable, Identifiable {
    public enum Kind: Sendable, Equatable {
        // 과목의 오답을 다시 푼 진행이다. 저장하는 항목이 아니라 풀이 기록에서 계산한 줄이다.
        case wrong(PlanProgress)
        case makeNote(unit: UUID)
        case note(UUID)
        // 묶은 문제풀이다. ID는 묶음의 첫 노트다.
        case joined(UUID)
        case mock
        case custom

        public var isMakeNote: Bool { if case .makeNote = self { true } else { false } }
        public var isNote: Bool {
            switch self {
            case .note, .joined: true
            case .wrong, .makeNote, .mock, .custom: false
            }
        }
        public var isJoined: Bool { if case .joined = self { true } else { false } }
        public var isWrong: Bool { if case .wrong = self { true } else { false } }
    }

    public struct Step: Sendable, Equatable, Identifiable {
        public var item: UUID
        public var stage: PlanStage?
        public var progress: PlanProgress
        // 단계의 노트다. 이름을 붙여 묶은 줄은 노트가 여럿이라 단계마다 제 노트를 연다.
        public var note: UUID?
        // 여러 노트를 묶은 줄에서 단계를 노트로 가르는 이름이다("08"). 노트가 하나인 줄은 nil이다.
        public var name: String?
        // 같은 노트의 같은 단계를 한 번 더 놓은 것이다. 처음 놓은 것과 같은 기록을 세면 놓자마자 끝난 것으로 보이므로 손으로만
        // 체크하고, 이름에 "다시"를 붙인다.
        public var again = false
        public var id: UUID { item }
        public var isDone: Bool { progress.isDone }
        public var label: String? { stage.map { again ? String(localized: .planStageAgain($0.label)) : $0.label } }

        public init(item: UUID, stage: PlanStage?, progress: PlanProgress, note: UUID? = nil, name: String? = nil) {
            self.item = item
            self.stage = stage
            self.progress = progress
            self.note = note
            self.name = name
        }
    }

    public var id: String
    public var courseId: UUID
    public var examId: UUID?
    public var kind: Kind
    public var title: String
    // 정리 노트를 만들 단원의 이름이다. 다른 줄은 제목이 대상을 말한다.
    public var subject: String?
    // 노트 줄의 주제다. 줄의 이름은 그날 할 일("06 정독 및 증명")이고 노트 이름은 이 둘째 줄로 내린다.
    public var topic: String?
    public var day: LocalDate
    // 밀린 줄이 원래 있던 날이다.
    public var lateFrom: LocalDate?
    public var steps: [Step]
    // 하루 안에서 서는 자리다. 줄의 단계 가운데 가장 앞선 자리다.
    public var order: Double
    // 같은 노트의 단계 가운데 이 줄에 없는 것이다. 있으면 이 줄로 합칠 수 있다.
    public var apart: [UUID] = []

    public init(
        id: String, courseId: UUID, examId: UUID?, kind: Kind, title: String, subject: String?, day: LocalDate, lateFrom: LocalDate?,
        steps: [Step], topic: String? = nil, order: Double = 0
    ) {
        self.order = order
        self.topic = topic
        self.id = id
        self.courseId = courseId
        self.examId = examId
        self.kind = kind
        self.title = title
        self.subject = subject
        self.day = day
        self.lateFrom = lateFrom
        self.steps = steps
    }

    public var isLate: Bool { lateFrom != nil }
    public var isDone: Bool {
        if case .wrong(let progress) = kind { return progress.isDone }
        return !steps.isEmpty && steps.allSatisfy(\.isDone)
    }

    // 미루기, 앞당기기, 날짜 고르기가 옮기는 항목이다. 끝낸 단계는 그날에 두고, 하다 만 단계는 한 만큼 찬 채로 옮긴다.
    public var open: [UUID] { steps.filter { !$0.isDone }.map(\.item) }

    public var doneSteps: Int { shownSteps.count(where: \.isDone) }

    // 그릴 단계다. 묶은 문제풀이의 항목은 한 문제집이라 하나로 그린다. 하나만 손으로 체크했으면 남은 항목의 진행을 보인다.
    public var shownSteps: [Step] {
        guard kind.isJoined else { return steps }
        return (steps.first { !$0.isDone } ?? steps.first).map { [$0] } ?? []
    }

    // 단계를 누르면 여는 곳이다. 모의고사와 어제 오답은 풀기를 열므로 여기서 정하지 않는다.
    public func link(for stage: PlanStage?) -> AppLink? { link(note: nil, stage: stage) }

    public func link(for step: Step) -> AppLink? { link(note: step.note, stage: step.stage) }

    private func link(note stepNote: UUID?, stage: PlanStage?) -> AppLink? {
        // 여러 노트를 묶은 줄의 이름은 어느 노트도 가리키지 않는다.
        if stepNote == nil, stage == nil, spansNotes { return nil }
        let stage = stage ?? onlyStage
        switch kind {
        case .note(let first):
            let note = stepNote ?? first
            // 증명과 문제풀이는 그 노트의 문제집으로 푼다. 문제집이 없으면 그 주소가 만들기를 연다. 줄의 이름을 누르면 노트를 연다.
            if let kind = stage.flatMap(ProblemKind.init(stage:)) { return .booklet(note, kind) }
            return AppLink(.note, note)
        case .joined(let note): return .booklet(note, .solve)
        case .makeNote(let unit): return AppLink(.unit, unit)
        case .wrong, .mock, .custom: return nil
        }
    }

    // 정독은 노트를 읽으며 그 노트의 카드를 넘기는 일이다. 정독 단계를 누르면 노트 옆 칸에 이 카드 칸을 함께 연다.
    public func companion(for stage: PlanStage?) -> AppLink? { companion(note: nil, stage: stage) }

    public func companion(for step: Step) -> AppLink? { companion(note: step.note, stage: step.stage) }

    private func companion(note stepNote: UUID?, stage: PlanStage?) -> AppLink? {
        if stepNote == nil, stage == nil, spansNotes { return nil }
        if case .note(let first) = kind, (stage ?? onlyStage) == .read { return AppLink(.noteCards, stepNote ?? first) }
        return nil
    }

    // 이름을 붙여 여러 노트를 한 줄로 묶었다. 문제집 하나로 묶은 줄(`joined`)은 그 문제집 하나를 연다.
    public var spansNotes: Bool {
        guard case .note = kind else { return false }
        return Set(steps.compactMap(\.note)).count > 1
    }

    // 단계가 하나인 줄은 이름이 그 단계를 말하므로("08 문제풀이"), 이름을 누르면 노트가 아니라 그 단계가 열린다.
    private var onlyStage: PlanStage? { steps.count == 1 ? steps[0].stage : nil }

    // 노트 이름의 차례 번호와 주제다. "기말 06 Menger 정리"는 ("06", "Menger 정리")이고 번호가 없으면 nil이다.
    public static func numbered(_ note: String) -> (number: String, topic: String)? {
        guard let match = note.wholeMatch(of: /\S+\s+(\d+)\s+(.+)/) else { return nil }
        return (String(match.1), String(match.2))
    }

    // 노트 줄의 이름은 그날 할 단계다. 노트 이름을 앞에 두면 작은 카드에서 할 일이 잘린다.
    public static func task(note: String, stages: [PlanStage]) -> (title: String, topic: String) {
        task(note: note, labels: stages.map(\.label))
    }

    public static func task(note: String, labels: [String]) -> (title: String, topic: String) {
        let work =
            switch labels.count {
            case 0: note
            case 1: labels[0]
            case 2: String(localized: .planRowStagesTwo(labels[0], labels[1]))
            default: String(localized: .planRowStagesMany(labels.dropLast().joined(separator: ", "), labels[labels.count - 1]))
            }
        guard let (number, topic) = numbered(note) else { return (work, note) }
        return (String(localized: .planRowNumbered(number, work)), topic)
    }

    public func commands(today: LocalDate) -> [PlanItemMenuCommand] {
        guard examId != nil else { return [] }
        var commands: [PlanItemMenuCommand] = []
        if !open.isEmpty {
            if day > today { commands.append(.advance) }
            commands += [.postpone, .pickDay]
        }
        // 끝낸 묶음을 풀면 노트마다의 진행으로 돌아가 끝낸 단계가 다시 남으므로, 남은 것이 있을 때만 고친다.
        commands += [.moveUp, .moveDown]
        if case .note = kind {
            commands.append(.rename)
            if !spansNotes {
                if !apart.isEmpty { commands.append(.merge) }
                if steps.count > 1 { commands.append(.detach) }
            }
        }
        if steps.contains(where: { $0.stage == .solve && !$0.isDone }) { commands += kind.isJoined ? [.join, .split] : [.join] }
        commands += [.done(isDone), .remove]
        return commands.inMenuOrder()
    }
}
