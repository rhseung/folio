import FolioDomain
import SwiftUI

enum Screen: Hashable {
    case today, plan, grades, requirements, people, codes, settings, whatsNew, history, lms, more
    case semester(UUID)
    case course(UUID)
    case missing

    init(_ entry: Navigator.Entry) {
        let link = entry.link
        switch link.kind {
        case .today: self = .today
        case .plan: self = .plan
        case .grades: self = .grades
        case .requirements: self = .requirements
        case .people, .person: self = .people
        case .codes: self = .codes
        case .settings: self = .settings
        case .whatsNew: self = .whatsNew
        case .history: self = .history
        case .lms: self = .lms
        case .more: self = .more
        case .semester: self = link.id.map(Screen.semester) ?? .missing
        case .course, .session, .unit, .note, .noteCards, .booklet, .material, .assignment, .exam, .card, .problemSet, .recording:
            self = entry.course.map(Screen.course) ?? .missing
        }
    }

    var link: AppLink? {
        switch self {
        case .today: .place(.today)
        case .plan: .place(.plan)
        case .grades: .place(.grades)
        case .requirements: .place(.requirements)
        case .people: .place(.people)
        case .codes: .place(.codes)
        case .settings: .place(.settings)
        case .whatsNew: .place(.whatsNew)
        case .history: .place(.history)
        case .lms: .place(.lms)
        case .more: .place(.more)
        case .semester(let id): AppLink(.semester, id)
        case .course(let id): .course(id)
        case .missing: nil
        }
    }
}
