import FolioAI
import FolioActions
import FolioCore
import FolioDomain
import FolioStorage
import Foundation
import Observation

// 정리 노트 하나의 증명 문제집이나 문제풀이 문제집이다(#577). 문제집이 아직 없으면 재료와 문제를 골라 만들고, 있으면 그 문제집의
// 페이지(`SolveSheetModel`)를 보인다. 계획의 증명과 문제풀이 칩이 이 화면을 연다.
@MainActor @Observable
final class BookletModel {
    struct SourceRow: Identifiable {
        var source: BookletSource
        var title: String
        var detail: String
        var count: String
        var isOn: Bool
        var id: BookletSource { source }
    }

    struct Row: Identifiable {
        var id: UUID
        var title: String
        // 재료와, 문제집에 찍힐 글의 첫 줄이다. 글은 LaTeX 본문이라 `StudyText`로 그린다. 노트의 정리는 옮긴 영어 글이고, 아직
        // 옮기지 않았으면 노트의 글이다.
        var detail: String
        var picked: Bool
        // 넣은 정리 가운데 만들 때 영어로 옮길 것이다.
        var translates: Bool
        // 묶음의 문제면 그 묶음과 문제다. 아직 묶음으로 쓰지 않은 노트의 정리에는 메뉴가 없다.
        var menu: (set: ProblemSet, problem: Problem)?
    }

    // 목록을 다시 셀 때를 정한다. 노트 파일과 풀이 기록, 과목 문서, 공부일 가운데 하나라도 바뀌면 다시 센다.
    private struct DraftKey: Equatable {
        var notes: Int
        var study: Int
        var file: CourseFile
        var today: LocalDate
    }

    // 같은 이름의 PDF가 Folio가 만든 것이 아니라서 묻는 중인 빌드다. 덮어쓰기를 누르면 이 PDF로 바꾼다.
    private struct Held {
        var problems: URL
        var solutions: URL
        var picked: [UUID]
    }

    let workspace: Workspace
    let courseId: UUID
    let noteId: UUID
    let kind: ProblemKind
    // 테스트는 가짜 프로바이더를 준다. 테스트 host는 이 Mac의 Claude에 닿지 않는다(`Workspace.claudeReady`).
    @ObservationIgnored var claudeStandIn: ClaudeClient?

    private var pick: BookletPick
    // 이미 만든 문제집의 문제를 다시 고르는 중이다.
    private(set) var editing = false
    private(set) var building = false
    private(set) var failure: String?
    // Claude에게 그림과 풀이를 맡긴 항목 수와 끝낸 수다. 맡기는 동안만 있다.
    private(set) var drawing: (done: Int, total: Int)?
    // Claude에게 영어로 옮기게 한 정리와 노트 제목의 수와 끝낸 수다. 맡기는 동안만 있다.
    private(set) var translating: (done: Int, total: Int)?
    private var held: Held?
    @ObservationIgnored private var drafted: (key: DraftKey, study: CourseStudy)?
    @ObservationIgnored private var page: (booklet: Booklet, model: SolveSheetModel)?

    init(workspace: Workspace, courseId: UUID, noteId: UUID, kind: ProblemKind) {
        self.workspace = workspace
        self.courseId = courseId
        self.noteId = noteId
        self.kind = kind
        pick = BookletPick(note: noteId, kind: kind)
    }

    var course: LoadedCourse? { workspace.course(courseId) }
    private var entry: NoteEntry? { course?.file.notes.first { $0.id == noteId } }
    var exists: Bool { entry != nil }
    var accent: CourseAccent { workspace.accent(courseId) }

    var title: String { String(localized: .bookletTitle(kind.stage.label)) }
    var subtitle: String { [course?.title, entry?.title].compactMap { $0 }.joined(separator: " · ") }

    var booklet: Booklet? { course?.file.booklet(note: noteId, kind: kind) }

    // 문제집의 페이지다. 문제집을 다시 만들면 문제가 바뀌므로 페이지도 새로 만든다. 채점은 기록에서 다시 읽는다.
    var sheet: SolveSheetModel? {
        guard !editing, let booklet else { return nil }
        if let page, page.booklet == booklet { return page.model }
        let model = SolveSheetModel(workspace: workspace, course: courseId, booklet: booklet)
        model.claudeStandIn = claudeStandIn
        page = (booklet, model)
        return model
    }

    // MARK: The list

    private var study: CourseStudy? {
        guard let course, let base = workspace.study(of: courseId) else { return nil }
        let key = DraftKey(notes: workspace.notesRevision, study: workspace.studyRevision, file: course.file, today: base.today)
        if let drafted, drafted.key == key { return drafted.study }
        guard let study = workspace.bookletStudy(of: courseId, note: noteId) else { return nil }
        drafted = (key, study)
        return study
    }

    var sources: [SourceRow] {
        guard let study else { return [] }
        return pick.sourceRows(in: study).map { row in
            SourceRow(
                source: row.source, title: row.source.label, detail: row.sets.joined(separator: ", "),
                count: String(localized: .problemsCount(row.count)), isOn: row.isOn)
        }
    }

    var rows: [Row] {
        guard let study else { return [] }
        let sets = Dictionary(study.file.problemSets.map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })
        let written = Set(course?.file.problemSets.map(\.id) ?? [])
        return pick.rows(in: study).map { row in
            let number = row.path.isEmpty ? row.record.problem.number : row.path.joined(separator: " › ")
            // 노트의 정리는 이름이 곧 제목이다("Theorem 1 Hall"). 묶음의 문제는 묶음과 번호로 부른다.
            let fromNote = row.record.source == .note
            let firstLine = row.text.split(whereSeparator: \.isNewline).first.map(String.init) ?? ""
            return Row(
                id: row.id, title: fromNote ? number : String(localized: .problemsNumbered(row.set, number)),
                detail: [row.source.label, firstLine].filter { !$0.isEmpty }.joined(separator: " · "), picked: row.picked,
                translates: row.picked && row.needsEnglish,
                menu: fromNote || !written.contains(row.record.setId) ? nil : sets[row.record.setId].map { ($0, row.record.problem) })
        }
    }

    func problemsNote(_ rows: [Row]) -> String { String(localized: .bookletProblemsNote(rows.count, rows.count(where: \.picked))) }

    // 꼬리 줄이다. 풀이는 풀이집에 실을 답이나 풀이가 있는 문제 수다. 없는 문제의 풀이는 만들 때 Claude가 쓴다.
    var footer: String {
        guard let study else { return "" }
        let picked = pick.rows(in: study).filter(\.picked).map(\.record.problem)
        return String(localized: .bookletFooter(picked.count, picked.count { $0.hasSolution || $0.hasKey }))
    }

    func toggle(_ source: BookletSource) { pick.toggle(source) }

    func toggle(_ row: Row) { pick.toggle(row.id) }

    private var picked: [UUID] { study.map { pick.picked(in: $0) } ?? [] }

    // MARK: Making

    var canMake: Bool { !building && !picked.isEmpty }

    var makeTitle: String {
        if let drawing { return String(localized: .solveCollectionDrawing(drawing.done, drawing.total)) }
        if let translating { return String(localized: .solveCollectionTranslating(translating.done, translating.total)) }
        return String(localized: building ? .solveCollectionBuilding : .bookletMake)
    }

    var asksToReplace: Bool { held != nil }

    var notice: String? {
        if let failure { return failure }
        return held == nil ? nil : String(localized: .solveCollectionReplaceDetail)
    }

    private var client: ClaudeClient? {
        if let claudeStandIn { return claudeStandIn }
        guard workspace.claudeReady, let course else { return nil }
        return workspace.claude(for: course)
    }

    // 있는 문제집의 문제를 다시 고른다. 그때 켠 재료와 넣은 문제에서 시작한다.
    func edit() {
        guard let booklet, let study else { return }
        pick = BookletPick(booklet, in: study)
        failure = nil
        held = nil
        editing = true
    }

    func cancelEdit() {
        editing = false
        held = nil
    }

    // 노트의 정리를 묶음으로 쓴 뒤, Claude가 있으면 그림을 다시 그리고 빠진 풀이를 쓴다. 그다음 넣은 정리와 노트의 제목을 영어로
    // 옮긴다. 풀이를 쓴 뒤에 옮겨야 새로 쓴 풀이까지 한 번에 옮긴다. 옮기지 못한 정리가 남으면 만들지 않고 이유를 보인다.
    // 사용자는 그 정리를 빼고 다시 만들 수 있다. 정리를 넣지 않았으면 제목을 옮기지 못해도 만들고, 표지에 노트의 제목을 빼고
    // 찍는다. Tectonic 컴파일은 몇 초가 걸려서 화면 밖에서 하고, 만든 PDF를 액션에 넘긴다.
    func make() async {
        let picked = picked
        guard !building, !picked.isEmpty, exists else { return }
        building = true
        failure = nil
        held = nil
        defer { building = false }

        if kind == .proof {
            do { _ = try workspace.runThrowing(BookletTheorems(course: courseId, note: noteId)) } catch {
                failure = "\(error)"
                return
            }
        }
        if let client, let loaded = course {
            let jobs = ProblemArtDrawing.jobs(loaded, picked: picked)
            if !jobs.isEmpty {
                drawing = (0, jobs.count)
                _ = await ProblemArtDrawing(workspace: workspace, course: courseId, client: client).run(jobs) { [weak self] done in
                    self?.drawing?.done = done
                }
                drawing = nil
            }
        }
        let english = await CollectionTranslating(workspace: workspace, course: courseId, client: client).run(
            picked: picked, cover: noteId
        ) { [weak self] done, total in self?.translating = (done, total) }
        translating = nil
        if let refusal = english.refusal {
            failure = [refusal, String(localized: .bookletEnglishDrop)].joined(separator: " ")
            return
        }

        guard let loaded = course else { return }
        let files = ProblemCollectionFiles(
            store: loaded.store, file: loaded.file,
            semester: workspace.transcript.semesters.first { $0.id == loaded.file.course.semesterId },
            author: workspace.settings.study.coverName, problems: picked, art: await ProblemArtDrawing.rendered(loaded, picked: picked),
            edition: ProblemCollectionFiles.Edition(note: noteId, kind: kind), halfLines: workspace.settings.study.halfPageLines)
        let (now, calendar) = (workspace.now, workspace.calendar)
        do {
            let built = try await Task.detached { try files.build(at: now, calendar: calendar) }.value
            place(Held(problems: built.problems, solutions: built.solutions, picked: picked), overwrite: false)
        } catch {
            failure = "\(error)"
        }
    }

    func replace() {
        guard let held else { return }
        self.held = nil
        place(held, overwrite: true)
    }

    private func place(_ built: Held, overwrite: Bool) {
        let sources = BookletSource.allCases.filter(pick.sources.contains)
        do {
            _ = try workspace.runThrowing(
                BookletMake(
                    course: courseId, note: noteId, kind: kind, sources: sources, problems: built.picked, pdf: built.problems.path,
                    solutionsPDF: built.solutions.path, overwrite: overwrite))
        } catch ActionError.conflict {
            held = built
            return
        } catch {
            failure = "\(error)"
            return
        }
        editing = false
    }
}
