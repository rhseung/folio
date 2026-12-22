import FolioCore
import FolioDomain
import FolioStorage
import Foundation

// 사람과 에이전트가 이름(EC4207, 11-03, Quiz1)으로 준 항목을 ID로 바꾼다. CLI, `folio mcp`, 앱의 Claude 패널이 같은 규칙으로
// 찾아야 같은 이름이 같은 항목을 가리킨다.
public final class Resolver {
    public let ctx: ActionContext
    public init(_ ctx: ActionContext) { self.ctx = ctx }

    // 한 번 정하고 바꾸지 않는다. CLI가 시작할 때 정한다.
    nonisolated(unsafe) public static var picking: (any Picking.Type)?

    public lazy var settings: Settings = (try? ctx.settings()) ?? Settings()

    private var readCourses: [CourseRef]?
    private var readSemesters: [Semester]?

    public var courses: [CourseRef] {
        get throws {
            if let readCourses { return readCourses }
            let found = try loadCourses()
            readCourses = found
            return found
        }
    }

    private func loadCourses() throws -> [CourseRef] {
        var refs = try ReadContext(ctx).courses().map { CourseRef(course: $0.file.course, store: $0.store, file: $0.file, code: $0.code) }
        // 앱이 세는 순서(`Workspace.courses(in:)`)와 같아야 색이 없는 과목이 같은 프리셋을 받는다.
        for i in refs.indices {
            let siblings = refs.filter { $0.course.semesterId == refs[i].course.semesterId }.sorted { $0.course.title < $1.course.title }
            refs[i].color = CourseColor.token(refs[i].course.color, position: siblings.firstIndex { $0.id == refs[i].id } ?? 0)
        }
        return refs
    }

    public var semesters: [Semester] {
        get throws {
            if let readSemesters { return readSemesters }
            let found = try ReadContext(ctx).semestersOrNone()
            readSemesters = found
            return found
        }
    }

    public func currentSemester() throws -> Semester {
        let today = LocalDate(ctx.now, in: ctx.calendar)
        if let s = try semesters.current(on: today) { return s }
        throw ResolveError(.notFound, message: String(localized: .resolveNoSemester), hints: [String(localized: .resolveNoSemesterHint)])
    }

    public func semester(_ ref: String?) throws -> Semester {
        guard let ref else { return try currentSemester() }
        return try pick(
            ref, semesters, what: ItemKind.semester.noun,
            names: { [$0.folder?.name ?? "", $0.source ?? "", "\($0.year) \($0.term.rawValue)"] },
            ref: { $0.folder?.name ?? $0.source ?? $0.id.uuidString })
    }

    public func course(_ ref: String) throws -> CourseRef {
        try pick(
            ref, courses, what: ItemKind.course.noun, names: { [$0.code, $0.course.title, $0.store.url.lastPathComponent] }, ref: \.code)
    }

    public func course(id: UUID) throws -> CourseRef {
        guard let c = try courses.first(where: { $0.id == id }) else {
            throw ResolveError(.notFound, message: String(localized: .resolveNotFound(ItemKind.course.noun, id.uuidString)))
        }
        return c
    }

    public func split(_ ref: String, course: String? = nil) throws -> (CourseRef, String) {
        if let course { return (try self.course(course), ref) }
        guard let slash = ref.firstIndex(of: "/") else {
            if ref.isEmpty || Resolver.picking?.allowed == true, let c = try? self.course(ref) { return (c, "") }
            throw ResolveError(
                .usage, message: String(localized: .resolveNeedCourse(ref)), hints: [String(localized: .resolveNeedCourseHint(ref))])
        }
        return (try self.course(String(ref[..<slash])), String(ref[ref.index(after: slash)...]))
    }

    public func session(_ name: String, in c: CourseRef) throws -> Session {
        let f = c.file
        return try pick(
            name, f.sessions, what: ItemKind.session.noun, names: { f.references(of: $0, calendar: self.ctx.calendar) },
            ref: { "\(c.code)/\(f.reference(of: $0, calendar: self.ctx.calendar))" })
    }

    public func recording(_ name: String, in c: CourseRef) throws -> Recording {
        let f = c.file
        let session = { (r: Recording) in
            r.sessionId.flatMap { id in f.sessions.first { $0.id == id } }.map { f.references(of: $0, calendar: self.ctx.calendar) } ?? []
        }
        return try pick(
            name, f.recordings, what: ItemKind.recording.noun, names: { session($0) + [$0.file, ($0.file as NSString).lastPathComponent] },
            ref: { "\(c.code)/\(($0.file as NSString).lastPathComponent)" })
    }

    public func exam(_ name: String, in c: CourseRef) throws -> Exam {
        try pick(name, c.file.exams, what: ItemKind.exam.noun, names: { [$0.title] }, ref: { "\(c.code)/\($0.title)" })
    }

    public func unit(_ name: String, in c: CourseRef) throws -> FolioDomain.Unit {
        try pick(name, c.file.units, what: ItemKind.unit.noun, names: { [$0.title] }, ref: { "\(c.code)/\($0.title)" })
    }

    public func assignment(_ name: String, in c: CourseRef) throws -> Assignment {
        try pick(name, c.file.assignments, what: ItemKind.assignment.noun, names: { [$0.title] }, ref: { "\(c.code)/\($0.title)" })
    }

    public func component(_ name: String, in c: CourseRef) throws -> GradeComponent {
        try pick(name, c.file.components, what: ItemKind.gradeComponent.noun, names: { [$0.name] }, ref: { "\(c.code)/\($0.name)" })
    }

    public func material(_ name: String, in c: CourseRef) throws -> Material {
        try pick(
            name, c.file.materials, what: ItemKind.material.noun, names: { [$0.path, ($0.path as NSString).lastPathComponent] },
            ref: { "\(c.code)/\($0.path)" })
    }

    public func problemSet(_ name: String, in c: CourseRef) throws -> ProblemSet {
        try pick(name, c.file.problemSets, what: ItemKind.problemSet.noun, names: { [$0.title] }, ref: { "\(c.code)/\($0.title)" })
    }

    public func note(_ name: String, in c: CourseRef) throws -> NoteFile {
        let store = c.store
        let notes = try store.notes()
        let path = { (n: NoteFile) in store.coursePath(of: n.url) ?? n.url.lastPathComponent }
        return try pick(
            name, notes, what: ItemKind.note.noun, id: { $0.meta.id }, names: { [path($0), $0.title] }, ref: { "\(c.code)/\(path($0))" })
    }

    // MARK: Matching

    public func pick<T: Identifiable>(_ ref: String, _ items: [T], what: String, names: (T) -> [String], ref label: (T) -> String) throws
        -> T
    where T.ID == UUID {
        try pick(ref, items, what: what, id: { $0.id }, names: names, ref: label)
    }

    public func pick<T>(_ ref: String, _ items: [T], what: String, id: (T) -> UUID?, names: (T) -> [String], ref label: (T) -> String)
        throws -> T
    {
        if ref.isEmpty {
            guard !items.isEmpty else { throw ResolveError(.notFound, message: String(localized: .resolveEmpty(what))) }
            if let chosen = Resolver.picking?.choose(items.map(label), prompt: what) {
                return items[items.map(label).firstIndex(of: chosen)!]
            }
            throw ResolveError(
                .usage, message: String(localized: .resolveNeed(what)), candidates: items.count <= 12 ? items.map(label) : [],
                hints: [String(localized: .resolvePickHint)])
        }
        if let uuid = UUID(uuidString: ref) {
            if let hit = items.first(where: { id($0) == uuid }) { return hit }
            throw ResolveError(.notFound, message: String(localized: .resolveNotFound(what, ref)))
        }
        let key = Self.normalized(ref)
        let exact = items.filter { names($0).contains { Self.normalized($0) == key } }
        let hits = exact.isEmpty ? items.filter { names($0).contains { !key.isEmpty && Self.normalized($0).contains(key) } } : exact
        if hits.count == 1 { return hits[0] }
        if hits.count > 1, let chosen = Resolver.picking?.choose(hits.map(label), prompt: what) {
            return hits[hits.map(label).firstIndex(of: chosen)!]
        }
        if hits.isEmpty {
            throw ResolveError(
                .notFound, message: String(localized: .resolveNotFound(what, ref)),
                candidates: items.count <= 12 ? items.map(label) : [])
        }
        throw ResolveError(.notFound, message: String(localized: .resolveAmbiguous(what, ref)), candidates: hits.map(label))
    }

    public static func normalized(_ s: String) -> String {
        s.lowercased().filter { !$0.isWhitespace }
    }
}

extension Resolver {
    public func id(_ kind: ItemKind, _ ref: String, in course: CourseRef? = nil, parent: UUID? = nil) throws -> UUID {
        try named(kind, ref, in: course, parent: parent).id
    }

    // 이름은 사람에게 보이는 이름이다(`folio link`의 제목). 과목 안의 종류는 과목 코드를 붙이지 않는다.
    public func named(_ kind: ItemKind, _ ref: String, in course: CourseRef? = nil, parent: UUID? = nil) throws -> (id: UUID, name: String)
    {
        let ref = course?.local(ref) ?? ref
        func scoped() throws -> CourseRef {
            guard let course else { throw ResolveError(.usage, message: String(localized: .resolveNeedCourse(ref))) }
            return course
        }
        switch kind {
        case .course:
            let c = try self.course(ref)
            return (c.id, "\(c.code) \(c.course.title)")
        case .semester:
            let s = try semester(ref)
            return (s.id, s.folder?.name ?? s.source ?? s.id.uuidString)
        case .session:
            let c = try scoped()
            let s = try session(ref, in: c)
            return (s.id, c.file.title(of: s, calendar: ctx.calendar))
        case .exam: let e = try exam(ref, in: scoped()); return (e.id, e.title)
        case .unit: let u = try unit(ref, in: scoped()); return (u.id, u.title)
        case .assignment: let a = try assignment(ref, in: scoped()); return (a.id, a.title)
        case .gradeComponent: let g = try component(ref, in: scoped()); return (g.id, g.name)
        case .scoreEntry: let e = try score(ref, in: scoped()); return (e.id, e.title)
        case .material: let m = try material(ref, in: scoped()); return (m.id, m.path)
        case .problemSet: let p = try problemSet(ref, in: scoped()); return (p.id, p.title)
        case .note:
            let c = try scoped()
            let n = try note(ref, in: c)
            return (try noteID(of: n, ref, in: c), n.title)
        case .recording: let r = try recording(ref, in: scoped()); return (r.id, (r.file as NSString).lastPathComponent)
        case .letterGrade: let g = try letterGrade(ref); return (g.id, g.symbol)
        case .courseCode: let c = try code(ref); return (c.id, c.prefix)
        case .person: let p = try person(ref); return (p.id, p.name)
        case .category: let c = try category(ref); return (c.id, c.name)
        case .examPlanItem:
            let c = try scoped()
            let i = try planItemOrRemoved(ref, exam: parent, in: c)
            return (i.id, c.file.title(of: i))
        case .studyCard: let q = try card(ref, unit: parent, in: scoped()); return (q.id, q.front)
        case .problem: let p = try problem(ref, set: parent, in: scoped()); return (p.id, p.number)
        case .noteWidget: let w = try widget(ref, in: scoped()); return (w, w.uuidString)
        case .moveBatch:
            guard let id = UUID(uuidString: ref) else { throw ResolveError(.usage, message: String(localized: .resolveNotBatch(ref))) }
            return (id, id.uuidString)
        case .notePath: throw ResolveError(.usage, message: String(localized: .resolveKindNoName(kind.rawValue)))
        }
    }

    // `folio run`과 `action_run`은 필드가 어느 액션의 것인지 보지 않으므로, 지금 항목에 없는 이름은 뺀 항목에서도 찾는다.
    // 되살리기 밖의 계획 액션은 뺀 항목을 다시 막아서, 찾기를 넓혀도 그 액션들의 동작은 그대로다.
    public func planItemOrRemoved(_ ref: String, exam: UUID?, in c: CourseRef) throws -> ExamPlanItem {
        do {
            return try planItem(ref, exam: exam, in: c)
        } catch let error as ResolveError where error.kind == .notFound {
            guard let removed = try? planItem(ref, exam: exam, in: c, removed: true) else { throw error }
            return removed
        }
    }

    public func planItem(_ ref: String, exam: UUID?, in c: CourseRef, removed: Bool = false) throws -> ExamPlanItem {
        if let exam {
            guard let e = c.file.exams.first(where: { $0.id == exam }) else {
                throw ResolveError(.notFound, message: String(localized: .resolveNotFound(ItemKind.exam.noun, exam.uuidString)))
            }
            return try planItem(ref, in: e, course: c, removed: removed)
        }
        let items = c.file.exams.flatMap { e in e.plan.filter { $0.isRemoved == removed }.map { (e, $0) } }
        return try pick(
            ref, items, what: ItemKind.examPlanItem.noun, id: { $0.1.id }, names: { [c.file.title(of: $0.1)] },
            ref: { "\(c.code)/\($0.0.title) \(c.file.title(of: $0.1))" }
        ).1
    }

    public func card(_ ref: String, unit: UUID?, in c: CourseRef) throws -> StudyCard {
        let units = unit.map { id in c.file.units.filter { $0.id == id } } ?? c.file.units
        if let unit, units.isEmpty {
            throw ResolveError(.notFound, message: String(localized: .resolveNotFound(ItemKind.unit.noun, unit.uuidString)))
        }
        let cards = try units.flatMap { try c.store.loadCards(unit: $0.id).model.cards }
        return try pick(ref, cards, what: ItemKind.studyCard.noun, names: { [$0.front] }, ref: { $0.id.uuidString })
    }

    // 문제는 묶음 안의 번호로 부른다. 묶음 없이 부르면 과목의 모든 묶음에서 찾는다.
    public func problem(_ ref: String, set: UUID?, in c: CourseRef) throws -> Problem {
        let sets = set.map { id in c.file.problemSets.filter { $0.id == id } } ?? c.file.problemSets
        if let set, sets.isEmpty {
            throw ResolveError(.notFound, message: String(localized: .resolveNotFound(ItemKind.problemSet.noun, set.uuidString)))
        }
        let problems = sets.flatMap { s in s.problems.map { (s, $0) } }
        return try pick(
            ref, problems, what: ItemKind.problem.noun, id: { $0.1.id }, names: { [$0.1.number] },
            ref: { "\(c.code)/\($0.0.title) \($0.1.number)" }
        ).1
    }

    public func widget(_ ref: String, in c: CourseRef) throws -> UUID {
        guard let id = UUID(uuidString: ref) else { throw ResolveError(.usage, message: String(localized: .resolveNotWidget(ref))) }
        guard FileManager.default.fileExists(atPath: c.store.fileURL(NoteWidget.path(id)).path) else {
            throw ResolveError(.notFound, message: String(localized: .resolveNotFound(ItemKind.noteWidget.noun, id.uuidString)))
        }
        return id
    }

    public func noteID(_ ref: String, in c: CourseRef) throws -> UUID { try noteID(of: try note(ref, in: c), ref, in: c) }

    public func noteID(of n: NoteFile, _ ref: String, in c: CourseRef) throws -> UUID {
        guard let id = n.meta.id else {
            let path = c.store.coursePath(of: n.url) ?? ref
            throw ResolveError(.rule, message: String(localized: .resolveNoteNoId(path)), hints: ["folio note adopt \(c.code)/\(path)"])
        }
        return id
    }

    public func path(_ kind: ItemKind, _ ref: String, in course: CourseRef?) throws -> String {
        guard let course else { throw ResolveError(.usage, message: String(localized: .resolveNeedCourse(ref))) }
        guard kind.byPath else { throw ResolveError(.usage, message: String(localized: .resolveKindNoPath(kind.rawValue))) }
        let n = try note(course.local(ref), in: course)
        return course.store.coursePath(of: n.url) ?? ref
    }
}

extension Resolver {
    public func code(_ prefix: String) throws -> CourseCode {
        try pick(prefix, try ctx.catalog().codes, what: ItemKind.courseCode.noun, names: { [$0.prefix] }, ref: \.prefix)
    }

    public func person(_ name: String) throws -> Person {
        try pick(name, try ctx.catalog().people, what: ItemKind.person.noun, names: { [$0.name] }, ref: \.name)
    }

    public func category(_ name: String) throws -> FolioDomain.Category {
        try pick(name, try ctx.catalog().categories, what: "분류", names: { [$0.name] }, ref: \.name)
    }
}

extension Resolver {
    public func score(_ name: String, in c: CourseRef) throws -> ScoreEntry {
        let f = c.file
        return try pick(
            name, f.scores, what: ItemKind.scoreEntry.noun, names: { [f.name(of: $0.id) ?? $0.title] },
            ref: { "\(c.code)/\($0.title.isEmpty ? $0.id.uuidString : $0.title)" })
    }

    public func letterGrade(_ symbol: String) throws -> LetterGrade {
        try pick(symbol, try ctx.catalog().letterGrades, what: "성적", names: { [$0.symbol] }, ref: \.symbol)
    }
}

extension Resolver {
    // 앱이 놓은 항목은 제목을 저장하지 않으므로 대상에서 만든 이름("기말 03 증가 경로 정독")으로 찾는다. 뺀 항목은 되살리기만 찾는다.
    public func planItem(_ name: String, in exam: Exam, course c: CourseRef, removed: Bool = false) throws -> ExamPlanItem {
        try pick(
            name, exam.plan.filter { $0.isRemoved == removed }, what: ItemKind.examPlanItem.noun, names: { [c.file.title(of: $0)] },
            ref: { "\(c.code)/\(exam.title) \(c.file.title(of: $0))" })
    }
}

extension Resolver {
    // 이름으로 준 항목을 ID로 바꾼다. 과목을 먼저 찾아야 과목 안의 항목을 그 과목에서 찾는다.
    public func resolved(_ json: JSONValue, _ fields: [FieldSpec]) throws -> [String: JSONValue] {
        guard case .object(var o) = json else { throw ResolveError(.usage, message: String(localized: .resolveNotObject)) }
        var course: CourseRef?
        for f in fields.sorted(by: { ($0.ref == .course ? 0 : 1) < ($1.ref == .course ? 0 : 1) }) {
            if f.role == .new {
                if o[f.name] == nil { o[f.name] = .string(UUID().uuidString) }
                continue
            }
            guard let kind = f.ref, let v = o[f.name] else { continue }
            o[f.name] = try Self.strings(v) { s in
                if kind == .course {
                    let c = try self.course(s)
                    course = course ?? c
                    return c.id.uuidString
                }
                if kind.byPath { return try path(kind, s, in: course) }
                return UUID(uuidString: s) != nil ? s : try id(kind, s, in: course).uuidString
            }
        }
        return o
    }

    static func strings(_ v: JSONValue, _ f: (String) throws -> String) throws -> JSONValue {
        switch v {
        case .string(let s): .string(try f(s))
        case .array(let items): .array(try items.map { try strings($0, f) })
        default: v
        }
    }
}
