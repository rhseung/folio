import FolioCore
import FolioDomain
import FolioStorage
import Foundation

@Action(
    "booklet make", "정리 노트의 증명 문제집이나 문제풀이 문제집과 그 풀이집 PDF를 만들어 Study에 두고 계획의 그 단계에 잇기",
    discussion:
        "문제집은 노트와 종류마다 하나이고, 다시 만들면 그 문제집의 문제와 PDF가 바뀐다. PDF는 그 단계를 계획에 둔 시험의 폴더 이름으로 Study 아래(Study/Final)에 둔다. 계획에 없는 노트의 문제집은 Study 바로 아래에 둔다. 옮긴 문제집은 다시 만들어도 옮긴 폴더에 쓴다. 문제는 그 노트 범위(노트에 이은 단원과 그 하위 단원)의 문제 가운데 그 종류의 문제다. 재료는 과제(assignment), 족보(past_exam), 렉처(lecture: 노트의 정리 블록과 Claude가 쓴 문제), 연습(exercise), 교재(textbook)이고, --source를 빼면 교재를 뺀 전부다. 목록은 booklet show로 본다. 문제를 하나씩 고르려면 folio run의 입력에 problems(문제 ID 배열)를 준다. 여러 노트의 문제풀이를 exam plan join으로 묶었으면 묶은 노트 모두의 범위에서 고르고, 문제집 하나가 묶인 단계를 함께 채운다. 계획의 증명과 문제풀이 단계는 이 문제집의 문제 가운데 이 문제집으로 채점받은 문제 수로 찬다. 채점은 problem solve --booklet <노트>로 남긴다. 문제집의 문제와 머리는 영어로 찍는다. 증명 문제집은 노트의 정리를 영어로 옮긴 이름과 글로 찍고, 노트의 제목도 영어 제목으로 찍는다. 풀이집의 풀이는 노트의 증명을 쓴 그대로 찍고, 증명 안의 그림도 함께 넣는다. 다시 그린 그림과 증명 안의 그림은 만들 때 PDF로 그려 넣고, 그릴 수 없는 곳에서는 그림이 든 문제집을 만들지 않고 알린다. 영어 글이 없는 정리가 들어 있거나 그 노트의 영어 제목이 없으면 만들지 않고 알린다. 정리가 없는 문제집은 영어 제목이 없어도 만들고, 표지에 노트의 제목을 빼고 종류만 찍는다. 과목에 영어 이름이 없으면 과목 코드만 찍는다. 앱은 만들 때 Claude에게 옮기게 하고, 명령줄에서는 problem english와 booklet title로 옮긴 글을 넣는다.",
    effect: .creates, done: "노트 '{note}'의 문제집을 만들었습니다",
    examples: [
        #"folio booklet make "EC4207/매칭 정리" solve --dry-run"#,
        #"folio booklet make "EC4207/매칭 정리" solve --source exercise --source textbook"#,
    ],
    phrases: ["증명 문제집", "문제풀이 문제집", "정리 노트 문제집", "노트 문제집 만들기"],
    panel: true)
public struct BookletMake {
    @Arg var course: Course.ID
    /// 정리 노트
    @Arg var note: Note.ID
    /// 종류: proof(증명), solve(문제풀이)
    @Arg var kind: ProblemKind
    /// 재료: assignment, past_exam, lecture, exercise, textbook. 빼면 교재를 뺀 전부
    @CLIName("source") var sources: [BookletSource] = []
    /// 넣을 문제의 ID. 빼면 켠 재료에서 나온 문제 전부
    @Hidden var problems: [UUID] = []
    /// 앱이 빌드해 둔 문제집 PDF. 빌드 출력 폴더 밖의 파일은 받지 않는다. 빼면 직접 빌드한다
    @Hidden var pdf: String?
    /// 앱이 빌드해 둔 풀이집 PDF
    @Hidden var solutionsPDF: String?
    /// 같은 이름의 PDF가 Folio가 만든 것이 아니어도 바꾼다
    var overwrite = false

    // 이 문제집을 빌드할 파일이다. 그림은 `ctx`가 그린다(`ProblemCollectionFiles.art`).
    public func files(_ ctx: ActionContext) throws -> ProblemCollectionFiles {
        let plan = try BookletPlan(self, ctx)
        let art = try ProblemCollectionFiles.art(ctx, store: try ctx.store(course), file: plan.file, problems: plan.problems)
        return try files(plan, ctx, art: art)
    }

    private func files(_ plan: BookletPlan, _ ctx: ActionContext, art: [UUID: ProblemCollectionFiles.Art] = [:]) throws
        -> ProblemCollectionFiles
    {
        ProblemCollectionFiles(
            store: try ctx.store(course), file: plan.file, semester: try ctx.semester(of: plan.file.course),
            author: try ctx.settings().study.coverName, problems: plan.problems, art: art, edition: plan.edition,
            halfLines: try ctx.settings().study.halfPageLines)
    }

    public func run(_ ctx: ActionContext) throws {
        let store = try ctx.store(course)
        let plan = try BookletPlan(self, ctx)
        var files = try files(plan, ctx)
        // 앱이 빌드해 둔 PDF에는 앱이 그린 그림이 이미 들어 있다. 직접 빌드할 때는 여기서 그린다. 그리는 데 그림마다 시간이
        // 걸리므로, 어차피 만들지 않을 문제집은 그리기 전에 거절한다.
        if !isBuilt {
            try files.refuseUntranslated()
            let art = try ProblemCollectionFiles.art(ctx, store: store, file: plan.file, problems: plan.problems)
            if !art.isEmpty { files = try self.files(plan, ctx, art: art) }
        }
        guard
            try files.place(ctx, course: course, store: store, file: plan.file, pdf: pdf, solutionsPDF: solutionsPDF, overwrite: overwrite)
        else { return }
        try ctx.edit(course) { f in
            if let theorems = plan.theorems { f.syncTheorems(theorems, of: note, by: ctx.device, at: ctx.now) }
            let made = try files.register(in: &f, store: store, ctx: ctx)
            var booklet = f.booklet(note: note, kind: kind) ?? Booklet(device: ctx.device, at: ctx.now, noteId: note, kind: kind)
            booklet.problems = plan.problems
            booklet.sources = plan.sources
            booklet.materialId = made.problems
            booklet.solutionMaterialId = made.solutions
            booklet.touch(by: ctx.device, at: ctx.now)
            f.booklets.removeAll { $0.id == booklet.id }
            f.booklets.append(booklet)
        }
        if let made = try ctx.file(course).booklet(note: note, kind: kind) { ctx.made(made.id) }
    }
}

extension BookletMake: CollectionMaking {
    public var isBuilt: Bool { pdf != nil && solutionsPDF != nil }

    public func sketches(_ ctx: ActionContext) throws -> [ProblemCollectionFiles.Sketch] {
        let plan = try BookletPlan(self, ctx)
        return ProblemCollectionFiles.sketches(store: try ctx.store(course), file: plan.file, problems: plan.problems)
    }

    public func files(_ ctx: ActionContext, art: [UUID: ProblemCollectionFiles.Art]) throws -> ProblemCollectionFiles {
        try files(BookletPlan(self, ctx), ctx, art: art)
    }

    public func built(pdf: String, solutionsPDF: String) -> BookletMake {
        var made = self
        made.pdf = pdf
        made.solutionsPDF = solutionsPDF
        return made
    }

    public func overwriting() -> BookletMake {
        var made = self
        made.overwrite = true
        return made
    }
}

// 만들 문제집에 들어갈 것이다. PDF를 빌드할 때와 문제집을 적을 때 같은 문제를 같은 차례로 쓴다.
private struct BookletPlan {
    // 노트의 정리 묶음을 지금의 블록에 맞춘 문서다.
    let file: CourseFile
    // 증명 문제집만 노트의 정리를 문제로 쓴다. 문제풀이 문제집을 만든다고 정리 묶음을 쓰거나 지우지 않는다.
    let theorems: [NoteTheorem]?
    let problems: [UUID]
    let sources: [BookletSource]
    let edition: ProblemCollectionFiles.Edition

    init(_ make: BookletMake, _ ctx: ActionContext) throws {
        let file = try ctx.file(make.course)
        let store = try ctx.store(make.course)
        let settings = try ctx.settings()
        let entry = file.notes[try index(make.note, in: file.notes, .valueNote)]
        guard entry.kind == .unit else { throw ActionError.rule(String(localized: .errorBookletNotTopic(entry.title))) }
        theorems = make.kind == .proof ? try BookletDraft.theorems(of: entry, store: store, settings: settings) : nil
        var synced = file
        if let theorems { synced.syncTheorems(theorems, of: entry.id, by: ctx.device, at: ctx.now) }
        self.file = synced
        sources = BookletSource.allCases.filter { (make.sources.isEmpty ? BookletSource.defaults : make.sources).contains($0) }
        edition = ProblemCollectionFiles.Edition(note: entry.id, kind: make.kind)

        let study = CourseStudy(file: synced, cards: [], log: StudyLog(), settings: settings, calendar: ctx.calendar, now: ctx.now)
        let pick = BookletPick(note: entry.id, kind: make.kind, sources: Set(sources))
        let listed = pick.rows(in: study).map(\.id)
        // 고른 문제는 목록의 차례로 둔다. 목록에 없는 문제(다른 노트의 범위, 다른 종류, 끈 재료)는 받지 않는다.
        let wanted = Set(make.problems)
        guard wanted.isSubset(of: listed) else { throw ActionError.rule(String(localized: .errorBookletUnknownProblem)) }
        problems = wanted.isEmpty ? listed : listed.filter(wanted.contains)
        guard !problems.isEmpty else { throw ActionError.rule(String(localized: .errorBookletEmpty)) }
    }
}
