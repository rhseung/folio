import CoreGraphics
import FolioAI
import FolioCore
import FolioDomain
import FolioFixtures
import FolioStorage
import Foundation
import ImageIO
import Testing
import UniformTypeIdentifiers

@testable import FolioActions

struct PanelToolsTests {
    let device = UUID()

    func tools(_ gist: URL, unlocked: Bool = true) -> PanelTools {
        PanelTools(gist: gist, device: device, gradesUnlocked: { unlocked })
    }

    func files(_ root: URL) throws -> [String: Data] {
        let fm = FileManager.default
        var out: [String: Data] = [:]
        for case let url as URL in fm.enumerator(at: root, includingPropertiesForKeys: [.isRegularFileKey]) ?? .init() {
            guard (try url.resourceValues(forKeys: [.isRegularFileKey])).isRegularFile == true else { continue }
            out[String(url.path.dropFirst(root.path.count))] = try Data(contentsOf: url)
        }
        return out
    }

    func text(_ output: ToolOutput) -> String {
        output.content.compactMap { if case .text(let t, _) = $0 { t } else { nil } }.joined(separator: "\n")
    }

    func apply(_ proposal: ActionProposal, to gist: URL) throws {
        let type = try #require(Actions.all.first { $0.command == proposal.command })
        try run(type, proposal.input, gist)
    }

    func run<A: Action>(_ type: A.Type, _ input: JSONValue, _ gist: URL) throws {
        let action = try JSONDecoder.folio.decode(A.self, from: JSONEncoder().encode(input))
        try action.run(ActionContext(gist: GISTStore(url: gist), device: device))
    }

    @Test func thePanelGetsTheSameToolsAsFolioMCPPropose() {
        let names = Set(tools(FileManager.default.temporaryDirectory).tools.map(\.name))
        for name in ["exam_add", "note_edit", "unit_show", "today", "assignment_list"] { #expect(names.contains(name), "\(name)") }
        let panel = Set(
            (Actions.all.filter { $0.spec.panel }.map { ToolCatalog.name($0.command) })
                + Queries.all.filter { $0.spec.panel }.map { ToolCatalog.name($0.spec.command) }
                + [ToolCatalog.searchTool, ToolCatalog.runTool])
        #expect(names == panel)
    }

    @Test func readsTakeNamesAndAnswerCompactJSON() throws {
        let gist = try Fixture.standard.copyToTemp()
        let out = tools(gist).call("exam_list", input: ["course": "EC4207"])
        #expect(!out.isError, "\(text(out))")
        #expect(text(out).hasPrefix("[") || text(out).hasPrefix("{"))
        #expect(!text(out).contains("null"))

        let missing = tools(gist).call("exam_list", input: ["course": "없는 과목"])
        #expect(missing.isError)
        let unknown = tools(gist).call("no_such_tool", input: [:])
        #expect(unknown.isError)
    }

    @Test func gradeReadsWaitForTheUnlock() throws {
        let gist = try Fixture.standard.copyToTemp()
        let grades = try #require(Queries.all.first { $0.spec.grades && $0.spec.panel })
        let locked = tools(gist, unlocked: false).call(ToolCatalog.name(grades.spec.command), input: ["course": "EC4207"])
        #expect(locked.isError)
    }

    @Test func writesOnlyProposeAndCarryTheirAction() throws {
        let (a, b) = (try Fixture.standard.copyToTemp(), try Fixture.standard.copyToTemp())
        let before = try files(a)
        let box = tools(a)
        let out = box.call("exam_add", input: ["course": "EC4207", "title": "제안 퀴즈", "location": "B동"])
        #expect(!out.isError, "\(text(out))")
        #expect(try files(a) == before)
        let proposal = try #require(box.proposals().first)
        #expect(proposal.command == "exam add" && proposal.id != nil)
        try apply(proposal, to: b)
        let ctx = ActionContext(gist: GISTStore(url: b), device: device)
        #expect(try ReadContext(ctx).courses().contains { $0.file.exams.contains { $0.title == "제안 퀴즈" } })
    }

    @Test func aNoteEditBuildsOnTheNoteProposedBeforeIt() throws {
        let (a, b) = (try Fixture.standard.copyToTemp(), try Fixture.standard.copyToTemp())
        let before = try files(a)
        let box = tools(a)
        let note = box.call("note_add", input: ["course": "EC4207", "title": "증명 모음", "body": "# 증명 모음\n\n첫 줄\n"])
        #expect(!note.isError, "\(text(note))")
        let edit = box.call(
            "note_edit",
            input: [
                "course": "EC4207", "note": "증명 모음", "replacements": .array([["old": "첫 줄", "new": "고친 줄"]]), "append": "덧붙인 줄",
            ])
        #expect(!edit.isError, "\(text(edit))")
        let made = box.proposals()
        #expect(made.count == 2 && made[0].after == nil && made[1].after == [0])

        let shown = box.call("note_show", input: ["course": "EC4207", "note": "증명 모음"])
        #expect(text(shown).contains("고친 줄") && text(shown).contains("덧붙인 줄"), "\(text(shown))")
        #expect(try files(a) == before)
        for p in made { try apply(p, to: b) }

        let fresh = tools(a).call("note_edit", input: ["course": "EC4207", "note": "증명 모음", "append": "또"])
        #expect(fresh.isError)
    }

    // 액션이 안에서 만드는 자료의 ID는 미리 실행과 적용에서 같아야 한다. 뒤의 제안이 미리 실행에서 본 그 ID로 자료를 가리킨다.
    @Test func aMaterialMadeInsideAProposalKeepsItsIDWhenApplied() throws {
        let (a, b) = (try Fixture.standard.copyToTemp(), try Fixture.standard.copyToTemp())
        let box = tools(a)
        let made = box.call("material_new", input: ["course": "EC4207", "folder": "Study", "name": "summary.tex"])
        #expect(!made.isError, "\(text(made))")
        func course(_ gist: URL) throws -> CourseStore {
            try #require(try GISTStore(url: gist).courseStores().first { $0.url.lastPathComponent.hasPrefix("EC4207") })
        }
        let staged = try course(try #require(box.stage.folder?.url))
        let id = try #require(try staged.load().model.materials.first { $0.path == "Study/summary.tex" }?.id)
        let write = box.call("material_write", input: ["course": "EC4207", "material": .string(id.uuidString), "text": "요약"])
        #expect(!write.isError, "\(text(write))")

        for p in box.proposals() { try NewID.seeded(by: p.id) { try apply(p, to: b) } }
        let applied = try course(b)
        #expect(try applied.load().model.materials.first { $0.path == "Study/summary.tex" }?.id == id)
        #expect(try String(contentsOf: applied.fileURL("Study/summary.tex"), encoding: .utf8) == "요약")
    }

    @Test func aRefusedProposalLeavesNothingToBuildOn() throws {
        let a = try Fixture.standard.copyToTemp()
        let box = tools(a)
        #expect(box.call("note_edit", input: ["course": "EC4207", "note": "없는 노트", "append": "x"]).isError)
        let listed = box.call("note_list", input: ["course": "EC4207"])
        #expect(!listed.isError && !text(listed).contains("proposed"), "\(text(listed))")
        #expect(box.proposals().isEmpty)
    }

    // MARK: Any action and reads made for the panel

    func graphTheory(_ gist: URL) throws -> CourseStore {
        try #require(try GISTStore(url: gist).courseStores().first { $0.url.lastPathComponent.hasPrefix("EC4207") })
    }

    @Test func actionSearchListsWhatTheFinderRanksAndActionRunCallsIt() throws {
        let gist = try Fixture.standard.copyToTemp()
        let box = PanelTools(
            gist: gist, device: device, gradesUnlocked: { true },
            finds: { _, specs, _ in
                ["no such", "exam add", "exam list"].filter { c in specs.contains { $0.command == c } }
            })
        let found = box.call(ToolCatalog.searchTool, input: ["query": "시험", "limit": .number(1e300)])
        #expect(!found.isError, "\(text(found))")
        let listed = try JSONDecoder().decode(JSONValue.self, from: Data(text(found).utf8))
        guard case .array(let hits) = listed else { Issue.record("not a list"); return }
        #expect(hits.map { $0["command"] } == [.string("exam add"), .string("exam list")])
        #expect(hits.allSatisfy { $0["inputSchema"] != nil })
        #expect(box.call(ToolCatalog.searchTool, input: ["query": " "]).isError)

        let read = box.call(ToolCatalog.runTool, input: ["action": "folio exam list", "input": ["course": "EC4207"]])
        #expect(!read.isError, "\(text(read))")
        let wrote = box.call(ToolCatalog.runTool, input: ["action": "exam_add", "input": ["course": "EC4207", "title": "Quiz 9"]])
        #expect(!wrote.isError, "\(text(wrote))")
        #expect(box.proposals().map(\.command) == ["exam add"])
        #expect(box.call(ToolCatalog.runTool, input: ["action": "no such"]).isError)
        #expect(box.call(ToolCatalog.runTool, input: ["action": "exam list", "input": "EC4207"]).isError)
    }

    @Test func theNoteFormatGuideComesAsPlainText() throws {
        let out = tools(try Fixture.standard.copyToTemp()).call("note_format", input: [:])
        #expect(!out.isError)
        #expect(!text(out).hasPrefix("\"") && text(out).contains("\n"))
    }

    @Test func searchReadsTheIndexTheAppGivesAndNotTheStagedCopy() throws {
        final class Asked: @unchecked Sendable {
            var requests: [(SearchRequest, URL)] = []
        }
        let asked = Asked()
        let gist = try Fixture.standard.copyToTemp()
        let box = PanelTools(
            gist: gist, device: device, gradesUnlocked: { true },
            configure: { ctx in
                let root = ctx.gist.url
                ctx.searches = { request in
                    asked.requests.append((request, root))
                    return []
                }
            })
        #expect(!box.call("exam_add", input: ["course": "EC4207", "title": "Quiz 9"]).isError)
        let out = box.call("search", input: ["words": "매칭", "course": ["EC4207"], "kind": ["note"]])
        #expect(!out.isError, "\(text(out))")
        let (request, root) = try #require(asked.requests.first)
        #expect(request.words == "매칭" && request.kinds == [.note] && request.courses?.count == 1 && request.limit == 60)
        #expect(root.standardizedFileURL == gist.standardizedFileURL)

        let nowhere = tools(gist).call("search", input: ["words": "매칭"])
        #expect(nowhere.isError)
    }

    @Test func aNotesPicturesComeAsImagesAfterTheirLabels() throws {
        let gist = try Fixture.standard.copyToTemp()
        let store = try graphTheory(gist)
        let ctx = try #require(
            CGContext(
                data: nil, width: 40, height: 20, bitsPerComponent: 8, bytesPerRow: 0, space: CGColorSpaceCreateDeviceRGB(),
                bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue))
        let png = NSMutableData()
        let dest = try #require(CGImageDestinationCreateWithData(png, UTType.png.identifier as CFString, 1, nil))
        CGImageDestinationAddImage(dest, try #require(ctx.makeImage()), nil)
        #expect(CGImageDestinationFinalize(dest))
        let path = try store.addNoteAsset(named: "board.png", data: png as Data)
        let note = try #require(try store.notes().first)
        try (try store.read(note) + "\n![칠판](\(path))\n").write(to: note.url, atomically: true, encoding: .utf8)

        let out = tools(gist).call(
            "note_images", input: ["course": "EC4207", "note": .string(try #require(store.coursePath(of: note.url)))])
        #expect(!out.isError, "\(text(out))")
        guard let at = out.content.firstIndex(where: { if case .image = $0 { true } else { false } }), at > 0,
            case .text(let label, _) = out.content[at - 1], case .image(_, let type, _) = out.content[at]
        else {
            Issue.record("no image"); return
        }
        #expect(label == "Notes/assets/board.png" && type == "image/jpeg")
        #expect(text(out).contains("\"image\":\"Notes/assets/board.png\""))
    }
}
