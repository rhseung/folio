import FolioAI
import FolioActions
import FolioDomain
import Foundation

// 문제집을 만들기 전에, 문제집에 찍을 글 가운데 아직 영어가 아닌 것을 Claude에게 옮기게 한다(#577). 고른 문제 가운데 영어 글이
// 없는 노트의 정리(이름, 진술, 증명)와, 문제집에 제목이 찍히는 노트의 제목이다. 옮긴 글은 액션으로 써서, 노트의 블록이나 이름을
// 고치지 않는 한 다음 문제집은 다시 묻지 않는다. 옮기지 못한 정리나 그 노트의 제목이 남으면 문제집을 만들지 않는다. 노트의 한국어
// 글이 PDF에 찍히기 때문이다. 정리가 없는 문제집은 제목을 옮기지 못해도 만든다. 그때는 표지에 노트의 제목을 빼고 찍는다.
@MainActor
struct CollectionTranslating {
    let workspace: Workspace
    let course: UUID
    // Claude가 연결되지 않았으면 nil이다.
    let client: ClaudeClient?

    // 한 번에 맡기는 정리 수다. 그림 다시 그리기(`ProblemArtDrawing.parallel`)와 같다.
    static let parallel = 4

    // 수는 옮기지 못한 정리 수다. 0이면 정리는 모두 옮겼고 정리가 든 노트의 제목만 남았다.
    enum Outcome: Equatable {
        case ready
        // 옮길 것이 있는데 Claude가 연결되지 않았다.
        case needsClaude(Int)
        // 맡겼지만 옮기지 못한 것이 남았다.
        case failed(Int)

        var refusal: String? {
            switch self {
            case .ready: nil
            case .needsClaude(0): String(localized: .solveCollectionEnglishTitleNeedsClaude)
            case .needsClaude(let count): String(localized: .solveCollectionEnglishNeedsClaude(count))
            case .failed(0): String(localized: .solveCollectionEnglishTitleFailed)
            case .failed(let count): String(localized: .solveCollectionEnglishFailed(count))
            }
        }
    }

    static func jobs(_ course: LoadedCourse, picked: [UUID]) -> [ProblemEnglish.Job] {
        ProblemEnglish.jobs(sets: course.file.problemSets, picked: Set(picked))
    }

    static func titles(_ course: LoadedCourse, picked: [UUID], cover: UUID?) -> [NoteEnglishTitle.Job] {
        NoteEnglishTitle.jobs(notes: course.file.notes, sets: course.file.problemSets, picked: Set(picked), cover: cover)
    }

    // `cover`는 정리 노트의 문제집이면 표지에 제목이 찍히는 그 노트다.
    func run(picked: [UUID], cover: UUID? = nil, progress: @escaping (_ done: Int, _ total: Int) -> Void) async -> Outcome {
        sync(picked)
        guard let loaded = workspace.course(course) else { return .ready }
        let jobs = Self.jobs(loaded, picked: picked)
        let titles = Self.titles(loaded, picked: picked, cover: cover)
        guard !jobs.isEmpty || !titles.isEmpty else { return .ready }
        guard let client else { return jobs.isEmpty && !titles.contains(where: \.required) ? .ready : .needsClaude(jobs.count) }
        let total = titles.count + jobs.count
        progress(0, total)
        var done = 0
        for title in titles {
            await translate(title, with: client, in: loaded)
            done += 1
            progress(done, total)
        }
        // 넷씩 묶어 함께 맡긴다. task group 대신 Task를 쓰는 까닭은 `ProblemArtDrawing.run`에 있다.
        for start in stride(from: 0, to: jobs.count, by: Self.parallel) {
            let tasks = jobs[start..<min(start + Self.parallel, jobs.count)].map { job in Task { await translate(job, with: client) } }
            for task in tasks {
                await task.value
                done += 1
                progress(done, total)
            }
        }
        // 옮겼는지는 쓴 뒤의 문서로 다시 센다. 빈 글과 풀이를 빼먹은 글, 한글이 남은 이름과 제목은 액션이 받지 않고, 옮기는 사이
        // 블록이 바뀐 정리는 예전 글을 옮긴 것이라 남는다.
        guard let after = workspace.course(course) else { return .failed(jobs.count) }
        let left = Self.jobs(after, picked: picked).count
        let untitled = Self.titles(after, picked: picked, cover: cover).contains(where: \.required)
        return left == 0 && !untitled ? .ready : .failed(left)
    }

    // 고른 정리가 든 묶음을 노트의 지금 블록에 먼저 맞춘다. 노트를 고친 뒤라면 문서의 묶음은 고치기 전의 블록이다. 그 글을
    // 옮기면 쓸 때 맞춘 블록과 해시가 달라 옮긴 글이 버려지고, Claude 호출만 쓰고 첫 빌드가 거절된다. 바뀐 것이 없으면 파일을
    // 건드리지 않으므로, 문제집 만들기(`BookletModel.make`)가 이미 맞춘 뒤에 다시 불러도 된다.
    private func sync(_ picked: [UUID]) {
        guard let loaded = workspace.course(course) else { return }
        let wanted = Set(picked)
        let notes = loaded.file.problemSets.filter { set in set.holdsEnglish && set.problems.contains { wanted.contains($0.id) } }
            .compactMap(\.noteId)
        for note in notes { _ = try? workspace.runThrowing(BookletTheorems(course: course, note: note)) }
    }

    private func translate(_ job: ProblemEnglish.Job, with client: ClaudeClient) async {
        guard let draft = try? await client.translateTheorem(job) else { return }
        _ = try? workspace.runThrowing(
            ProblemEnglishWrite(
                course: course, set: job.set, problem: job.id, name: draft.name, text: draft.text, solution: draft.solution,
                source: job.source))
    }

    private func translate(_ job: NoteEnglishTitle.Job, with client: ClaudeClient, in loaded: LoadedCourse) async {
        let name = [loaded.file.course.title, loaded.file.course.titleEn].filter { !$0.isEmpty }.joined(separator: " / ")
        guard let draft = try? await client.translateNoteTitle(job, course: name) else { return }
        _ = try? workspace.runThrowing(BookletTitle(course: course, note: job.id, title: draft.title, source: job.title))
    }
}
