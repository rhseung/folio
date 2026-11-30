import FolioDomain
import FolioStorage
import Foundation

@Action(
    "problem collect", "고른 문제로 문제집과 풀이집 PDF를 Tectonic으로 만들어 Study에 둔다",
    discussion:
        "문제집은 문제마다 풀이 자리를 둔 PDF이고, 풀이집은 같은 문제 아래에 답과 풀이를 둔 PDF다. 그림은 problem figure로 다시 그린 그림을 넣고, 없으면 문제지 PDF에서 잘라 온다. 다시 그린 그림은 만들 때 PDF로 그려 넣고, 그릴 수 없는 곳에서는 그림이 든 문제집을 만들지 않고 알린다. 문제집의 문제와 머리는 영어로 찍는다. 정리의 풀이는 노트의 증명을 쓴 그대로 찍는다. 노트의 정리 묶음을 넣으면 정리마다 영어 글(problem english)과 그 노트의 영어 제목(booklet title)이 있어야 하고, 없으면 만들지 않고 알린다. 과목에 영어 이름이 없으면 과목 코드만 찍는다.",
    done: "'{course}'의 문제집과 풀이집을 만들었습니다", examples: [#"folio problem collect EC4207 --set "EC4207/Exercise 1""#],
    phrases: ["문제집 만들기", "문제집 PDF", "풀이집 만들기", "시험 대비 문제집", "필기로 풀 문제"],
    panel: true)
public struct ProblemCollectionBuild {
    /// 과목
    @Arg var course: Course.ID
    /// 넣을 묶음. 빼면 모든 묶음
    @CLIName("set") var sets: [ProblemSet.ID] = []
    /// 넣을 문제의 ID. 앱의 풀기 화면이 고른 문제를 넘긴다
    @Hidden var problems: [UUID] = []
    /// 앱이 빌드해 둔 문제집 PDF. 빌드 출력 폴더 밖의 파일은 받지 않는다. 빼면 직접 빌드한다
    @Hidden var pdf: String?
    /// 앱이 빌드해 둔 풀이집 PDF
    @Hidden var solutionsPDF: String?
    /// 같은 이름의 PDF가 Folio가 만든 것이 아니어도 바꾼다
    var overwrite = false

    public func run(_ ctx: ActionContext) throws {
        let store = try ctx.store(course)
        let file = try ctx.file(course)
        var files = try files(ctx, art: [:])
        // 앱이 빌드해 둔 PDF에는 앱이 그린 그림이 이미 들어 있다. 직접 빌드할 때는 여기서 그린다. 그리는 데 그림마다 시간이
        // 걸리므로, 어차피 만들지 않을 문제집은 그리기 전에 거절한다.
        if !isBuilt {
            try files.refuseUntranslated()
            let art = try ProblemCollectionFiles.art(ctx, store: store, file: file, problems: problems, sets: sets)
            if !art.isEmpty { files = try self.files(ctx, art: art) }
        }

        guard try files.place(ctx, course: course, store: store, file: file, pdf: pdf, solutionsPDF: solutionsPDF, overwrite: overwrite)
        else { return }
        try ctx.edit(course) { f in _ = try files.register(in: &f, store: store, ctx: ctx) }
    }
}

extension ProblemCollectionBuild: CollectionMaking {
    public var isBuilt: Bool { pdf != nil && solutionsPDF != nil }

    public func sketches(_ ctx: ActionContext) throws -> [ProblemCollectionFiles.Sketch] {
        ProblemCollectionFiles.sketches(store: try ctx.store(course), file: try ctx.file(course), problems: problems, sets: sets)
    }

    public func files(_ ctx: ActionContext, art: [UUID: ProblemCollectionFiles.Art]) throws -> ProblemCollectionFiles {
        let file = try ctx.file(course)
        for set in sets { _ = try index(set, in: file.problemSets, .valueProblemSet) }
        let files = ProblemCollectionFiles(
            store: try ctx.store(course), file: file, semester: try ctx.semester(of: file.course),
            author: try ctx.settings().study.coverName, problems: problems, sets: sets, art: art,
            halfLines: try ctx.settings().study.halfPageLines)
        guard files.collection.problemCount > 0 else { throw ActionError.rule(String(localized: .errorCollectionEmpty)) }
        return files
    }

    public func built(pdf: String, solutionsPDF: String) -> ProblemCollectionBuild {
        var made = self
        made.pdf = pdf
        made.solutionsPDF = solutionsPDF
        return made
    }

    public func overwriting() -> ProblemCollectionBuild {
        var made = self
        made.overwrite = true
        return made
    }
}
