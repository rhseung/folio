import FolioCore
import FolioDomain
import Foundation
import PropertyBased
import Testing

// 문제집에 찍는 글자는 모두 영어다(#577). 노트의 정리에서 온 증명 문제는 옮긴 영어 이름과 글로 찍고, 옮기지 못한 정리가 든
// 문제집은 만들지 않는다.
struct ProblemEnglishTests {
    static let statement = "Hall의 조건이면 $X$를 포화하는 매칭이 있다."
    static let proof = "$|X|$에 대한 귀납법으로 보인다."
    // 노트에 쓴 정리의 이름이다. 제목이 한국어이고 출처가 붙어 있다.
    static let hall = "Theorem 1 Hall의 정리 (교재 3.1.11)"

    let theorems = [
        NoteTheorem(name: hall, statement: statement, proof: proof),
        NoteTheorem(name: "Corollary 1", statement: "정규 이분 그래프에는 완전 매칭이 있다."),
    ]

    struct Made {
        var course: PlanCourse
        var file: CourseFile
        var note: UUID
        var homework: ProblemSet
        var set: ProblemSet { file.theoremSet(of: note) ?? ProblemSet(device: course.device, at: course.made, title: "") }
        var ids: Set<UUID> { Set(file.problemSets.flatMap(\.problems).map(\.id)) }
        var entry: NoteEntry? { file.notes.first { $0.id == note } }
    }

    func made(_ list: [NoteTheorem]? = nil) -> Made {
        var course = PlanCourse()
        let note = course.noteId("기말 02 Hall의 정리")
        let homework = ProblemSet(
            device: course.device, at: course.made, title: "HW06", source: .assignment,
            problems: [Problem(number: "2", text: "Prove that $G$ has a perfect matching.", unitIds: [course.hall.id])])
        course.sets = [homework]
        var file = course.file
        file.syncTheorems(list ?? theorems, of: note, by: course.device, at: course.made)
        return Made(course: course, file: file, note: note, homework: homework)
    }

    func translate(_ m: inout Made, _ block: String, as name: String, _ text: String, _ solution: String? = nil) throws {
        try m.file.update(\.problemSets, NoteTheorem.setID(note: m.note)) { set in
            let i = try #require(set.problems.firstIndex { $0.number == block })
            set.problems[i].english = try #require(set.problems[i].english(name: name, text: text, solution: solution))
        }
    }

    func translateHall(_ m: inout Made) throws {
        try translate(
            &m, Self.hall, as: "Theorem 1 Hall's Theorem", "If Hall's condition holds, some matching saturates $X$.",
            "By induction on $|X|$.")
    }

    func title(_ m: inout Made, _ english: String, of note: UUID? = nil) throws {
        try m.file.update(\.notes, note ?? m.note) { $0.englishTitle = try #require($0.englishTitle(english)) }
    }

    func jobs(_ m: Made, picked: Set<UUID>? = nil) -> [String] {
        ProblemEnglish.jobs(sets: m.file.problemSets, picked: picked ?? m.ids).map(\.number)
    }

    func titles(_ m: Made, picked: Set<UUID>? = nil, cover: UUID? = nil) -> [NoteEnglishTitle.Job] {
        NoteEnglishTitle.jobs(notes: m.file.notes, sets: m.file.problemSets, picked: picked ?? m.ids, cover: cover)
    }

    @Test func onlyTheNotesTheoremsAreTranslated() throws {
        var m = made()
        // 과제에서 뽑은 문제는 뽑을 때 영어로 써서 옮기지 않는다. 고르지 않은 정리도 옮기지 않는다.
        #expect(jobs(m) == [Self.hall, "Corollary 1"])
        #expect(jobs(m, picked: [m.set.problems[1].id, m.homework.problems[0].id]) == ["Corollary 1"])
        #expect(jobs(m, picked: [m.homework.problems[0].id]).isEmpty)
        let job = try #require(ProblemEnglish.jobs(sets: m.file.problemSets, picked: m.ids).first)
        #expect(job.id == m.set.problems[0].id && job.set == m.set.id && job.text == Self.statement && job.solution == Self.proof)
        // 영어 이름은 노트에 쓴 이름에서 옮기므로 그 이름을 그대로 든다.
        #expect(job.number == Self.hall && job.source == m.set.problems[0].englishSource)
        #expect(ProblemEnglish.jobs(sets: m.file.problemSets, picked: m.ids)[1].solution == nil)

        try translateHall(&m)
        #expect(jobs(m) == ["Corollary 1"])
        try translate(&m, "Corollary 1", as: "Corollary 1", "Every regular bipartite graph has a perfect matching.")
        #expect(jobs(m).isEmpty && m.file.violations.isEmpty)
    }

    @Test func theBookletPrintsTheEnglishAndKeepsTheNotesTextOnTheProblem() throws {
        var m = made()
        try translateHall(&m)
        try title(&m, "Final 02 Hall's Theorem")
        let theorem = m.set.problems[0]
        // 문제의 이름과 글, 풀이는 노트를 따라간다. 영어 이름과 글은 옆에 둔다.
        #expect(theorem.number == Self.hall && theorem.text == Self.statement && theorem.solution == Self.proof)
        let printed = m.set.printed(theorem)
        #expect(printed.id == theorem.id && printed.number == "Theorem 1 Hall's Theorem")
        #expect(printed.text == "If Hall's condition holds, some matching saturates $X$." && printed.solution == "By induction on $|X|$.")
        // 다른 묶음의 문제와 아직 옮기지 않은 정리는 그대로다.
        #expect(m.homework.printed(m.homework.problems[0]) == m.homework.problems[0])
        #expect(m.set.printed(m.set.problems[1]) == m.set.problems[1])

        let collection = ProblemCollection(
            course: "EC4207 Graph Theory",
            sections: ProblemCollection.sections(sets: m.file.problemSets, picked: [theorem.id], notes: m.file.notes))
        #expect(collection.problemsTeX.contains("some matching saturates $X$") && !collection.problemsTeX.contains("포화하는"))
        #expect(collection.solutionsTeX.contains("By induction on $|X|$.") && !collection.solutionsTeX.contains("귀납법"))
        // 칸 머리는 노트의 영어 제목과 정리의 영어 이름이다. 노트에 쓴 이름과 제목은 찍지 않는다.
        for tex in [collection.problemsTeX, collection.solutionsTeX] {
            #expect(tex.contains("{Final 02 Hall's Theorem}{Theorem 1 Hall's Theorem}"))
            #expect(tex.contains(#"\problemset{Final 02 Hall's Theorem}{Final 02 Hall's Theorem}{}"#))
            #expect(!tex.contains("Hall의") && !tex.contains("교재") && !tex.contains("기말"))
        }
    }

    @Test func editingTheBlockAsksAgainAndPuttingItBackDoesNot() throws {
        var m = made()
        try translateHall(&m)
        try translate(&m, "Corollary 1", as: "Corollary 1", "Every regular bipartite graph has a perfect matching.")
        let translated = m.file

        // 진술을 고치면 그 정리만 다시 옮긴다. 예전 영어 글은 찍지 않는다.
        var edited = theorems
        edited[0].statement = "Hall의 조건은 $X$를 포화하는 매칭이 있을 필요충분조건이다."
        m.file.syncTheorems(edited, of: m.note, by: m.course.device, at: m.course.made)
        #expect(jobs(m) == [Self.hall] && m.set.problems[0].currentEnglish == nil)
        #expect(m.set.printed(m.set.problems[0]).text == edited[0].statement)
        // 블록을 되돌리면 전에 옮긴 글을 다시 쓴다.
        m.file.syncTheorems(theorems, of: m.note, by: m.course.device, at: m.course.made)
        #expect(jobs(m).isEmpty && m.file == translated)

        // 증명만 고쳐도 다시 옮긴다.
        edited = theorems
        edited[0].proof = "증가 경로로 보인다."
        m.file.syncTheorems(edited, of: m.note, by: m.course.device, at: m.course.made)
        #expect(jobs(m) == [Self.hall])

        // 증명이 없던 정리에 풀이를 새로 써도 다시 옮긴다. 그 풀이도 풀이집에 찍히기 때문이다.
        m.file = translated
        try m.file.update(\.problemSets, NoteTheorem.setID(note: m.note)) { $0.problems[1].solution = "Apply Hall's theorem." }
        #expect(jobs(m) == ["Corollary 1"])
        try translate(
            &m, "Corollary 1", as: "Corollary 1", "Every regular bipartite graph has a perfect matching.", "Apply Hall's theorem.")
        #expect(jobs(m).isEmpty && m.set.printed(m.set.problems[1]).solution == "Apply Hall's theorem.")
        // 앞뒤의 빈 줄은 글을 바꾸지 않는다.
        try m.file.update(\.problemSets, NoteTheorem.setID(note: m.note)) { $0.problems[1].solution = "Apply Hall's theorem.\n" }
        #expect(jobs(m).isEmpty)
    }

    @Test func aTranslationThatDropsTheProofOrSaysNothingIsNotKept() throws {
        var m = made()
        let theorem = m.set.problems[0], corollary = m.set.problems[1]
        let name = "Theorem 1 Hall's Theorem"
        #expect(theorem.english(name: name, text: "If Hall's condition holds, some matching saturates $X$.", solution: nil) == nil)
        #expect(theorem.english(name: name, text: " \n", solution: "By induction on $|X|$.") == nil)
        // 풀이가 없는 정리에 온 풀이는 버린다. 옮기기는 노트에 없는 증명을 더하지 않는다.
        let kept = try #require(
            corollary.english(name: "Corollary 1", text: " Every regular bipartite graph has a perfect matching.\n", solution: "By Hall."))
        #expect(kept.text == "Every regular bipartite graph has a perfect matching." && kept.solution == nil)
        #expect(kept.source == corollary.englishSource && kept.name == "Corollary 1")
        // 옮긴 쪽이 읽은 글의 해시를 주면 그 값을 적는다. 그사이 블록이 바뀌었으면 쓰이지 않는다.
        #expect(corollary.english(name: "Corollary 1", text: "Q", solution: nil, source: "old")?.source == "old")

        // 파일에 풀이 없는 영어 글이 있어도 풀이가 있는 정리에는 쓰지 않는다.
        try m.file.update(\.problemSets, NoteTheorem.setID(note: m.note)) { set in
            set.problems[0].english = ProblemEnglish(name: name, text: "Statement only.", source: set.problems[0].englishSource)
        }
        #expect(m.set.problems[0].currentEnglish == nil && jobs(m).first == Self.hall)
    }

    // 정리의 이름도 옮기기의 일부다. 이름이 없는 영어 글은 아직 옮기지 않은 것으로 본다.
    @Test func anEnglishTextWithoutAnEnglishNameIsAskedAgain() throws {
        var m = made()
        let theorem = m.set.problems[0]
        let text = "If Hall's condition holds, some matching saturates $X$.", proof = "By induction on $|X|$."
        // 빈 이름과 한글이 남은 이름은 받지 않는다. 한글이 남으면 문제집에 한국어 글자가 찍힌다.
        #expect(theorem.english(name: " ", text: text, solution: proof) == nil)
        #expect(theorem.english(name: "Theorem 1 Hall의 정리", text: text, solution: proof) == nil)
        // 이름은 한 줄로 모은다. 수식과 인명은 그대로다.
        let named = try #require(
            theorem.english(name: " Proposition 2  A Stalled $S$\nViolates Hall's Condition ", text: text, solution: proof))
        #expect(named.name == "Proposition 2 A Stalled $S$ Violates Hall's Condition")

        // 이름이 생기기 전에 옮긴 글과, 파일에 한글 이름으로 적힌 글은 쓰지 않고 다시 옮긴다.
        for name in [nil, "", "Theorem 1 Hall의 정리"] {
            try m.file.update(\.problemSets, NoteTheorem.setID(note: m.note)) { set in
                set.problems[0].english = ProblemEnglish(name: name, text: text, solution: proof, source: set.problems[0].englishSource)
            }
            #expect(m.set.problems[0].currentEnglish == nil && jobs(m).first == Self.hall)
            #expect(m.set.printed(m.set.problems[0]) == m.set.problems[0])
        }
        try translateHall(&m)
        #expect(jobs(m) == ["Corollary 1"] && m.set.printed(m.set.problems[0]).number == "Theorem 1 Hall's Theorem")
    }

    @Test func englishStaysOnTheNotesTheorems() throws {
        var m = made()
        var homework = m.homework
        homework.problems[0].english = ProblemEnglish(name: "2", text: "Q", source: homework.problems[0].englishSource)
        m.file.problemSets[0] = homework
        #expect(m.file.violations.map(\.rule.name) == ["ProblemSet.english"])
        // 규칙을 어긴 파일이어도 다른 묶음의 문제는 자기 글로 찍는다.
        #expect(homework.printed(homework.problems[0]).text == "Prove that $G$ has a perfect matching.")
    }

    @Test func theListShowsWhatWillBePrinted() throws {
        var m = made()
        try translateHall(&m)
        var course = m.course
        course.sets = m.file.problemSets
        let rows = BookletPick(note: m.note, kind: .proof).rows(in: course.study(now: PlanCourse.at(12, 8)))
        // 목록의 이름은 노트에 쓴 그대로다. 영어 이름은 PDF에만 찍는다.
        #expect(rows.map(\.record.problem.number) == [Self.hall, "Corollary 1", "2"])
        #expect(rows.map(\.needsEnglish) == [false, true, false])
        #expect(rows[0].text == "If Hall's condition holds, some matching saturates $X$.")
        #expect(rows[1].text == "정규 이분 그래프에는 완전 매칭이 있다." && rows[2].text == "Prove that $G$ has a perfect matching.")
    }

    @Test func englishIsWrittenOnlyWhenSet() throws {
        let plain = try #require(JSONSerialization.jsonObject(with: JSONEncoder().encode(Problem(number: "1"))) as? [String: Any])
        #expect(plain["english"] == nil)
        var problem = Problem(number: Self.hall, text: Self.statement)
        problem.english = problem.english(name: "Theorem 1 Hall's Theorem", text: "Statement.", solution: nil)
        let data = try JSONEncoder().encode(problem)
        let english = try #require((try JSONSerialization.jsonObject(with: data) as? [String: Any])?["english"] as? [String: Any])
        #expect(english["text"] as? String == "Statement." && english["solution"] == nil)
        #expect(english["name"] as? String == "Theorem 1 Hall's Theorem" && english["source"] as? String == problem.englishSource)
        #expect(try JSONDecoder().decode(Problem.self, from: data) == problem)
        // 이름이 생기기 전에 쓴 파일도 읽는다.
        let old = #"{"text":"Statement.","source":"a"}"#
        #expect(try JSONDecoder().decode(ProblemEnglish.self, from: Data(old.utf8)) == ProblemEnglish(text: "Statement.", source: "a"))
    }

    // MARK: The note's title

    @Test func aNotesEnglishTitleIsUsedUntilTheNoteIsRenamed() throws {
        var m = made()
        var entry = try #require(m.entry)
        #expect(entry.englishTitle == nil && entry.currentEnglishTitle == nil)
        // 빈 제목과 한글이 남은 제목은 받지 않는다.
        #expect(entry.englishTitle(" ") == nil && entry.englishTitle("Final 02 Hall의 정리") == nil)
        let english = try #require(entry.englishTitle(" Final 02  Hall's Theorem\n"))
        #expect(english == NoteEnglishTitle(title: "Final 02 Hall's Theorem", source: "기말 02 Hall의 정리"))
        entry.englishTitle = english
        #expect(entry.currentEnglishTitle == "Final 02 Hall's Theorem")

        // 노트의 이름을 바꾸면 예전 이름을 옮긴 제목이라 쓰지 않는다. 이름을 되돌리면 다시 쓴다.
        entry.path = "Notes/기말 02 Hall과 König.md"
        #expect(entry.currentEnglishTitle == nil)
        entry.path = "Notes/기말 02 Hall의 정리.md"
        #expect(entry.currentEnglishTitle == "Final 02 Hall's Theorem")
        // 옮기는 사이 이름이 바뀌었으면 옮긴 쪽이 읽은 제목이 적혀 쓰이지 않는다.
        entry.englishTitle = entry.englishTitle("Final 02 Matchings", source: "기말 02 매칭")
        #expect(entry.currentEnglishTitle == nil)

        // 파일에는 옮긴 노트에만 적는다. 영어 제목이 없는 노트의 과목 문서는 바뀌지 않는다.
        let untitled = try JSONEncoder().encode(m.entry)
        let bare = try #require(JSONSerialization.jsonObject(with: untitled) as? [String: Any])
        #expect(bare["englishTitle"] == nil && bare["path"] != nil)
        try title(&m, "Final 02 Hall's Theorem")
        let data = try JSONEncoder().encode(m.entry)
        let written = try #require((try JSONSerialization.jsonObject(with: data) as? [String: Any])?["englishTitle"] as? [String: Any])
        #expect(written["title"] as? String == "Final 02 Hall's Theorem" && written["source"] as? String == "기말 02 Hall의 정리")
        #expect(try JSONDecoder().decode(NoteEntry.self, from: data) == m.entry && m.file.violations.isEmpty)
    }

    // 정리가 든 노트의 제목은 절 제목과 칸 머리에 찍혀서 꼭 옮겨야 한다. 표지에만 찍히는 제목은 옮기지 못해도 된다.
    @Test func theTitlesToTranslateAreTheNotesWhoseTheoremsArePickedAndTheCover() throws {
        var m = made()
        let theorem = m.set.problems[0].id, assigned = m.homework.problems[0].id
        let other = m.course.noteId("기말 10 증가 경로")
        #expect(titles(m) == [NoteEnglishTitle.Job(id: m.note, title: "기말 02 Hall의 정리", required: true)])
        // 고른 문제에 정리가 없으면 옮길 제목이 없다. 정리 노트의 문제집이면 표지의 제목만 옮긴다.
        #expect(titles(m, picked: [assigned]).isEmpty)
        #expect(
            titles(m, picked: [assigned], cover: m.note) == [NoteEnglishTitle.Job(id: m.note, title: "기말 02 Hall의 정리", required: false)])
        // 정리를 넣은 노트가 표지의 노트이기도 하면 한 번만, 꼭 옮길 것으로 든다.
        #expect(titles(m, picked: [theorem, assigned], cover: m.note).map(\.required) == [true])
        #expect(titles(m, picked: [theorem], cover: other).map(\.id) == [m.note, other])
        #expect(titles(m, picked: [theorem], cover: other).map(\.required) == [true, false])
        // 없는 노트는 옮길 것이 없다.
        #expect(titles(m, picked: [assigned], cover: UUID()).isEmpty)

        try title(&m, "Final 02 Hall's Theorem")
        #expect(titles(m, cover: m.note).isEmpty && titles(m, picked: [theorem], cover: other).map(\.id) == [other])
        // 노트의 이름을 바꾸면 다시 옮긴다.
        try m.file.update(\.notes, m.note) { $0.path = "Notes/기말 02 Hall과 König.md" }
        #expect(titles(m).map(\.title) == ["기말 02 Hall과 König"])
    }

    @Test func aTheoremSetPrintsItsNotesEnglishTitleAndOtherSetsTheirOwn() throws {
        var m = made()
        // 사용자가 지은 묶음 이름은 그대로 찍는다. 정리 묶음의 이름은 노트의 제목이라 영어 제목이 있어야 찍는다.
        #expect(m.homework.printedTitle(notes: m.file.notes) == "HW06" && m.set.printedTitle(notes: m.file.notes) == nil)
        try translateHall(&m)
        let picked: Set<UUID> = [m.set.problems[0].id, m.homework.problems[0].id]
        // 영어 제목이 없으면 묶음의 이름을 비운다. 노트의 한국어 제목을 찍지 않는다.
        let untitled = ProblemCollection.sections(sets: m.file.problemSets, picked: picked, notes: m.file.notes)
        #expect(untitled.map(\.title) == ["HW06", ""])
        try title(&m, "Final 02 Hall's Theorem")
        #expect(m.set.printedTitle(notes: m.file.notes) == "Final 02 Hall's Theorem" && m.set.title == "기말 02 Hall의 정리")
        let sections = ProblemCollection.sections(sets: m.file.problemSets, picked: picked, notes: m.file.notes)
        #expect(sections.map(\.title) == ["HW06", "Final 02 Hall's Theorem"])
        try m.file.update(\.notes, m.note) { $0.path = "Notes/기말 02 Hall과 König.md" }
        #expect(m.set.printedTitle(notes: m.file.notes) == nil)
    }

    @Test func theCoverLeavesOutWhatHasNoEnglish() {
        // 영어 이름이 없는 과목은 코드만, 영어 제목이 없는 노트의 문제집은 종류만 찍는다.
        #expect(ProblemCollection.courseName(code: "EC4207", english: "Graph Theory") == "EC4207 Graph Theory")
        #expect(ProblemCollection.courseName(code: "EC4207", english: " ") == "EC4207")
        #expect(ProblemCollection.label(note: "Final 02 Hall's Theorem", word: "Proofs") == "Final 02 Hall's Theorem \u{2013} Proofs")
        #expect(ProblemCollection.label(note: nil, word: "Problems") == "Problems")
    }

    // 옮길 정리는 고른 정리 가운데 영어 글이 없거나 옮긴 뒤에 블록이 바뀐 것뿐이다. 그 정리와 노트의 제목을 모두 옮기면 문제집을
    // 만들 수 있고, 찍히는 글에 노트의 글과 이름, 제목이 남지 않는다.
    @Test func exactlyTheUntranslatedAndTheEditedTheoremsAreAsked() async {
        let flags = Gen.bool.array(of: 6)
        await propertyCheck(input: flags, flags, flags, flags) { proved, translated, edited, picked in
            let list = (0..<6).map { i in
                NoteTheorem(name: "Theorem \(i + 1) 이름 \(i + 1)", statement: "정리 \(i + 1)", proof: proved[i] ? "증명 \(i + 1)" : nil)
            }
            var m = made(list)
            let set = NoteTheorem.setID(note: m.note)
            for i in 0..<6 where translated[i] {
                m.file.problemSets[1].problems[i].english = m.file.problemSets[1].problems[i].english(
                    name: "Theorem \(i + 1) Name", text: "Statement \(i + 1)", solution: proved[i] ? "Proof \(i + 1)" : nil)
            }
            var changed = list
            for i in 0..<6 where edited[i] { changed[i].statement += " 고침" }
            m.file.syncTheorems(changed, of: m.note, by: m.course.device, at: m.course.made)
            let problems = m.file.problemSets.first { $0.id == set }?.problems ?? []
            let chosen = Set(problems.indices.filter { picked[$0] }.map { problems[$0].id })
            let asked = ProblemEnglish.jobs(sets: m.file.problemSets, picked: chosen)
            #expect(
                asked.map(\.number)
                    == (0..<6).filter { picked[$0] && (!translated[$0] || edited[$0]) }.map { "Theorem \($0 + 1) 이름 \($0 + 1)" })
            // 정리를 하나라도 넣었으면 그 노트의 제목을 꼭 옮긴다.
            let titles = NoteEnglishTitle.jobs(notes: m.file.notes, sets: m.file.problemSets, picked: chosen, cover: m.note)
            #expect(titles.map(\.required) == [!chosen.isEmpty])

            for job in asked {
                guard let i = problems.firstIndex(where: { $0.id == job.id }) else { continue }
                m.file.problemSets[1].problems[i].english = problems[i].english(
                    name: "Theorem \(i + 1) Name", text: "Statement", solution: job.solution.map { _ in "Proof" }, source: job.source)
            }
            for job in titles {
                guard let i = m.file.notes.firstIndex(where: { $0.id == job.id }) else { continue }
                m.file.notes[i].englishTitle = m.file.notes[i].englishTitle("Final 02 Hall's Theorem", source: job.title)
            }
            #expect(ProblemEnglish.jobs(sets: m.file.problemSets, picked: chosen).isEmpty)
            #expect(NoteEnglishTitle.jobs(notes: m.file.notes, sets: m.file.problemSets, picked: chosen, cover: m.note).isEmpty)
            let tex = ProblemCollection(
                course: "C", sections: ProblemCollection.sections(sets: m.file.problemSets, picked: chosen, notes: m.file.notes))
            for printed in [tex.problemsTeX, tex.solutionsTeX] {
                #expect(!printed.contains("정리 ") && !printed.contains("증명 ") && !printed.contains("이름 ") && !printed.contains("기말"))
            }
        }
    }
}
