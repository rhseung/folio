import FolioCore
import FolioDomain
import FolioMarkdown
import FolioStorage
import Foundation

// 문제집 하나를 빌드할 폴더와 그 안의 파일이다. `.tex`와 잘라 올 문제지 PDF의 사본은 과목 폴더가 아니라 임시 폴더에 둔다.
// Study에는 두 PDF만 두기 위해서다. 앱은 컴파일을 화면 밖에서 하고 만든 PDF를 `ProblemCollectionBuild`에 넘긴다.
public struct ProblemCollectionFiles: Sendable {
    public let collection: ProblemCollection
    // 빌드 폴더 안의 이름과 원래 문제지 PDF다.
    public let sheets: [String: URL]
    // 빌드 폴더 안의 이름과 다시 그린 그림의 PDF다.
    let figures: [String: Data]
    public let folder: URL
    // 고른 문제 가운데 영어로 옮기지 않은 노트의 정리다. 하나라도 있으면 빌드하지 않고 Study에 두지도 않는다.
    public let untranslated: [ProblemEnglish.Job]
    // 고른 정리가 든 노트 가운데 영어 제목이 없는 노트다. 제목이 절 제목과 칸 머리에 찍히므로 하나라도 있으면 만들지 않는다.
    public let untitled: [NoteEnglishTitle.Job]
    let code: String
    let edition: Edition?
    // 정리 노트의 문제집이면 그 노트의 제목이다. 파일 이름에만 쓰고 PDF에는 찍지 않는다.
    let noteTitle: String
    // 문제집과 풀이집 PDF를 둘 폴더다(과목 폴더 기준).
    let destinations: (problems: String, solutions: String)

    // 정리 노트의 문제집이다. 과목에 하나뿐인 연습 문제집(`Practice`)과 달리 노트와 종류마다 따로 있어서, 파일 이름에 노트의 제목과
    // 종류를, 표지에 노트의 영어 제목과 종류를 쓴다.
    public struct Edition: Sendable, Equatable {
        public var note: UUID
        public var kind: ProblemKind

        public init(note: UUID, kind: ProblemKind) {
            self.note = note
            self.kind = kind
        }

        var word: String {
            switch kind {
            case .proof: "Proofs"  // strings: data, 파일 이름과 문제집 PDF의 표지
            case .solve: "Problems"  // strings: data, 파일 이름과 문제집 PDF의 표지
            }
        }
    }

    public init(
        store: CourseStore, file: CourseFile, semester: Semester?, author: String, problems: [UUID] = [], sets: [UUID] = [],
        art: [UUID: Art] = [:], edition: Edition? = nil, halfLines: Int = SettingItem.studyHalfPageLines.int
    ) {
        // 과목 폴더 이름은 `<대표 과목코드> <과목명>`이다.
        let name = store.url.lastPathComponent
        code = name.split(separator: " ").first.map(String.init) ?? name
        self.edition = edition
        let entry = edition.flatMap { e in file.notes.first { $0.id == e.note } }
        noteTitle = edition.map { file.bookletTitle(note: $0.note, kind: $0.kind) } ?? ""
        let study = CourseFolder.study.rawValue
        destinations = edition.map { file.bookletFolders(note: $0.note, kind: $0.kind) } ?? (study, study)
        // 묶은 문제집의 표지에는 노트 하나의 제목을 찍지 않는다.
        let cover = edition.map { file.bookletNotes(of: $0.note, kind: $0.kind).count > 1 } == true ? nil : entry?.currentEnglishTitle
        var chosen = file.problemSets.filter { sets.isEmpty || sets.contains($0.id) }
        let picked = problems.isEmpty ? Set(chosen.flatMap(\.problems).map(\.id)) : Set(problems)
        // 노트의 문제집은 고른 차례가 재료의 차례다(`BookletPick`). 묶음을 그 차례로 찍는다. 연습 문제집은 묶음이 과목에 들어온 차례다.
        if edition != nil {
            let first = { (set: ProblemSet) in problems.firstIndex { id in set.problems.contains { $0.id == id } } ?? Int.max }
            chosen = chosen.enumerated().sorted { (first($0.element), $0.offset) < (first($1.element), $1.offset) }.map(\.element)
        }

        chosen = chosen.map { $0.holdsEnglish ? $0 : Self.inTeX($0) }

        // 그림이 있는 묶음만 문제지를 빌드 폴더에 복사한다. 경로에 공백과 한글이 있어도 graphicx가 읽도록 이름을 새로 짓는다.
        var sheets: [String: URL] = [:], names: [UUID: String] = [:]
        for set in chosen {
            guard let id = set.materialId, let m = file.materials.first(where: { $0.id == id && $0.isPDF }) else { continue }
            let figured = ProblemCollection.sections(sets: [set], picked: picked).flatMap(\.items).contains { item in
                switch item {
                case .stem(let g): !g.figures.isEmpty
                case .problem(let p): !p.figures.isEmpty
                }
            }
            guard figured else { continue }
            let built = "sheet-\(sheets.count + 1).pdf"  // strings: data, 빌드 폴더 안의 파일 이름
            sheets[built] = store.fileURL(m.path)
            names[set.id] = built
        }
        self.sheets = sheets

        var figures: [String: Data] = [:], arts: [UUID: ProblemCollection.Art] = [:]
        for (id, a) in art {
            var named = ProblemCollection.Art()
            if let pdf = a.figure {
                let built = "art-\(id.uuidString).pdf"  // strings: data, 빌드 폴더 안의 파일 이름
                named.figure = built
                figures[built] = pdf
            }
            for (n, path) in a.proof.keys.sorted().enumerated() {
                let built = "art-\(id.uuidString)-proof-\(n + 1).pdf"  // strings: data, 빌드 폴더 안의 파일 이름
                named.proof[path] = built
                figures[built] = a.proof[path]
            }
            if let pdf = a.solution {
                let built = "art-\(id.uuidString)-solution.pdf"  // strings: data, 빌드 폴더 안의 파일 이름
                named.solution = built
                figures[built] = pdf
            }
            if named.figure != nil || named.solution != nil || !named.proof.isEmpty { arts[id] = named }
        }
        self.figures = figures
        untranslated = ProblemEnglish.jobs(sets: chosen, picked: picked)
        untitled = NoteEnglishTitle.jobs(notes: file.notes, sets: chosen, picked: picked).filter(\.required)
        collection = ProblemCollection(
            course: ProblemCollection.courseName(code: code, english: file.course.titleEn),
            term: semester.flatMap { ProblemCollection.term(year: $0.year, $0.term) },
            author: author.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? nil : author,
            label: edition.map { ProblemCollection.label(note: cover, word: $0.word) },
            sections: ProblemCollection.sections(sets: chosen, picked: picked, sheets: names, notes: file.notes), art: arts,
            halfLines: halfLines)
        folder = TexOutput.folder(for: store.url.appending(path: CourseFolder.study.rawValue))
    }

    // 문제의 글은 LaTeX 본문이어야 하지만, 예전 문제와 손으로 넣은 문제에는 마크다운으로 적힌 글이 있다(`- ` 목록, 백틱, 맨
    // `_ & # %`). 화면은 그런 글을 마크다운으로 그리므로(`LaTeXText.isMarkdown`) 문제집도 같은 글을 LaTeX 본문으로 옮겨 찍는다.
    // 그대로 넣으면 TeX이 컴파일하지 못하거나(`rdt_send`, `&&`, `seq #`) `%` 뒤의 글이 사라진다. 노트의 정리는 `MarkdownTeX`가
    // 만든 글이라 부르는 쪽이 건드리지 않는다.
    static func inTeX(_ set: ProblemSet) -> ProblemSet {
        let tex = { (text: String) in LaTeXText.isMarkdown(text) ? MarkdownTeX.body(text, keepsLineEnds: true) : text }
        var set = set
        set.groups = set.groups.map { group in
            var group = group
            group.text = tex(group.text)
            return group
        }
        set.problems = set.problems.map { problem in
            var problem = problem
            problem.text = tex(problem.text)
            problem.options = problem.options.map(tex)
            problem.solution = problem.solution.map(tex)
            // 참·거짓의 답은 정해진 값이라 그대로 둔다. 풀이집이 그 값을 영어로 바꿔 찍는다.
            if problem.format != .trueFalse { problem.answer = problem.answer.map(tex) }
            return problem
        }
        return set
    }

    // 문제나 지문 하나의 다시 그린 그림(`ProblemArt`)을 PDF로 그린 것이다. SVG를 PDF로 그리는 일은 WebKit이 하므로 앱은
    // 화면 밖에서 그려 넘기고, 액션이 직접 빌드할 때는 `art(_:store:file:problems:sets:)`가 그린다. 넘기지 않은 항목은
    // 문제지에서 자른 그림을 쓴다.
    public struct Art: Sendable {
        public var figure: Data?
        public var solution: Data?
        // 노트의 증명 안에 있던 그림이다(`NoteProofFigure`). 노트에 쓴 경로마다 있다.
        public var proof: [String: Data]

        public init(figure: Data? = nil, solution: Data? = nil, proof: [String: Data] = [:]) {
            self.figure = figure
            self.solution = solution
            self.proof = proof
        }

        public var isEmpty: Bool { figure == nil && solution == nil && proof.isEmpty }
    }

    // 풀이에 그림 자리가 있는 정리마다, 그 자리에 넣을 그림의 SVG다. 자리의 경로는 노트가 있는 폴더를 기준으로 적혀 있다. SVG만
    // 읽는다. 그림 스타일의 SVG를 PDF로 그리는 길이 이미 있고(`ProblemArt.printPage`), 실제 노트의 증명 그림은 모두 SVG다. PDF로
    // 그리는 일은 WebKit이 하므로 부르는 쪽이 그려 `Art.proof`로 넘긴다. 읽지 못한 그림은 빠지고 그 자리는 그림 없이 찍힌다.
    // `problems`와 `sets`가 비어 있으면 가리지 않는다.
    public static func proofFigures(
        store: CourseStore, file: CourseFile, problems: [UUID] = [], sets: [UUID] = []
    ) -> [UUID: [String: String]] {
        let picked = Set(problems)
        var found: [UUID: [String: String]] = [:]
        for set in file.problemSets where set.holdsEnglish && (sets.isEmpty || sets.contains(set.id)) {
            guard let note = file.notes.first(where: { $0.id == set.noteId }) else { continue }
            let folder = (note.path as NSString).deletingLastPathComponent
            for p in set.problems where picked.isEmpty || picked.contains(p.id) {
                for path in NoteProofFigure.paths(in: p.solution) where path.lowercased().hasSuffix(".svg") {  // strings: data, 파일 확장자
                    let file = ((folder as NSString).appendingPathComponent(path) as NSString).standardizingPath
                    if let svg = try? store.readText(file) { found[p.id, default: [:]][path] = svg }
                }
            }
        }
        return found
    }

    // 그린 그림이 `Art`의 어느 자리에 들어가는지다. 증명 안의 그림은 노트에 쓴 경로마다 자리가 있다.
    enum ArtSlot: Sendable {
        case figure, solution
        case proof(String)
    }

    // 문제집에 그려 넣을 그림 하나다. 어느 그림을 그릴지는 `sketches`만 정하고, 그리는 쪽(액션의 `drawsFigure`, 앱의 화면 밖
    // WebKit)은 `svg`를 PDF로 바꾸기만 한다. 그리는 쪽마다 따로 고르면 한쪽이 빠뜨린 그림이 조용히 사라진다.
    public struct Sketch: Sendable {
        let id: UUID
        let slot: ArtSlot
        // 그리지 못했을 때 알릴 이름이다.
        let name: String
        public let svg: String
    }

    // 고른 문제와 그 지문의 다시 그린 그림, 정리의 증명 안에 있던 그림이다. 지문의 그림은 그 지문에 딸린 문제를 고르면 함께
    // 찍힌다.
    public static func sketches(store: CourseStore, file: CourseFile, problems: [UUID] = [], sets: [UUID] = []) -> [Sketch] {
        let chosen = file.problemSets.filter { sets.isEmpty || sets.contains($0.id) }
        let picked = problems.isEmpty ? chosen.flatMap(\.problems).map(\.id) : problems
        let wanted = Set(picked)
        var names: [(id: UUID, name: String)] = []
        var seen: Set<UUID> = []
        for set in chosen {
            let tree = ProblemTree(set)
            for p in set.problems where wanted.contains(p.id) {
                for stem in tree.stems(of: p.id) where seen.insert(stem.id).inserted {
                    names.append((stem.id, "\(set.title) \(stem.number)"))
                }
                names.append((p.id, "\(set.title) \(p.number)"))
            }
        }

        let drawn = store.problemArt()
        let proofs = proofFigures(store: store, file: file, problems: picked, sets: sets)
        var sketches: [Sketch] = []
        for (id, name) in names {
            if let art = drawn[id]?.model {
                if let svg = art.figure { sketches.append(Sketch(id: id, slot: .figure, name: name, svg: svg)) }
                if let svg = art.solutionFigure { sketches.append(Sketch(id: id, slot: .solution, name: name, svg: svg)) }
            }
            for (path, svg) in (proofs[id] ?? [:]).sorted(by: { $0.key < $1.key }) {
                sketches.append(Sketch(id: id, slot: .proof(path), name: name, svg: svg))
            }
        }
        return sketches
    }

    // 그린 PDF를 문제와 지문마다 모은다. `pdfs`는 `sketches`와 같은 차례이고 그리지 못한 그림은 nil이다. 그리지 못한 그림은
    // 빼고, 어느 문제인지 알리는 글을 함께 돌려준다. 그 문제의 그림은 문제지에서 자른 것으로 찍히고 풀이의 그림은 빠진다.
    public static func art(_ sketches: [Sketch], pdfs: [Data?]) -> (art: [UUID: Art], undrawn: String?) {
        var art: [UUID: Art] = [:]
        var failed: [(id: UUID, name: String)] = []
        for (sketch, pdf) in zip(sketches, pdfs) {
            guard let pdf else {
                if !failed.contains(where: { $0.id == sketch.id }) { failed.append((sketch.id, sketch.name)) }
                continue
            }
            switch sketch.slot {
            case .figure: art[sketch.id, default: Art()].figure = pdf
            case .solution: art[sketch.id, default: Art()].solution = pdf
            case .proof(let path): art[sketch.id, default: Art()].proof[path] = pdf
            }
        }
        let listed = failed.map(\.name).joined(separator: ", ")
        return (art, failed.isEmpty ? nil : String(localized: .noteCollectionUndrawn(failed.count, listed)))
    }

    // 액션이 직접 빌드할 문제집에 넣을 그림을 PDF로 그린다. 그릴 것이 있는데 그릴 수 없는 곳(`ctx.drawsFigure`가 없다)이면
    // 만들지 않는다. 그림 없이 만든 문제집도 성공으로 보여서, 빠진 것을 PDF를 열어 봐야 알기 때문이다. dry-run은 거절할지만
    // 보고 그리지 않는다.
    public static func art(
        _ ctx: ActionContext, store: CourseStore, file: CourseFile, problems: [UUID] = [], sets: [UUID] = []
    ) throws -> [UUID: Art] {
        let sketches = sketches(store: store, file: file, problems: problems, sets: sets)
        guard !sketches.isEmpty else { return [:] }
        guard let draw = ctx.drawsFigure else { throw ActionError.rule(String(localized: .errorCollectionCannotDraw(sketches.count))) }
        guard !ctx.dryRun else { return [:] }
        let made = art(sketches, pdfs: sketches.map { draw($0.svg) })
        if let undrawn = made.undrawn { ctx.note(undrawn) }
        return made.art
    }

    // PDF의 이름이다. 노트의 문제집은 "EC4207-기말 02 Hall의 정리-Proofs"처럼 노트와 종류를 쓴다. 파일 이름은 PDF에 찍는
    // 글자가 아니라서 노트의 제목 그대로다.
    var problemsName: String { edition.map { "\(code)-\(noteTitle)-\($0.word)" } ?? "\(code)-Practice-Problems" }  // strings: data, 파일 이름
    var solutionsName: String {
        edition.map { "\(code)-\(noteTitle)-\($0.word)-Solutions" } ?? "\(code)-Practice-Solutions"  // strings: data, 파일 이름
    }
    // 손으로 푼 문제집을 Study에 들여올 때의 이름이다. 같은 이름이 있으면 들여오기가 " 2"를 붙인다.
    public var answersFileName: String {
        edition.map { "\(code)-\(noteTitle)-\($0.word)-Answers.pdf" } ?? "\(code)-Practice-Answers.pdf"  // strings: data, 파일 이름
    }

    public var problemsPath: String { "\(destinations.problems)/\(problemsName).pdf" }
    public var solutionsPath: String { "\(destinations.solutions)/\(solutionsName).pdf" }

    // 빌드 폴더 안의 이름이다. 노트 이름에는 공백과 한글이 있어서 TeX의 작업 이름으로 쓰지 않고, 이름의 해시로 노트를 가른다.
    private var buildName: String? {
        edition.map { "\(code)-Booklet-\($0.word)-\(ContentHash.of(noteTitle).prefix(8))" }  // strings: data, 빌드 폴더 안의 파일 이름
    }

    public var problemsTeX: URL { folder.appending(path: (buildName ?? problemsName) + ".tex") }
    public var solutionsTeX: URL { folder.appending(path: (buildName.map { $0 + "-Solutions" } ?? solutionsName) + ".tex") }

    // 영어 글이 없는 정리는 노트의 한국어 글로 찍힌다. 문제집의 문제는 영어로 찍으므로(#577) 그런 정리가 든 문제집은 만들지
    // 않고, 어느 정리인지 알린다. 정리가 든 노트의 제목도 절 제목과 칸 머리에 찍히므로 영어 제목이 없으면 같은 이유로 만들지
    // 않는다.
    func refuseUntranslated() throws {
        guard untranslated.isEmpty else {
            throw ActionError.rule(
                String(localized: .errorCollectionUntranslated(untranslated.count, untranslated.map(\.number).joined(separator: ", "))))
        }
        guard untitled.isEmpty else {
            throw ActionError.rule(String(localized: .errorCollectionUntitled(untitled.map(\.title).joined(separator: ", "))))
        }
    }

    // 두 `.tex`를 쓰고 Tectonic으로 컴파일한다. 몇 초가 걸리므로 앱은 화면 밖에서 부른다.
    public func build(at now: Date, calendar: Calendar) throws -> (problems: URL, solutions: URL) {
        try refuseUntranslated()
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        try Data(collection.problemsTeX.utf8).write(to: problemsTeX, options: .atomic)
        try Data(collection.solutionsTeX.utf8).write(to: solutionsTeX, options: .atomic)
        for (name, source) in sheets {
            let target = folder.appending(path: name)
            try? FileManager.default.removeItem(at: target)
            try FileManager.default.copyItem(at: source, to: target)
        }
        for (name, pdf) in figures { try pdf.write(to: folder.appending(path: name), options: .atomic) }
        return (
            try MaterialBuild.compile(problemsTeX, now, calendar), try MaterialBuild.compile(solutionsTeX, now, calendar)
        )
    }
}

extension ProblemCollectionFiles {
    // 두 PDF를 Study에 둔다. 사용자가 손으로 만든 PDF가 같은 이름이면 덮어쓰지 않는다. 이 액션들이 만든 PDF는 해시(`builtHash`)로
    // 알아본다. dry-run이면 바뀔 파일만 적고 false를 돌려준다. `pdf`와 `solutionsPDF`는 앱이 화면 밖에서 빌드해 둔 것이고,
    // 없으면 여기서 빌드한다. 영어로 옮기지 않은 정리가 있으면 dry-run에서도 거절한다.
    func place(
        _ ctx: ActionContext, course: UUID, store: CourseStore, file: CourseFile, pdf: String?, solutionsPDF: String?, overwrite: Bool
    ) throws -> Bool {
        try refuseUntranslated()
        let targets = [problemsPath, solutionsPath]
        var replaces: [String: Bool] = [:]
        var changes: [Change] = []
        for target in targets {
            let exists = FileManager.default.fileExists(atPath: store.fileURL(target).path)
            let made = file.materials.first { $0.path == target }?.builtHash
            let ours = try exists && made != nil && made == store.hash(target)
            if exists, !ours, !overwrite { throw ActionError.conflict(String(localized: .errorBuildWouldReplace(target))) }
            replaces[target] = exists && !ours
            changes.append(Change(exists ? .changed : .added, try ctx.relative(course, target)))
        }
        guard !ctx.dryRun else {
            changes.forEach(ctx.record)
            return false
        }

        let built: [URL]
        if let pdf, let solutionsPDF {
            built = [try MaterialBuild.output(pdf, of: problemsTeX), try MaterialBuild.output(solutionsPDF, of: solutionsTeX)]
        } else {
            let made = try build(at: ctx.now, calendar: ctx.calendar)
            built = [made.problems, made.solutions]
        }
        for (target, (source, change)) in zip(targets, zip(built, changes)) {
            try ctx.io(change) {
                try FileManager.default.createDirectory(
                    at: store.fileURL(target).deletingLastPathComponent(), withIntermediateDirectories: true)
                try store.replaceFile(target, with: source, keepOld: replaces[target] ?? false)
            }
        }
        return true
    }

    // 둔 PDF를 자료로 등록하고 풀이집을 문제집의 풀이로 잇는다. 과목 문서를 고치는 중에 부른다.
    func register(in f: inout CourseFile, store: CourseStore, ctx: ActionContext) throws -> (problems: UUID?, solutions: UUID?) {
        try store.refreshMaterials(in: &f, device: ctx.device, now: ctx.now)
        var ids: [UUID?] = []
        for target in [problemsPath, solutionsPath] {
            guard let i = f.materials.firstIndex(where: { $0.path == target }) else {
                ids.append(nil)
                continue
            }
            try store.rehash(f.materials[i].id, in: &f, device: ctx.device, now: ctx.now)
            f.materials[i].builtHash = f.materials[i].hash
            ids.append(f.materials[i].id)
        }
        if let problems = ids[0], let solutions = ids[1], let i = f.materials.firstIndex(where: { $0.id == solutions }),
            f.materials[i].solutionOf != problems
        {
            f.materials[i].solutionOf = problems
            f.materials[i].touch(by: ctx.device, at: ctx.now)
        }
        return (ids[0], ids[1])
    }
}
