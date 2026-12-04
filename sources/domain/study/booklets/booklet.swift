import FolioCore
import Foundation

// 정리 노트 하나의 문제집이다(#577 "정리 노트의 문제집"). 노트와 종류마다 하나이고, 계획에서 그 노트의 증명이나 문제풀이 단계에
// 이어진다. 다시 만들면 새 문제집이 생기지 않고 이 문제집의 문제와 PDF가 바뀐다.
public struct Booklet: Entity {
    public var id: UUID
    public var createdAt: Date
    public var updatedAt: Date
    public var updatedBy: DeviceID

    public var noteId: UUID
    public var kind: ProblemKind
    // 문제집에 넣은 문제다. 진행은 이 가운데 이 문제집으로 채점받은 문제를 센다.
    public var problems: [UUID]
    // 만들 때 켠 재료다. 다시 만들 때 같은 재료에서 시작한다.
    public var sources: [BookletSource]
    public var materialId: UUID?
    public var solutionMaterialId: UUID?
    // 다른 노트의 문제풀이와 묶은 문제집이다. 없으면 이 노트만의 문제집이다.
    public var joined: BookletJoined?

    public init(
        device: DeviceID, at date: Date, noteId: UUID, kind: ProblemKind, problems: [UUID] = [],
        sources: [BookletSource] = BookletSource.defaults,
        materialId: UUID? = nil, solutionMaterialId: UUID? = nil
    ) {
        id = Self.id(note: noteId, kind: kind)
        createdAt = date
        updatedAt = date
        updatedBy = device
        self.noteId = noteId
        self.kind = kind
        self.problems = problems
        self.sources = sources
        self.materialId = materialId
        self.solutionMaterialId = solutionMaterialId
    }

    // ID는 노트와 종류에서 정해진다. 두 기기가 같은 노트의 문제집을 따로 만들어도 하나로 합쳐지고, 다시 만든 뒤에도 채점 기록
    // (`ProblemSolveEvent.runId`)이 같은 문제집을 가리킨다.
    public static func id(note: UUID, kind: ProblemKind) -> UUID {
        ContentHash.uuid(of: "booklet/\(note.uuidString)/\(kind.rawValue)")  // strings: data, ID를 만드는 글
    }
}

extension CourseFile {
    // 묶인 노트의 문제집은 그 묶음의 문제집이다.
    public func booklet(note: UUID, kind: ProblemKind) -> Booklet? {
        joinedBooklet(of: note, kind: kind) ?? booklets.first { $0.noteId == note && $0.kind == kind }
    }

    // 노트 문제집과 풀이집 PDF를 둘 폴더다(과목 폴더 기준). 만든 적이 있으면 PDF마다 그 PDF가 지금 있는 폴더에 다시 쓴다.
    // 사용자가 옮긴 PDF를 다시 만들 때 처음 자리에 사본이 생기지 않게 하기 위해서다. 한쪽만 남아 있으면 다른 쪽도 그 옆에
    // 둔다. 처음 만들면 그 단계를 계획에 둔 시험의 폴더 이름으로 Study 아래에 둔다. 시험마다 수십 개씩 생겨서 Study 바로
    // 아래에 두면 다른 파일을 찾을 수 없다.
    public func bookletFolders(note: UUID, kind: ProblemKind) -> (problems: String, solutions: String) {
        let made = booklet(note: note, kind: kind)
        let folder = { (id: UUID?) -> String? in
            guard let path = materials.first(where: { $0.id == id })?.path, let slash = path.lastIndex(of: "/") else { return nil }
            return String(path[..<slash])
        }
        let problems = folder(made?.materialId), solutions = folder(made?.solutionMaterialId)
        let fallback = problems ?? solutions ?? newBookletFolder(note: note, kind: kind)
        return (problems ?? fallback, solutions ?? fallback)
    }

    private func newBookletFolder(note: UUID, kind: ProblemKind) -> String {
        let study = CourseFolder.study.rawValue
        let planned = exams.filter { exam in exam.plan.contains { !$0.isRemoved && $0.target == .note(note, kind.stage) } }
        let exam = planned.max { a, b in (a.start ?? .distantPast) < (b.start ?? .distantPast) }
        return exam?.folder.map { "\(study)/\($0)" } ?? study
    }

    // 문제집은 이름을 저장하지 않고 노트와 종류로 부른다("기말 02 Hall의 정리 증명 문제집").
    public func name(of booklet: Booklet) -> String {
        String(localized: .bookletName(bookletTitle(note: booklet.noteId, kind: booklet.kind), booklet.kind.stage.label))
    }
}

extension CourseStudy {
    // 문제가 이 문제집으로 받은 마지막 채점이다. 문제집 페이지는 한 벌을 채점할 때 풀이 기록의 `runId`에 문제집의 ID를 적는다.
    // `since`가 있으면 그 공부일부터 받은 채점만 본다. 지난 시험 때 받은 채점을 이 시험의 진행으로 세지 않기 위해서다.
    public func grade(of problem: UUID, in booklet: Booklet, since: LocalDate?) -> ProblemAttempt? {
        let runs = file.gradingRuns(of: booklet)
        return problems[problem]?.attempts.last { attempt in runs.contains(attempt.runId) && (since.map { attempt.day >= $0 } ?? true) }
    }

    // 문제집의 진행이다. 일부만 내면 낸 만큼만 찬다. 묶음에서 지워진 문제는 세지 않는다.
    public func progress(of booklet: Booklet, since: LocalDate?) -> PlanProgress {
        let listed = booklet.problems.filter { problems[$0] != nil }
        return PlanProgress(done: listed.count { grade(of: $0, in: booklet, since: since) != nil }, total: listed.count)
    }

    // 문제집 페이지가 진행을 세기 시작하는 공부일이다. 계획의 칩과 같은 날부터 세도록 그 단계를 놓은 시험의 기간에서 읽는다.
    public func gradeStart(of booklet: Booklet) -> LocalDate? { planExam(ofNote: booklet.noteId, stage: booklet.kind.stage)?.readStart }
}
