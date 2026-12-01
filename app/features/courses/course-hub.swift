import FolioDomain
import SwiftUI

// iPhone의 과목 첫 화면이다. Mac의 과목 열과 개요를 합쳐 급한 것, 구역, 최근 강의 순으로 둔다.
struct CourseHub: View {
    @Environment(\.accent) private var accent
    @Environment(\.openLink) private var openLink
    @Bindable var model: CourseModel
    let course: LoadedCourse
    @State private var showingInfo = false

    var body: some View {
        let file = course.file
        let unclassified = model.unclassified(file)
        Page {
            PageHeader(title: course.title, subtitle: model.scheduleLine(file))
                .environment(\.pageSection, PageSection(eyebrow: course.codeLine(model.workspace), tint: accent.ink))
            VStack(spacing: Theme.Space.l) {
                OverdueAssignments(workspace: model.workspace, course: course.id)
                if !unclassified.isEmpty {
                    NoticeCard(
                        title: String(localized: .courseUnclassifiedNotice(unclassified.count)),
                        detail: String(localized: .courseUnclassifiedDetail), systemImage: "tray.fill"
                    ) {
                        Button(.courseReviewMaterials) { model.section = .materials }.buttonStyle(.secondary)
                    }
                }
                urgent(file)
                sections(file)
            }
            recent(file)
            rooms
        }
        .sheet(isPresented: $showingInfo) {
            SheetPage(title: String(localized: .courseTabOverview)) { CourseInfo(model: model, course: course) }
        }
        .confirming($model.pending)
    }

    @ViewBuilder func urgent(_ file: CourseFile) -> some View {
        let assignments = model.hubAssignments(file)
        let exam = model.nextExam(file)
        if !assignments.isEmpty || exam != nil {
            Card {
                ForEach(assignments) { a in
                    CardRow(last: a.id == assignments.last?.id && exam == nil) {
                        AssignmentStatusMenu(status: a.status, tint: accent.color, size: Theme.Size.tile) { model.setStatus(a, $0) }
                        RowTitle(title: a.title, detail: String(localized: .courseHubAssignment))
                        Spacer(minLength: Theme.Space.s)
                        if let due = model.dueText(a) {
                            Text(due.text).font(Theme.Typeface.caption.weight(.semibold)).monospacedDigit().foregroundStyle(due.color)
                                .lineLimit(1)
                        }
                    }
                    .opens { model.section = .assignments }
                    .contextMenu { AssignmentMenu(courseId: course.id, assignmentId: a.id) }
                }
                if let exam {
                    Button {
                        openLink(AppLink(.exam, exam.exam.id), course: course.id)
                    } label: {
                        CardRow(last: true) {
                            LineIcon(symbol: "flag")
                            RowTitle(title: exam.exam.title, detail: model.date(exam.start))
                            Spacer(minLength: Theme.Space.s)
                            Text(DateTimeText.dday(days: model.days(to: exam.start))).font(Theme.Typeface.caption.weight(.semibold))
                                .monospacedDigit()
                                .foregroundStyle(DdayBadge.heat(model.days(to: exam.start), model.workspace.settings.urgency))
                            RowChevron()
                        }
                        .contentShape(.rect)
                    }
                    .buttonStyle(.pointing(.plain))
                }
            }
        }
    }

    func sections(_ file: CourseFile) -> some View {
        Card {
            ForEach(CourseTab.sections) { tab in
                row(tab.title, symbol: tab.symbol, trailing: model.hubTrailing(tab, file: file)) { model.section = tab.pages[0] }
            }
            row(CourseTab.overview.title, symbol: "info.circle", trailing: nil, last: true) { showingInfo = true }
        }
    }

    func row(
        _ title: String, symbol: String, trailing: (text: String, warning: Bool)?, last: Bool = false, action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            CardRow(last: last) {
                LineIcon(symbol: symbol).foregroundStyle(accent.color)
                Text(title).font(Theme.Typeface.bodyStrong)
                Spacer(minLength: Theme.Space.s)
                if let trailing {
                    Text(trailing.text).font(Theme.Typeface.caption.weight(trailing.warning ? .semibold : .regular)).monospacedDigit()
                        .foregroundStyle(trailing.warning ? Theme.Palette.warning : Theme.Palette.textTertiary)
                }
                RowChevron()
            }
            .contentShape(.rect)
        }
        .buttonStyle(.pointing(.plain))
    }

    @ViewBuilder func recent(_ file: CourseFile) -> some View {
        let sessions = model.recent(file)
        if !sessions.isEmpty {
            Block(String(localized: .courseRecent)) {
                Card {
                    ForEach(sessions) { session in
                        Button {
                            openLink(AppLink(.session, session.id), course: course.id)
                        } label: {
                            CardRow(last: session.id == sessions.last?.id) {
                                VStack(alignment: .leading, spacing: 0) {
                                    Text(model.recentTitle(session, in: file)).font(Theme.Typeface.bodyStrong).lineLimit(1)
                                    Text(model.recentDetail(session, in: file)).font(Theme.Typeface.caption).lineLimit(1)
                                        .foregroundStyle(
                                            model.missesNote(session, in: file) ? Theme.Palette.danger : Theme.Palette.textTertiary)
                                }
                                Spacer(minLength: Theme.Space.s)
                                RowChevron()
                            }
                            .contentShape(.rect)
                        }
                        .buttonStyle(.pointing(.plain))
                        .contextMenu { SessionMenu(courseId: course.id, sessionId: session.id, openNote: model.show(note:)) }
                    }
                }
            }
        }
    }

    @ViewBuilder var rooms: some View {
        let rooms = model.lmsRooms
        if !rooms.isEmpty {
            Block(String(localized: .rootNavLms)) {
                Card {
                    ForEach(rooms, id: \.classroom.id) { room in
                        row(
                            room.classroom.title, symbol: "building.columns", trailing: model.waiting(room.waiting),
                            last: room.classroom.id == rooms.last?.classroom.id
                        ) {
                            openLink(.lms(.classroom(room.classroom.id)))
                        }
                    }
                }
            }
        }
    }
}
