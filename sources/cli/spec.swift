import ArgumentParser
import FolioActions
import FolioCore
import FolioDomain
import FolioStorage
import Foundation

extension Resolver {
    func parse<T: CLIText>(_ text: String, in course: CourseRef?) throws -> T { try T(cli: text, self, in: course) }
}

// 파일이나 항목 이름에는 콜론이 들 수 있지만 그 뒤의 숫자에는 들지 않으므로 마지막 콜론에서 나눈다.
private func pair(_ text: String, _ error: @autoclosure () -> String) throws -> (String, String) {
    guard let i = text.lastIndex(of: ":") else { throw CLIError(exit: .usage, message: error()) }
    return (String(text[..<i]), String(text[text.index(after: i)...]))
}

private func scoped(_ course: CourseRef?, _ text: String) throws -> CourseRef {
    guard let course else { throw ResolveError.needCourse(text) }
    return course
}

extension SessionMaterial: CLIText {
    init(cli text: String, _ r: Resolver, in course: CourseRef?) throws {
        let c = try scoped(course, text)
        let (name, pages) = try pair(text, String(localized: .sessionProgressFormat(text)))
        let bounds = pages.split(separator: "-", omittingEmptySubsequences: false).map { Int($0) }
        guard (1...2).contains(bounds.count), let first = bounds.first ?? nil, let last = bounds.last ?? nil else {
            throw CLIError(exit: .usage, message: String(localized: .sessionProgressFormat(text)))
        }
        self.init(materialId: try r.material(c.local(name), in: c).id, firstPage: first, lastPage: last)
    }
}

extension AttendanceCap: CLIText {
    init(cli text: String, _ r: Resolver, in course: CourseRef?) throws {
        let (n, grade) = try pair(text, String(localized: .componentPolicyBadPair(text)))
        guard let absences = Int(n) else { throw CLIError(exit: .usage, message: String(localized: .componentPolicyBadAbsences(text))) }
        self.init(absences: absences, maxGrade: try r.letterGrade(grade).id)
    }
}

extension GradeCutoff: CLIText {
    init(cli text: String, _ r: Resolver, in course: CourseRef?) throws {
        let (grade, n) = try pair(text, String(localized: .componentPolicyBadPair(text)))
        guard let min = Double(n) else { throw CLIError(exit: .usage, message: String(localized: .componentPolicyBadMinScore(text))) }
        self.init(grade: try r.letterGrade(grade).id, minScore: min)
    }
}

extension LateRule: CLIText {
    init(cli text: String, _ r: Resolver, in course: CourseRef?) throws {
        let parts = text.split(separator: ":", omittingEmptySubsequences: false)
        let days = parts.count == 2 ? Int(parts[1]) : nil
        guard (1...2).contains(parts.count), let percent = Double(parts[0]), parts.count == 1 || days != nil else {
            throw CLIError(exit: .usage, message: String(localized: .lateRuleFormat(text)))
        }
        self.init(percentPerDay: percent, days: days)
    }

    var cliText: String { percentPerDay.formatted() + (days.map { ":\($0)" } ?? "") }

    var summary: String { acceptsLate ? cliText : String(localized: .lateRuleNotAccepted(cliText)) }
}

extension StudentProgram: CLIText {
    init(cli text: String, _ r: Resolver, in course: CourseRef?) throws {
        let parts = text.split(separator: ":", maxSplits: 1).map(String.init)
        guard parts.count == 2, let kind = StudentProgram.Kind(rawValue: parts[0]) else {
            throw CLIError(
                exit: .usage, message: String(localized: .requirementSetBadProgram(text)),
                hints: [
                    String(localized: .requirementSetProgramKinds) + StudentProgram.Kind.allCases.map(\.rawValue).joined(separator: ", ")
                ])
        }
        self.init(codeId: try r.code(parts[1]).id, kind: kind)
    }
}

extension AssignmentSave.Score: CLIText {
    init(cli text: String, _ r: Resolver, in course: CourseRef?) throws {
        let c = try scoped(course, text)
        let (target, value) = text.firstIndex(of: ":").map { (String(text[..<$0]), String(text[text.index(after: $0)...])) } ?? (nil, text)
        let parts = value.split(separator: "/").compactMap { Double($0) }
        guard parts.count == 2 else { throw CLIError(exit: .usage, message: String(localized: .assignmentSetScoreFormat(text))) }
        self.init(component: try target.map { try r.component($0, in: c).id }, score: parts[0], max: parts[1])
    }
}

extension Complete {
    static func ref(_ kind: ItemKind) -> CompletionKind {
        switch kind {
        case .course: .custom(courses)
        case .semester: .custom(semesters)
        case .session: sessions
        case .exam: exams
        case .unit: units
        case .assignment: assignments
        case .gradeComponent: components
        case .material: materials
        case .problemSet: problemSets
        case .note, .notePath: notes
        case .scoreEntry, .noteWidget, .recording, .examPlanItem, .studyCard, .problem, .letterGrade, .courseCode, .person, .category,
            .moveBatch, .historyEntry:
            .default
        }
    }
}

@discardableResult
func perform<A: Action>(spec action: A, _ options: GlobalOptions, ctx: ActionContext, read: JSONValue? = nil) throws -> ActionContext {
    let spec = A.spec
    if let record = Built.record { record(A.command, try JSONValue(action)) }
    let confirm = spec.asks(action) ? spec.confirm.map { spec.render($0, action, ctx: ctx) } : nil
    let before = spec.effect == .creates ? nil : spec.render(spec.done, action, ctx: ctx)
    let result = try perform(
        action, options, ctx: ctx, done: before ?? spec.render(spec.done, action, ctx: ctx), confirm: confirm, read: read)
    if spec.undoable, !options.json, let batch = result.made { say(String(localized: .performUndoHint(batch.uuidString)).styled(.dim)) }
    return result
}

func readJSONFile<T: Decodable>(_ type: T.Type, _ path: String) throws -> T {
    let data: Data
    if path == "-" {
        data = FileHandle.standardInput.readDataToEndOfFile()
    } else {
        guard let read = try? Data(contentsOf: URL(filePath: absolute(path))) else {
            throw CLIError(exit: .usage, message: String(localized: .importUnreadable(path)))
        }
        data = read
    }
    do {
        return try JSONDecoder.folio.decode(T.self, from: data)
    } catch let e as DecodingError {
        throw CLIError(exit: .usage, message: String(localized: .importBadFormat(path, RunCommand.describe(e))))
    }
}
