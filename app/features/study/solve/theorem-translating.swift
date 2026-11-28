import FolioAI
import FolioActions
import FolioDomain
import Foundation

// 문제집을 만들기 전에, 고른 문제 가운데 아직 영어 글이 없는 노트의 정리를 Claude에게 옮기게 한다(#577). 옮긴 글은 액션으로
// 문제에 써서, 노트의 블록을 고치지 않는 한 다음 문제집은 다시 묻지 않는다. 옮기지 못한 정리가 남으면 문제집을 만들지 않는다.
// 노트의 한국어 글이 PDF에 찍히기 때문이다.
@MainActor
struct TheoremTranslating {
    let workspace: Workspace
    let course: UUID
    // Claude가 연결되지 않았으면 nil이다.
    let client: ClaudeClient?

    // 한 번에 맡기는 정리 수다. 그림 다시 그리기(`ProblemArtDrawing.parallel`)와 같다.
    static let parallel = 4

    enum Outcome: Equatable {
        case ready
        // 옮길 정리가 있는데 Claude가 연결되지 않았다.
        case needsClaude(Int)
        // 맡겼지만 옮기지 못한 정리가 남았다.
        case failed(Int)

        var refusal: String? {
            switch self {
            case .ready: nil
            case .needsClaude(let count): String(localized: .solveCollectionEnglishNeedsClaude(count))
            case .failed(let count): String(localized: .solveCollectionEnglishFailed(count))
            }
        }
    }

    static func jobs(_ course: LoadedCourse, picked: [UUID]) -> [ProblemEnglish.Job] {
        ProblemEnglish.jobs(sets: course.file.problemSets, picked: Set(picked))
    }

    func run(picked: [UUID], progress: @escaping (_ done: Int, _ total: Int) -> Void) async -> Outcome {
        sync(picked)
        guard let loaded = workspace.course(course) else { return .ready }
        let jobs = Self.jobs(loaded, picked: picked)
        guard !jobs.isEmpty else { return .ready }
        guard let client else { return .needsClaude(jobs.count) }
        progress(0, jobs.count)
        var done = 0
        // 넷씩 묶어 함께 맡긴다. task group 대신 Task를 쓰는 까닭은 `ProblemArtDrawing.run`에 있다.
        for start in stride(from: 0, to: jobs.count, by: Self.parallel) {
            let tasks = jobs[start..<min(start + Self.parallel, jobs.count)].map { job in Task { await translate(job, with: client) } }
            for task in tasks {
                await task.value
                done += 1
                progress(done, jobs.count)
            }
        }
        // 옮겼는지는 쓴 뒤의 문서로 다시 센다. 빈 글과 풀이를 빼먹은 글은 액션이 받지 않고, 옮기는 사이 블록이 바뀐 정리는
        // 예전 글을 옮긴 것이라 남는다.
        let left = workspace.course(course).map { Self.jobs($0, picked: picked).count } ?? jobs.count
        return left == 0 ? .ready : .failed(left)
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
                course: course, set: job.set, problem: job.id, text: draft.text, solution: draft.solution, source: job.source))
    }
}
