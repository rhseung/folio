import ArgumentParser
import FolioActions
import FolioDomain
import FolioFixtures
import FolioStorage
import Foundation
import Testing

@testable import FolioCLI

struct HelpExampleTests {
    let h = Harness()

    static let world: [[String]] = [
        ["session", "add", "EC4207", "--date", "2026-09-08 10:30"],
        ["session", "add", "EC4207", "--date", "2026-10-06 10:30"],
        ["session", "add", "EC4207", "--date", "2026-10-26 10:30"],
        ["session", "add", "EC4207", "--date", "2026-10-28 10:30"],
        ["session", "add", "EC4207", "--date", "2026-10-30 10:30"],
        ["unit", "add", "EC4207", "그래프"],
        ["unit", "add", "EC4207", "트리"],
        ["unit", "add", "EC4207", "스패닝 트리", "--parent", "트리"],
        ["unit", "add", "EC4207", "매칭"],
        ["unit", "add", "EC4207", "이분 그래프"],
        ["component", "add", "EC4207", "과제", "--weight", "30"],
        ["component", "add", "EC4207", "퀴즈", "--weight", "20"],
        ["component", "add", "EC4207", "중간고사", "--weight", "50"],
        ["exam", "add", "EC4207", "중간고사", "--start", "2026-10-22 10:00"],
        ["exam", "add", "EC4207", "Quiz1", "--start", "2026-09-30 10:00"],
        ["assignment", "add", "EC4207", "HW3", "--due", "2026-11-04 23:59"],
        ["score", "add", "EC4207", "--component", "과제", "--title", "HW1", "--score", "9", "--max", "10"],
        ["problem-set", "add", "EC4207", "Exercise 1", "1", "2", "3a"],
        ["material", "track", "EC4207"],
        ["note", "add", "EC4207", "매칭 정리", "--kind", "topic", "--unit", "매칭"],
        ["problem-set", "link", "EC4207/Exercise 1", "1", "매칭"],
        ["note", "add", "EC4207", "시험 메모"],
        ["note", "add", "EC4207", "10-26(월) 정리", "--kind", "review", "--session", "10-26"],
        ["exam", "plan", "add", "EC4207/중간고사", "--day", "2026-10-18", "트리 단원 복습"],
        ["exam", "add", "EC4207", "기말고사", "--start", "2026-12-14 09:00"],
        ["exam", "plan", "add", "EC4207/기말고사", "--day", "2026-12-03", "교재 3장 다시 읽기"],
        ["unit", "add", "EC4321", "기구학"],
        ["unit", "add", "EC4207", "정리 노트 단원"],
        ["note", "add", "EC4207", "기말 01 Hall의 정리", "--kind", "topic", "--unit", "정리 노트 단원"],
        ["note", "add", "EC4207", "기말 02 증가 경로", "--kind", "topic", "--unit", "정리 노트 단원"],
        ["note", "add", "EC4207", "기말 03 트리", "--kind", "topic", "--unit", "정리 노트 단원"],
        ["note", "add", "EC4207", "기말 04 채색", "--kind", "topic", "--unit", "정리 노트 단원"],
        ["exam", "scope", "EC4207/기말고사", "--unit", "정리 노트 단원"],
        ["exam", "plan", "make", "EC4207/기말고사"],
        ["exam", "plan", "join", "EC4207/기말고사", "기말 03 트리 문제풀이", "기말 04 채색 문제풀이"],
        ["exam", "plan", "rm", "EC4207/기말고사", "기말 02 증가 경로 정독", "--yes"],
    ]

    func prepare(_ gist: URL) throws {
        let ec = CourseCode(device: h.device, at: h.now, prefix: "EC"), gs = CourseCode(device: h.device, at: h.now, prefix: "GS")
        let grades = [("A+", 4.5), ("A0", 4.0), ("B0", 3.0), ("F", 0)].map {
            LetterGrade(device: h.device, at: h.now, symbol: $0.0, points: $0.1, countsInGpa: true, countsInCredits: true)
        }
        let catalog = Catalog(
            codes: [ec, gs], letterGrades: grades,
            people: [Person(device: h.device, at: h.now, name: "김교수")])
        try h.direct(CatalogSet(catalog: catalog), gist: gist)

        try h.direct(
            ScholarshipAdd(name: "국가우수장학금(이공계)", minGPA: 3.5, minPercentile: 87, minCredits: 12, maxFailures: 2), gist: gist)

        try Harness.unfile(
            Course(
                device: h.device, at: h.now, semesterId: UUID(uuidString: "5E4F1A00-0000-4000-8000-000000000003")!,
                title: "콜로퀴움", codes: [gs.id], number: "9331-01", credits: 1, gradingMode: .passFail), gist: gist)
        try h.direct(
            CourseRename(course: Harness.graphTheory, title: .set("그래프 이론"), codes: .set([ec.id]), number: .set("4207-01")), gist: gist)
        let folder = gist.appending(path: "2026-3/EC4207 그래프 이론")
        try "외부에서 쓴 노트\n".write(to: folder.appending(path: "Notes/외부.md"), atomically: true, encoding: .utf8)
        try FileManager.default.copyItem(
            at: folder.appending(path: "Lectures/05_Matchings.pdf"), to: folder.appending(path: "Lectures/05_Matchings v2.pdf"))

        try SampleLecture.write(to: folder.appending(path: "Lectures/06_Hall.pdf"))

        // 백업은 기본 ~/Backups가 아니라 사본 옆에 둔다.
        let backups = gist.deletingLastPathComponent().appending(path: "backups")
        var settings = try GISTStore(url: gist).loadSettings().model
        settings.backup.folder = backups.path
        try h.direct(SettingsSet(settings: settings), gist: gist)
        try FileManager.default.createDirectory(at: backups, withIntermediateDirectories: true)
        try h.direct(BackupCreate(), gist: gist)
        try FileManager.default.moveItem(at: backups.appending(path: "Folio-2026-10-28"), to: backups.appending(path: "Folio-2026-10-27"))
        for line in Self.world { #expect(h.cli(line, gist: gist).code == 0, "\(line): \(h.cli(line + ["--dry-run"], gist: gist).err)") }
        let matching = try #require(try h.file(GISTStore(url: gist)).units.first { $0.title == "매칭" })
        let card = StudyCard(device: h.device, at: h.now, unitId: matching.id, front: "최대 매칭의 정의", back: "크기가 가장 큰 매칭")
        let claim = StudyCard(
            device: h.device, at: h.now, unitId: matching.id, kind: .trueFalse, front: "모든 정규 이분 그래프에는 완전 매칭이 있다",
            back: "Hall의 조건을 만족한다.", answer: true)
        let choice = StudyCard(
            device: h.device, at: h.now, unitId: matching.id, kind: .choice, front: "완전 매칭이 있을 조건", back: "Hall의 정리다.",
            options: ["Tutte의 조건", "Hall의 조건", "König의 조건"], correct: 1)
        try h.direct(CardSave(course: Harness.graphTheory, cards: [card, claim, choice], movedFrom: nil), gist: gist)
        // 답을 되돌리는 예시가 되돌릴, 오늘 넘긴 답이다.
        try h.direct(CardFlip(course: Harness.graphTheory, unit: matching.id, card: card.id, known: false), gist: gist)
        try h.direct(CardFlip(course: Harness.graphTheory, unit: matching.id, card: claim.id, answer: true), gist: gist)

        let ctx = ActionContext(gist: GISTStore(url: gist), device: h.device, now: h.now)
        let file = try ctx.file(Harness.graphTheory)
        // 문제 제안을 받고 버리는 예시가 쓸 초안이다.
        let midterm = try #require(file.materials.first { $0.path == "Inherited/소순범/2024 Midterm.pdf" })
        try h.direct(
            ProblemSetPropose(course: Harness.graphTheory, material: midterm.id, problems: [Problem(number: "1", text: "Hall의 정리를 쓰시오.")]),
            gist: gist)
        let session = try #require(file.sessions(matching: "10-26", calendar: ctx.calendar).first)
        let recording = Recording(device: h.device, at: h.now, sessionId: session.id, file: "Recordings/10-26(월).m4a", duration: 4500)
        try ctx.edit(Harness.graphTheory) { $0.recordings.append(recording) }
        let store = try ctx.store(Harness.graphTheory)
        try FileManager.default.createDirectory(at: store.recordingsURL, withIntermediateDirectories: true)
        try store.saveTranscript(
            LectureTranscript(locale: "ko-KR", lines: [.init(start: 610, end: 620, text: "Hall의 정리를 증명한다")]), of: recording)
    }

    static func examples(_ type: ParsableCommand.Type = Folio.self) -> [String] {
        let config = type.configuration
        let text = config.discussion + (ObjectIdentifier(type) == ObjectIdentifier(Folio.self) ? "\n" + Folio.footer : "")
        let own = text.split(separator: "\n").map { $0.trimmingCharacters(in: .whitespaces) }.filter(runnable)
            .map { $0.replacing(/\s{2,}\S.*$/, with: "") }
        return own + (config.subcommands + config.groupedSubcommands.flatMap(\.subcommands)).flatMap { examples($0) }
    }

    static func runnable(_ line: String) -> Bool {
        line.hasPrefix("folio ") && !line.contains("|") && !line.contains(">") && !line.contains("<") && !line.contains("~/")
            && !line.contains("--file")
            && !line.contains("--out") && line.firstMatch(of: /[0-9A-F]{8}-[0-9A-F]{4}-/) == nil
    }

    static func words(_ line: String) -> [String] {
        var out: [String] = [], cur = "", quote: Character?
        for c in line {
            if let q = quote {
                if c == q { quote = nil } else { cur.append(c) }
            } else if c == "\"" || c == "'" {
                quote = c
            } else if c == " " {
                if !cur.isEmpty { out.append(cur); cur = "" }
            } else {
                cur.append(c)
            }
        }
        if !cur.isEmpty { out.append(cur) }
        return out
    }

    @Test func examplesRun() throws {
        try run(Self.examples())
    }

    @Test func skillExamplesRun() throws {
        var dir = URL(filePath: #filePath).deletingLastPathComponent()
        while !FileManager.default.fileExists(atPath: dir.appending(path: ".claude/skills/folio/SKILL.md").path) {
            dir.deleteLastPathComponent()
        }
        let text = try String(contentsOf: dir.appending(path: ".claude/skills/folio/SKILL.md"), encoding: .utf8)
        let examples = text.split(separator: "\n").map { $0.trimmingCharacters(in: .whitespaces) }.filter { $0.hasPrefix("folio ") }
        #expect(examples.count > 10)
        try run(examples)
    }

    func run(_ examples: [String]) throws {
        let gist = try Harness.fixtureCopy()
        try prepare(gist)
        var failed: [String] = []
        for example in examples {
            var args = Array(Self.words(example).dropFirst())
            if !args.contains("--dry-run") { args.append("--dry-run") }
            let r = h.cli(args, gist: gist)
            if r.code != 0 { failed.append("\(example) → \(r.code) \(r.err.split(separator: "\n").first ?? "")") }
        }
        for f in failed { Issue.record(Comment(rawValue: "EXAMPLE " + f)) }
    }
}
