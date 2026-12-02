import FolioDomain
import Foundation
import Observation

@MainActor @Observable
final class PeopleModel {
    let workspace: Workspace
    var query = ""
    var selection: UUID?
    var removing: Person?
    // 새 사람의 링크는 목록이 저장된 뒤에야 풀리므로, 저장될 때까지 기다렸다가 연다.
    var opening: UUID?

    var openable: UUID? { opening.flatMap { id in workspace.catalog.people.contains { $0.id == id } ? id : nil } }

    var emailPrompt: String { workspace.settings.school.staffMailPrompt }

    init(workspace: Workspace) { self.workspace = workspace }

    func shown(in catalog: Catalog) -> UUID? {
        selection.flatMap { id in catalog.people.contains { $0.id == id } ? id : nil }
            ?? catalog.people.min(by: Self.listOrder)?.id
    }

    func groups(in catalog: Catalog) -> [(role: PersonRole, people: [Person])] {
        let people = catalog.people
            .filter { query.isEmpty || $0.name.localizedCaseInsensitiveContains(query) || $0.email.localizedCaseInsensitiveContains(query) }
            .sorted(by: Self.listOrder)
        return PersonRole.allCases.compactMap { role in
            let group = people.filter { $0.role == role }
            return group.isEmpty ? nil : (role, group)
        }
    }

    var emptyList: String { String(localized: query.isEmpty ? .peopleEmpty : .peopleNoMatch) }

    var taughtCount: [UUID: Int] {
        Dictionary(workspace.allCourses.flatMap(\.instructorIds).map { ($0, 1) }, uniquingKeysWith: +)
    }

    func taught(by id: UUID) -> [(course: Course, semester: Semester?)] {
        workspace.allCourses.filter { $0.instructorIds.contains(id) }
            .map { (course: $0, semester: workspace.semester(of: $0)) }
            .sorted { ($0.semester?.order ?? 0, $1.course.title) > ($1.semester?.order ?? 0, $0.course.title) }
    }

    func mail(_ p: Person) -> URL? { workspace.mailURL(to: p.email) }

    func name(_ p: Person) -> String { p.name.isEmpty ? String(localized: .peopleUnnamed) : p.name }

    func subtitle(_ p: Person) -> String {
        let n = taught(by: p.id).count
        return ([p.role.label] + (n == 0 ? [] : [String(localized: .peopleTaughtCount(n))])).joined(separator: ", ")
    }

    func removalMessage(_ p: Person) -> String {
        let n = taught(by: p.id).count
        return String(localized: n == 0 ? .peopleRemoveNoCourses : .peopleRemoveCourses(n))
    }

    func opens(_ course: UUID) -> Bool { workspace.course(course) != nil }

    // iPhone은 주소가 가리키는 사람만 보인다. 지운 사람을 가리키면 다른 사람으로 넘어가지 않는다.
    func picked(_ id: UUID?, in catalog: Catalog) -> UUID? {
        id.flatMap { id in catalog.people.contains { $0.id == id } ? id : nil }
    }

    @discardableResult func add(to catalog: inout Catalog) -> UUID {
        let person = Person(device: workspace.device, at: .now, name: String(localized: .peopleNewName))
        catalog.people.append(person)
        selection = person.id
        query = ""
        return person.id
    }

    func remove(_ person: Person, from catalog: inout Catalog) {
        catalog.people.removeAll { $0.id == person.id }
        selection = nil
    }

    private static func listOrder(_ a: Person, _ b: Person) -> Bool { (a.role.order, a.name) < (b.role.order, b.name) }
}

extension PersonRole: CaseIterable {
    public static let allCases: [PersonRole] = [.professor, .lecturer, .assistant]

    var label: String {
        switch self {
        case .professor: String(localized: .roleProfessor)
        case .lecturer: String(localized: .roleLecturer)
        case .assistant: String(localized: .roleAssistant)
        }
    }

    var order: Int { Self.allCases.firstIndex(of: self) ?? 0 }
}
