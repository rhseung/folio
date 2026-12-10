import FolioActions
import FolioDomain
import Foundation
import Observation

@MainActor @Observable
final class EditCourseModel {
    let workspace: Workspace
    let course: LoadedCourse
    var title: String
    var codes: [UUID]
    var number: String
    var credits: Double?
    var mode: GradingMode
    var people: [UUID]
    var categories: [UUID]
    var color: String
    var icon: String?
    var reviews: Bool
    var sharingApproved: Bool
    var schedule: [ClassTime]
    var retakeOf: UUID?
    var plansRetake: Bool
    var retakeYear: Int
    var retakeTerm: Term
    var retakeCode: String

    init(workspace: Workspace, course: LoadedCourse) {
        self.workspace = workspace
        self.course = course
        let c = course.file.course
        title = c.title
        codes = c.codes
        number = c.number
        credits = c.credits
        mode = c.gradingMode
        people = c.instructorIds
        categories = c.categoryIds
        color = c.color
        icon = c.icon
        reviews = c.reviews != false
        sharingApproved = c.sharingApproved == true
        schedule = c.schedule
        retakeOf = c.retakeOf
        plansRetake = c.retake != nil
        retakeYear = c.retake?.year ?? workspace.calendar.component(.year, from: workspace.now) + 1
        retakeTerm = c.retake?.term ?? workspace.semesters.first { $0.id == c.semesterId }?.term ?? .fall
        retakeCode = c.retake?.code ?? ""
    }

    private var retake: RetakePlan? {
        let code = retakeCode.trimmingCharacters(in: .whitespaces)
        return plansRetake ? RetakePlan(year: retakeYear, term: retakeTerm, code: code.isEmpty ? nil : code) : nil
    }

    // 이 과목이 다시 듣는 처음 과목으로 고를 수 있는 과목이다. 다른 학기의 과목만 내놓는다.
    var retakeOptions: [(UUID?, String)] {
        let own = course.file.course.semesterId
        let others = workspace.allCourses.filter { $0.id != course.id && $0.semesterId != own }.sorted { $0.title < $1.title }
        return [(UUID?.none, String(localized: .courseEditRetakeNone))]
            + others.map { c in
                let term = workspace.semesters.first { $0.id == c.semesterId }?.title
                return (Optional(c.id), term.map { String(localized: .courseEditRetakeOption(c.title, $0)) } ?? c.title)
            }
    }

    var showsRetakeOf: Bool { retakeOptions.count > 1 }
    var retakeTerms: [(Term, String)] { Term.ordered.map { ($0, $0.label) } }

    var draft: Course {
        var c = course.file.course
        c.codes = codes
        c.sharingApproved = sharingApproved ? true : nil
        return c
    }

    var folder: String? { workspace.folderName(title: title, codes: codes, number: number) }

    private var update: CourseSet? {
        credits.map {
            CourseSet(
                course: course.id,
                [
                    .credits($0), .gradingMode(mode), .instructors(people), .categories(categories),
                    .color(color), .icon(icon), .schedule(schedule), .reviews(reviews), .sharingApproved(sharingApproved),
                    .retakeOf(retakeOf), .retake(retake),
                ])
        }
    }

    private var refusal: String? { update.flatMap { workspace.refusal($0) } }

    var canSave: Bool { update != nil && folder != nil && refusal == nil }

    var note: String? {
        guard let folder else { return String(localized: .courseEditNeedsFolder) }
        if let refusal { return refusal }
        let current = course.store.url.lastPathComponent
        return folder == current ? nil : String(localized: .courseEditRenames(current, folder))
    }

    private var scheduleUpdate: CourseSet { CourseSet(course: course.id, [.schedule(schedule)]) }

    var timesNote: String? { workspace.refusal(scheduleUpdate) }

    var codeDetail: String? { codes.count > 1 ? String(localized: .courseEditCrossListed) : nil }

    var codeOptions: [(UUID, String)] {
        codes.map { id in (id, workspace.catalog.codes.first { $0.id == id }?.prefix ?? "?") }
    }

    func makeMain(_ id: UUID) {
        codes.removeAll { $0 == id }
        codes.insert(id, at: 0)
    }

    var peopleOptions: [SelectOption<UUID>] {
        workspace.catalog.people.sorted { $0.name < $1.name }.map {
            SelectOption(id: $0.id, label: $0.name, detail: [$0.role.label, $0.email].filter { !$0.isEmpty }.joined(separator: ", "))
        }
    }

    var peoplePlaceholder: String {
        workspace.catalog.people.isEmpty ? String(localized: .courseEditAddPeopleFirst) : String(localized: .designPick)
    }

    var showsSharing: Bool { workspace.requirementCatalog.categories.contains { $0.maxSharedCredits != nil } }

    func confirm() -> Bool {
        guard let update else { return false }
        let c = course.file.course
        if title != c.title || codes != c.codes || number != c.number {
            guard
                workspace.run(
                    CourseRename(
                        course: course.id, title: .changed(c.title, title), codes: .changed(c.codes, codes),
                        number: .changed(c.number, number))) != nil
            else { return false }
        }
        workspace.run(update)
        return true
    }

    func confirmSchedule() {
        workspace.run(scheduleUpdate)
    }
}
