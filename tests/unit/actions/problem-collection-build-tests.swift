import FolioActions
import FolioCore
import FolioDomain
import FolioFixtures
import FolioStorage
import Foundation
import Testing

struct ProblemCollectionBuildTests {
    static let course = ActionTests.graphTheory
    let device = UUID()
    let now = Date(timeIntervalSince1970: 1_790_000_000)
    let gist: GISTStore
    let set = UUID()

    init() throws {
        gist = GISTStore(url: try Fixture.standard.copyToTemp())
        try run(MaterialTrack(course: Self.course, assignments: false))
        try run(
            ProblemSetAdd(
                id: set, course: Self.course, title: "Exercise 1",
                problems: [Problem(number: "1", text: "Prove it."), Problem(number: "2", text: "Find $x$.", format: .short, answer: "3")]))
    }

    @discardableResult
    func run(_ action: some Action, dryRun: Bool = false) throws -> ActionContext {
        let ctx = ActionContext(gist: gist, device: device, now: now, dryRun: dryRun)
        try action.run(ctx)
        return ctx
    }

    var store: CourseStore { get throws { try ActionContext(gist: gist, device: device).store(Self.course) } }
    func file() throws -> CourseFile { try ActionContext(gist: gist, device: device).file(Self.course) }

    var files: ProblemCollectionFiles {
        get throws { ProblemCollectionFiles(store: try store, file: try file(), semester: nil, author: "") }
    }

    // 앱이 화면 밖에서 빌드해 둔 PDF다. 빌드 출력 폴더 밖의 파일은 액션이 받지 않는다.
    func built(_ text: String, of tex: URL) throws -> String {
        let folder = TexEngine.outputFolder(for: tex)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let url = folder.appending(path: "\(UUID().uuidString).pdf")
        try Data(text.utf8).write(to: url)
        return url.path
    }

    func build(_ tag: String, overwrite: Bool = false, problems: [UUID] = []) throws -> ActionContext {
        let f = try files
        return try run(
            ProblemCollectionBuild(
                course: Self.course, problems: problems, pdf: try built("%PDF \(tag)", of: f.problemsTeX),
                solutionsPDF: try built("%PDF \(tag) solutions", of: f.solutionsTeX), overwrite: overwrite))
    }

    @Test func bothPDFsGoToStudyAsMaterialsThatKnowTheyWereBuilt() throws {
        let f = try files
        #expect(f.problemsPath == "Study/EC4207-Practice-Problems.pdf" && f.solutionsPath == "Study/EC4207-Practice-Solutions.pdf")
        let ctx = try build("first")
        #expect(ctx.changes.prefix(2).map(\.kind) == [.added, .added])
        #expect(try store.readText(f.problemsPath) == "%PDF first")
        #expect(try store.readText(f.solutionsPath) == "%PDF first solutions")
        let materials = try file().materials
        let problems = try #require(materials.first { $0.path == f.problemsPath })
        let solutions = try #require(materials.first { $0.path == f.solutionsPath })
        #expect(problems.builtHash == problems.hash && solutions.builtHash == solutions.hash)
        #expect(solutions.solutionOf == problems.id)

        // 이 액션이 만든 PDF는 묻지 않고 바꾼다.
        try build("again")
        #expect(try store.readText(f.problemsPath) == "%PDF again")
    }

    // 같은 이름의 PDF가 손으로 만든 문제집이면 덮어쓰지 않는다.
    @Test func aCollectionMadeElsewhereIsNotOverwritten() throws {
        let f = try files
        try build("first")
        try store.writeText(f.problemsPath, text: "%PDF by hand")
        #expect(throws: ActionError.self) { try build("second") }
        #expect(try store.readText(f.problemsPath) == "%PDF by hand")
        try build("third", overwrite: true)
        #expect(try store.readText(f.problemsPath) == "%PDF third")
    }

    @Test func aDryRunWritesNothing() throws {
        let f = try files
        let ctx = try run(ProblemCollectionBuild(course: Self.course), dryRun: true)
        #expect(ctx.changes.map(\.kind) == [.added, .added])
        #expect(!FileManager.default.fileExists(atPath: try store.fileURL(f.problemsPath).path))
    }

    @Test func nothingPickedIsRefused() throws {
        #expect(throws: ActionError.self) { try build("none", problems: [UUID()]) }
    }

    // 빌드 출력 폴더 밖의 파일로 과목 PDF를 바꾸지 못한다.
    @Test func aPDFFromElsewhereIsRefused() throws {
        let elsewhere = FileManager.default.temporaryDirectory.appending(path: "\(UUID().uuidString).pdf")
        try Data("%PDF".utf8).write(to: elsewhere)
        #expect(throws: ActionError.self) {
            try run(ProblemCollectionBuild(course: Self.course, pdf: elsewhere.path, solutionsPDF: elsewhere.path))
        }
    }

    // 고른 문제만 넣는다. 표지의 이름은 설정에서 읽는다. 영어 이름이 없는 과목은 코드만 찍는다.
    @Test func theCollectionHoldsThePickedProblemsAndTheCoverName() throws {
        let picked = try #require(try file().problemSets.first { $0.id == set }?.problems.last)
        let f = ProblemCollectionFiles(store: try store, file: try file(), semester: nil, author: "Kim", problems: [picked.id])
        #expect(f.collection.problemCount == 1 && f.collection.author == "Kim")
        #expect(f.collection.course == "EC4207" && f.collection.label == nil && f.untitled.isEmpty)
        #expect(f.collection.problemsTeX.contains("\\prob[0.150]{Exercise 1 \\,--\\, Problem 2}{}"))
    }

    // 예전 문제와 손으로 넣은 문제에는 마크다운으로 적힌 글이 있다. 화면이 마크다운으로 그리는 글은 문제집도 LaTeX 본문으로
    // 옮겨 찍는다. 그대로 넣으면 TeX이 컴파일하지 못하거나 `%` 뒤의 글이 사라진다. LaTeX 본문으로 적힌 글은 그대로다.
    @Test func aProblemWrittenInMarkdownIsPrintedAsLaTeX() throws {
        let old = UUID()
        let stem = ProblemGroup(
            number: "2", text: "The FSMs are given.\n\n- t1: rdt_send(data): send pkt0\n- t2: rdt_rcv && (corrupt || isNAK): resend")
        try run(
            ProblemSetAdd(
                id: old, course: Self.course, title: "rdt",
                problems: [
                    Problem(
                        number: "2a", parent: "2", text: "Give the transitions for `pkt0`.", format: .choice,
                        options: ["t1 & t2", "$t_3$"],
                        answer: "t1 & t2", solution: "seq #가 같으면 duplicate입니다. 100% 다시 보냅니다."),
                    Problem(
                        number: "3", text: "Show that \\textbf{every} ACK carries a seq \\#.",
                        solution: "By \\emph{induction}, 100\\% of them."),
                    Problem(number: "4", text: "거짓인가?", format: .trueFalse, answer: Problem.trueFalseOptions[1]),
                ], groups: [stem]))
        let f = ProblemCollectionFiles(store: try store, file: try file(), semester: nil, author: "", sets: [old])
        let problems = f.collection.problemsTeX, solutions = f.collection.solutionsTeX
        #expect(
            problems.contains(
                "\\begin{itemize}\n\\item t1: rdt\\_send(data): send pkt0\n\\item t2: rdt\\_rcv \\&\\& (corrupt || isNAK): resend\n\\end{itemize}"
            ))
        #expect(problems.contains("Give the transitions for \\texttt{pkt0}.") && problems.contains("\\item t1 \\& t2\n\\item $t_3$"))
        #expect(solutions.contains("\\answer{t1 \\& t2}") && solutions.contains("seq \\#가 같으면 duplicate입니다. 100\\% 다시 보냅니다."))
        // LaTeX 본문으로 적힌 글은 다시 옮기지 않는다.
        #expect(
            problems.contains("Show that \\textbf{every} ACK carries a seq \\#.")
                && solutions.contains("By \\emph{induction}, 100\\% of them."))
        // 참·거짓의 답은 정해진 값이라 그대로 읽어 영어로 찍는다.
        #expect(solutions.contains("\\answer{False}"))
        // 묶음의 글은 바뀌지 않는다. 찍을 때만 옮긴다.
        #expect(try file().problemSets.first { $0.id == old }?.groups.first?.text == stem.text)
    }

    // 마크다운으로 적힌 풀이에서 줄을 나눠 쓴 자리는 문제집에서도 줄바꿈이고, 범위의 물결표는 한 문단에 둘이 있어도 남는다.
    @Test func aMarkdownSolutionsLineEndsAndTildeRangesArePrinted() throws {
        let set = UUID()
        try run(
            ProblemSetAdd(
                id: set, course: Self.course, title: "subnets",
                problems: [
                    Problem(
                        number: "1", text: "Which interface?",
                        solution: "200.23.16.0/21은 200.23.16.0~200.23.23.255입니다.\n(a) 0 (22가 16~23 안).\n(b) 2 (30이 24~31 안).")
                ]))
        let f = ProblemCollectionFiles(store: try store, file: try file(), semester: nil, author: "", sets: [set])
        let line = #"200.23.16.0\textasciitilde{}200.23.23.255입니다. \\{}"#
        #expect(
            f.collection.solutionsTeX.contains(
                line + "\n(a) 0 (22가 16\\textasciitilde{}23 안). \\\\{}\n(b) 2 (30이 24\\textasciitilde{}31 안).")
        )
    }
}
