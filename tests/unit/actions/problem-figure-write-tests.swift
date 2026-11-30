import FolioActions
import FolioCore
import FolioDomain
import FolioFixtures
import FolioStorage
import Foundation
import Testing

struct ProblemFigureWriteTests {
    static let course = ActionTests.graphTheory
    static let svg =
        #"<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 40 20"><line class="s-ink" x1="2" y1="10" x2="38" y2="10"/></svg>"#
    let device = UUID()
    let now = Date(timeIntervalSince1970: 1_790_000_000)
    let gist: GISTStore
    let set = UUID()
    let stem = UUID()

    init() throws {
        gist = GISTStore(url: try Fixture.standard.copyToTemp())
        try run(
            ProblemSetAdd(
                id: set, course: Self.course, title: "Midterm",
                problems: [Problem(number: "1", text: "Is it planar?"), Problem(number: "2a", parent: "2", text: "Decide.")],
                groups: [ProblemGroup(id: stem, number: "2", text: "Let $G$ be the graph below.")]))
    }

    @discardableResult
    func run(_ action: some Action, dryRun: Bool = false) throws -> ActionContext {
        let ctx = ActionContext(gist: gist, device: device, now: now, dryRun: dryRun)
        try action.run(ctx)
        return ctx
    }

    var store: CourseStore { get throws { try ActionContext(gist: gist, device: device).store(Self.course) } }
    func problem(_ number: String) throws -> UUID {
        try #require(
            try ActionContext(gist: gist, device: device).file(Self.course).problemSets.first?.problems.first { $0.number == number }?.id)
    }

    // 그림은 쓸 때 노트 그림처럼 마무리한다. 문제와 지문 모두 번호로 가리킨다.
    @Test func figuresAreFinishedAndKeptPerProblemOrStem() throws {
        let ctx = try run(ProblemFigureWrite(course: Self.course, set: set, number: "2", figure: Self.svg))
        #expect(ctx.changes.map(\.kind) == [.added])
        try run(ProblemFigureWrite(course: Self.course, set: set, number: "2a", solutionFigure: Self.svg))
        let art = try store.problemArt()
        let finished = try NoteFigureFinish.finish(Self.svg).svg
        #expect(art[stem]?.model.figure == finished && art[stem]?.model.solutionFigure == nil)
        #expect(art[try problem("2a")]?.model.solutionFigure == finished)

        // 다시 쓰면 바꾼다. 둘 다 빼면 그릴 것이 없다고 남겨 문제집이 다시 묻지 않는다.
        let again = try run(ProblemFigureWrite(course: Self.course, set: set, number: "2"))
        #expect(again.changes.map(\.kind) == [.changed])
        #expect(try store.problemArt()[stem].map { $0.model.figure == nil && $0.model.solutionFigure == nil } == true)
    }

    // 지문의 글을 바꿔도 지문의 ID는 그대로라서, 그 지문에 다시 그린 그림이 남는다. 파일의 지문에는 ID가 없다.
    @Test func savingAStemByItsNumberKeepsItsIdAndFigure() throws {
        try run(ProblemFigureWrite(course: Self.course, set: set, number: "2", figure: Self.svg))
        try run(
            ProblemSave(
                course: Self.course, set: set, problems: [],
                groups: [ProblemGroup(number: "2", text: "The FSM is given below."), ProblemGroup(number: "3", text: "A new stem.")]))
        let saved = try #require(try ActionContext(gist: gist, device: device).file(Self.course).problemSets.first)
        #expect(saved.groups.map(\.number) == ["2", "3"] && saved.groups.first?.id == stem)
        #expect(saved.groups.first?.text == "The FSM is given below." && saved.problems.count == 2)
        #expect(try store.problemArt()[stem]?.model.figure != nil)
    }

    // 두 지문의 번호를 맞바꾸는 파일이다. 번호로 먼저 찾으면 첫 줄이 "2"를 쓰던 지문을 덮어 두 지문이 같은 번호가 된다.
    @Test func aStemWithAnIdIsFoundByItsIdBeforeItsNumber() throws {
        let other = UUID()
        try run(ProblemSave(course: Self.course, set: set, problems: [], groups: [ProblemGroup(id: other, number: "3", text: "Three.")]))
        try run(
            ProblemSave(
                course: Self.course, set: set, problems: [],
                groups: [ProblemGroup(id: other, number: "2", text: "Was three."), ProblemGroup(id: stem, number: "3", text: "Was two.")]))
        let saved = try #require(try ActionContext(gist: gist, device: device).file(Self.course).problemSets.first)
        #expect(saved.groups.map(\.id) == [stem, other] && saved.groups.map(\.number) == ["3", "2"])
        #expect(saved.groups.map(\.text) == ["Was two.", "Was three."])
    }

    @Test func aFigureThatFailsTheCheckOrAnUnknownNumberIsRefused() throws {
        let script = #"<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 10 10"><script>alert(1)</script></svg>"#
        #expect(throws: ActionError.self) { try run(ProblemFigureWrite(course: Self.course, set: set, number: "1", figure: script)) }
        #expect(throws: ActionError.self) { try run(ProblemFigureWrite(course: Self.course, set: set, number: "9", figure: Self.svg)) }
        #expect(try store.problemArt().isEmpty)
    }

    // 그린 PDF를 넘긴 항목만 다시 그린 그림으로 넣고, 그 PDF를 빌드 폴더에 둔다.
    @Test func theCollectionUsesOnlyTheRenderedArt() throws {
        let file = try ActionContext(gist: gist, device: device).file(Self.course)
        let one = try problem("1")
        let files = ProblemCollectionFiles(
            store: try store, file: file, semester: nil, author: "", sets: [set],
            art: [one: .init(figure: Data("%PDF art".utf8)), stem: .init()])
        #expect(files.collection.art.keys.sorted() == [one] && files.collection.art[one]?.figure == "art-\(one.uuidString).pdf")
        #expect(files.collection.problemsTeX.contains("\\artfigure{art-\(one.uuidString).pdf}"))
    }

    // 문제집을 직접 빌드하는 액션은 고른 문제와 그 지문의 다시 그린 그림을 `drawsFigure`로 그린다. 고르지 않은 문제의 그림은
    // 그리지 않는다. 그리면 문제집마다 과목의 그림을 모두 그리게 된다.
    @Test func aCollectionDrawsTheArtOfItsProblemsAndTheirStems() throws {
        try run(ProblemFigureWrite(course: Self.course, set: set, number: "1", figure: Self.svg))
        try run(ProblemFigureWrite(course: Self.course, set: set, number: "2", figure: Self.svg))
        try run(ProblemFigureWrite(course: Self.course, set: set, number: "2a", solutionFigure: Self.svg))
        let file = try ActionContext(gist: gist, device: device).file(Self.course)
        let part = try problem("2a")
        let ctx = ActionContext(gist: gist, device: device, now: now)
        var drawn = 0
        ctx.drawsFigure = { _ in
            drawn += 1
            return Data("%PDF art".utf8)
        }
        let art = try ProblemCollectionFiles.art(ctx, store: store, file: file, problems: [part])
        #expect(drawn == 2 && Set(art.keys) == [stem, part])
        #expect(art[stem]?.figure != nil && art[part]?.solution != nil && art[part]?.figure == nil)
        // 문제를 고르지 않으면 묶음의 모든 문제다.
        #expect(try ProblemCollectionFiles.art(ctx, store: store, file: file, sets: [set]).count == 3)
        #expect(ctx.notes.isEmpty)

        // 하나씩 그리지 못한 그림은 빼고 어느 문제인지 남긴다. 그 문제는 문제지에서 자른 그림으로 찍힌다.
        ctx.drawsFigure = { _ in nil }
        #expect(try ProblemCollectionFiles.art(ctx, store: store, file: file, problems: [part]).isEmpty)
        #expect(ctx.notes.count == 1 && ctx.notes[0].contains("2개") && ctx.notes[0].contains("Midterm 2, Midterm 2a"), "\(ctx.notes)")
    }

    // 그릴 수 없는 곳에서 직접 빌드하면 다시 그린 그림이 빠진 문제집이 성공으로 보인다. 그래서 만들지 않고 알린다.
    @Test func aCollectionWithArtIsNotBuiltWhereItCannotBeDrawn() throws {
        try run(ProblemFigureWrite(course: Self.course, set: set, number: "1", figure: Self.svg))
        for dryRun in [true, false] {
            do {
                try run(ProblemCollectionBuild(course: Self.course, sets: [set]), dryRun: dryRun)
                Issue.record("built without its figure")
            } catch ActionError.rule(let reason) {
                #expect(reason.contains("그림이 1개") && reason.contains("그릴 수 없어서"), "\(reason)")
            }
        }
        #expect(try !FileManager.default.fileExists(atPath: store.fileURL("Study/EC4207-Practice-Problems.pdf").path))
    }
}
