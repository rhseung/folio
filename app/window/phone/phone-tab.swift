import FolioDomain

enum PhoneTab: String, Hashable, CaseIterable {
    case today, lms, courses, more, search

    static let places: [PhoneTab] = [.today, .lms, .courses, .more]

    // 항목을 바깥에서 열 때 들어갈 탭이다.
    static func home(of screen: Screen) -> PhoneTab {
        switch screen {
        case .today: .today
        case .lms: .lms
        case .semester, .course, .missing: .courses
        case .more, .plan, .grades, .requirements, .people, .codes, .settings, .whatsNew, .history: .more
        }
    }

    // 이 화면을 여는 링크는 어느 탭에서 눌러도 그 탭으로 간다. 다른 화면은 누른 탭에 쌓인다.
    static func root(of screen: Screen) -> PhoneTab? {
        switch screen {
        case .today: .today
        case .lms: .lms
        case .more: .more
        case .semester, .course, .missing, .plan, .grades, .requirements, .people, .codes, .settings, .whatsNew, .history: nil
        }
    }
}
