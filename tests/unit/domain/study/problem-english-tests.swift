import FolioCore
import FolioDomain
import Foundation
import PropertyBased
import Testing

// 문제집의 문제와 풀이는 영어로 쓴다(#577). 노트의 정리에서 온 증명 문제는 옮긴 영어 글로 찍고, 옮기지 못한 정리가 든 문제집은
// 만들지 않는다.
struct ProblemEnglishTests {
    static let statement = "Hall의 조건이면 $X$를 포화하는 매칭이 있다."
    static let proof = "$|X|$에 대한 귀납법으로 보인다."

    let theorems = [
        NoteTheorem(name: "Theorem 1 Hall", statement: statement, proof: proof),
        NoteTheorem(name: "Corollary 1", statement: "정규 이분 그래프에는 완전 매칭이 있다."),
    ]

    struct Made {
        var course: PlanCourse
        var file: CourseFile
        var note: UUID
        var homework: ProblemSet
        var set: ProblemSet { file.theoremSet(of: note) ?? ProblemSet(device: course.device, at: course.made, title: "") }
        var ids: Set<UUID> { Set(file.problemSets.flatMap(\.problems).map(\.id)) }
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

    func translate(_ m: inout Made, _ name: String, _ text: String, _ solution: String? = nil) throws {
        try m.file.update(\.problemSets, NoteTheorem.setID(note: m.note)) { set in
            let i = try #require(set.problems.firstIndex { $0.number == name })
            set.problems[i].english = try #require(set.problems[i].english(text: text, solution: solution))
        }
    }

    func jobs(_ m: Made, picked: Set<UUID>? = nil) -> [String] {
        ProblemEnglish.jobs(sets: m.file.problemSets, picked: picked ?? m.ids).map(\.number)
    }

    @Test func onlyTheNotesTheoremsAreTranslated() throws {
        var m = made()
        // 과제에서 뽑은 문제는 뽑을 때 영어로 써서 옮기지 않는다. 고르지 않은 정리도 옮기지 않는다.
        #expect(jobs(m) == ["Theorem 1 Hall", "Corollary 1"])
        #expect(jobs(m, picked: [m.set.problems[1].id, m.homework.problems[0].id]) == ["Corollary 1"])
        #expect(jobs(m, picked: [m.homework.problems[0].id]).isEmpty)
        let job = try #require(ProblemEnglish.jobs(sets: m.file.problemSets, picked: m.ids).first)
        #expect(job.id == m.set.problems[0].id && job.set == m.set.id && job.text == Self.statement && job.solution == Self.proof)
        #expect(job.source == m.set.problems[0].englishSource)
        #expect(ProblemEnglish.jobs(sets: m.file.problemSets, picked: m.ids)[1].solution == nil)

        try translate(&m, "Theorem 1 Hall", "If Hall's condition holds, some matching saturates $X$.", "By induction on $|X|$.")
        #expect(jobs(m) == ["Corollary 1"])
        try translate(&m, "Corollary 1", "Every regular bipartite graph has a perfect matching.")
        #expect(jobs(m).isEmpty && m.file.violations.isEmpty)
    }

    @Test func theBookletPrintsTheEnglishAndKeepsTheNotesTextOnTheProblem() throws {
        var m = made()
        try translate(&m, "Theorem 1 Hall", "If Hall's condition holds, some matching saturates $X$.", "By induction on $|X|$.")
        let theorem = m.set.problems[0]
        // 문제의 글과 풀이는 노트를 따라간다. 영어 글은 옆에 둔다.
        #expect(theorem.text == Self.statement && theorem.solution == Self.proof)
        let printed = m.set.printed(theorem)
        #expect(printed.id == theorem.id && printed.number == "Theorem 1 Hall")
        #expect(printed.text == "If Hall's condition holds, some matching saturates $X$." && printed.solution == "By induction on $|X|$.")
        // 다른 묶음의 문제와 아직 옮기지 않은 정리는 그대로다.
        #expect(m.homework.printed(m.homework.problems[0]) == m.homework.problems[0])
        #expect(m.set.printed(m.set.problems[1]) == m.set.problems[1])

        let collection = ProblemCollection(
            course: "EC4207 Graph Theory", sections: ProblemCollection.sections(sets: m.file.problemSets, picked: [theorem.id]))
        #expect(collection.problemsTeX.contains("some matching saturates $X$") && !collection.problemsTeX.contains("포화하는"))
        #expect(collection.solutionsTeX.contains("By induction on $|X|$.") && !collection.solutionsTeX.contains("귀납법"))
    }

    @Test func editingTheBlockAsksAgainAndPuttingItBackDoesNot() throws {
        var m = made()
        try translate(&m, "Theorem 1 Hall", "If Hall's condition holds, some matching saturates $X$.", "By induction on $|X|$.")
        try translate(&m, "Corollary 1", "Every regular bipartite graph has a perfect matching.")
        let translated = m.file

        // 진술을 고치면 그 정리만 다시 옮긴다. 예전 영어 글은 찍지 않는다.
        var edited = theorems
        edited[0].statement = "Hall의 조건은 $X$를 포화하는 매칭이 있을 필요충분조건이다."
        m.file.syncTheorems(edited, of: m.note, by: m.course.device, at: m.course.made)
        #expect(jobs(m) == ["Theorem 1 Hall"] && m.set.problems[0].currentEnglish == nil)
        #expect(m.set.printed(m.set.problems[0]).text == edited[0].statement)
        // 블록을 되돌리면 전에 옮긴 글을 다시 쓴다.
        m.file.syncTheorems(theorems, of: m.note, by: m.course.device, at: m.course.made)
        #expect(jobs(m).isEmpty && m.file == translated)

        // 증명만 고쳐도 다시 옮긴다.
        edited = theorems
        edited[0].proof = "증가 경로로 보인다."
        m.file.syncTheorems(edited, of: m.note, by: m.course.device, at: m.course.made)
        #expect(jobs(m) == ["Theorem 1 Hall"])

        // 증명이 없던 정리에 풀이를 새로 써도 다시 옮긴다. 그 풀이도 풀이집에 찍히기 때문이다.
        m.file = translated
        try m.file.update(\.problemSets, NoteTheorem.setID(note: m.note)) { $0.problems[1].solution = "Apply Hall's theorem." }
        #expect(jobs(m) == ["Corollary 1"])
        try translate(&m, "Corollary 1", "Every regular bipartite graph has a perfect matching.", "Apply Hall's theorem.")
        #expect(jobs(m).isEmpty && m.set.printed(m.set.problems[1]).solution == "Apply Hall's theorem.")
        // 앞뒤의 빈 줄은 글을 바꾸지 않는다.
        try m.file.update(\.problemSets, NoteTheorem.setID(note: m.note)) { $0.problems[1].solution = "Apply Hall's theorem.\n" }
        #expect(jobs(m).isEmpty)
    }

    @Test func aTranslationThatDropsTheProofOrSaysNothingIsNotKept() throws {
        var m = made()
        let theorem = m.set.problems[0], corollary = m.set.problems[1]
        #expect(theorem.english(text: "If Hall's condition holds, some matching saturates $X$.", solution: nil) == nil)
        #expect(theorem.english(text: " \n", solution: "By induction on $|X|$.") == nil)
        // 풀이가 없는 정리에 온 풀이는 버린다. 옮기기는 노트에 없는 증명을 더하지 않는다.
        let kept = try #require(corollary.english(text: " Every regular bipartite graph has a perfect matching.\n", solution: "By Hall."))
        #expect(kept.text == "Every regular bipartite graph has a perfect matching." && kept.solution == nil)
        #expect(kept.source == corollary.englishSource)
        // 옮긴 쪽이 읽은 글의 해시를 주면 그 값을 적는다. 그사이 블록이 바뀌었으면 쓰이지 않는다.
        #expect(corollary.english(text: "Q", solution: nil, source: "old")?.source == "old")

        // 파일에 풀이 없는 영어 글이 있어도 풀이가 있는 정리에는 쓰지 않는다.
        try m.file.update(\.problemSets, NoteTheorem.setID(note: m.note)) { set in
            set.problems[0].english = ProblemEnglish(text: "Statement only.", source: set.problems[0].englishSource)
        }
        #expect(m.set.problems[0].currentEnglish == nil && jobs(m).first == "Theorem 1 Hall")
    }

    @Test func englishStaysOnTheNotesTheorems() throws {
        var m = made()
        var homework = m.homework
        homework.problems[0].english = ProblemEnglish(text: "Q", source: homework.problems[0].englishSource)
        m.file.problemSets[0] = homework
        #expect(m.file.violations.map(\.rule.name) == ["ProblemSet.english"])
        // 규칙을 어긴 파일이어도 다른 묶음의 문제는 자기 글로 찍는다.
        #expect(homework.printed(homework.problems[0]).text == "Prove that $G$ has a perfect matching.")
    }

    @Test func theListShowsWhatWillBePrinted() throws {
        var m = made()
        try translate(&m, "Theorem 1 Hall", "If Hall's condition holds, some matching saturates $X$.", "By induction on $|X|$.")
        var course = m.course
        course.sets = m.file.problemSets
        let rows = BookletPick(note: m.note, kind: .proof).rows(in: course.study(now: PlanCourse.at(12, 8)))
        #expect(rows.map(\.record.problem.number) == ["Theorem 1 Hall", "Corollary 1", "2"])
        #expect(rows.map(\.needsEnglish) == [false, true, false])
        #expect(rows[0].text == "If Hall's condition holds, some matching saturates $X$.")
        #expect(rows[1].text == "정규 이분 그래프에는 완전 매칭이 있다." && rows[2].text == "Prove that $G$ has a perfect matching.")
    }

    @Test func englishIsWrittenOnlyWhenSet() throws {
        let plain = try #require(JSONSerialization.jsonObject(with: JSONEncoder().encode(Problem(number: "1"))) as? [String: Any])
        #expect(plain["english"] == nil)
        var problem = Problem(number: "Theorem 1 Hall", text: Self.statement)
        problem.english = problem.english(text: "Statement.", solution: nil)
        let data = try JSONEncoder().encode(problem)
        let english = try #require((try JSONSerialization.jsonObject(with: data) as? [String: Any])?["english"] as? [String: Any])
        #expect(english["text"] as? String == "Statement." && english["solution"] == nil)
        #expect(english["source"] as? String == problem.englishSource)
        #expect(try JSONDecoder().decode(Problem.self, from: data) == problem)
    }

    // 옮길 정리는 고른 정리 가운데 영어 글이 없거나 옮긴 뒤에 블록이 바뀐 것뿐이다. 그 정리를 모두 옮기면 문제집을 만들 수 있고,
    // 찍히는 글에 노트의 글이 남지 않는다.
    @Test func exactlyTheUntranslatedAndTheEditedTheoremsAreAsked() async {
        let flags = Gen.bool.array(of: 6)
        await propertyCheck(input: flags, flags, flags, flags) { proved, translated, edited, picked in
            let list = (0..<6).map { i in
                NoteTheorem(name: "Theorem \(i + 1)", statement: "정리 \(i + 1)", proof: proved[i] ? "증명 \(i + 1)" : nil)
            }
            var m = made(list)
            let set = NoteTheorem.setID(note: m.note)
            for i in 0..<6 where translated[i] {
                m.file.problemSets[1].problems[i].english = m.file.problemSets[1].problems[i].english(
                    text: "Statement \(i + 1)", solution: proved[i] ? "Proof \(i + 1)" : nil)
            }
            var changed = list
            for i in 0..<6 where edited[i] { changed[i].statement += " 고침" }
            m.file.syncTheorems(changed, of: m.note, by: m.course.device, at: m.course.made)
            let problems = m.file.problemSets.first { $0.id == set }?.problems ?? []
            let chosen = Set(problems.indices.filter { picked[$0] }.map { problems[$0].id })
            let asked = ProblemEnglish.jobs(sets: m.file.problemSets, picked: chosen)
            #expect(asked.map(\.number) == (0..<6).filter { picked[$0] && (!translated[$0] || edited[$0]) }.map { "Theorem \($0 + 1)" })

            for job in asked {
                guard let i = problems.firstIndex(where: { $0.id == job.id }) else { continue }
                m.file.problemSets[1].problems[i].english = problems[i].english(
                    text: "Statement", solution: job.solution.map { _ in "Proof" }, source: job.source)
            }
            #expect(ProblemEnglish.jobs(sets: m.file.problemSets, picked: chosen).isEmpty)
            let tex = ProblemCollection(course: "C", sections: ProblemCollection.sections(sets: m.file.problemSets, picked: chosen))
            #expect(!tex.problemsTeX.contains("정리 ") && !tex.solutionsTeX.contains("증명 "))
        }
    }
}
