import FolioDomain
import SwiftUI

// iPhone의 과목 탭이다. 행 끝에는 그 과목에서 가장 가까운 일 하나만 둔다.
struct SemesterCourseList: View {
    @Bindable var model: SemesterModel
    let semester: Semester
    @Environment(\.openLink) private var openLink
    @State private var addingCourse = false
    @State private var addingSemester = false
    @State private var showingTimetable = false
    @State private var showingInfo = false

    var body: some View {
        let courses = model.courses(in: semester)
        Page {
            VStack(alignment: .leading, spacing: Theme.Space.xs) {
                TitleMenu(title: semester.title) { semesters }
                if !courses.isEmpty { Text(.coursesCount(courses.count)).foregroundStyle(Theme.Palette.textSecondary) }
            }
            if let audio = model.audio { AudioTrimNotice(model: model, audio: audio) }
            VStack(alignment: .leading, spacing: Theme.Space.l) {
                if courses.isEmpty {
                    EmptyCard(
                        systemImage: CourseMark.defaultIcon, title: String(localized: .coursesEmpty),
                        detail: String(localized: .coursesEmptyDetail))
                    Button(.semesterCoursesAdd) { addingCourse = true }.buttonStyle(.prominent)
                } else {
                    Card {
                        ForEach(courses) { course in row(course, last: course.id == courses.last?.id) }
                    }
                }
                Card {
                    if semester.term != .credited {
                        pushRow(.semesterTimetable, symbol: "calendar") { showingTimetable = true }
                    }
                    pushRow(.coursesInfo, symbol: "info.circle", last: courses.isEmpty) { showingInfo = true }
                    if !courses.isEmpty {
                        ActionRow(title: String(localized: .semesterCoursesAdd), symbol: "plus", last: true) { addingCourse = true }
                    }
                }
            }
        }
        .navigationTitle(semester.title)
        .task(id: semester.id) { await model.refreshAudio() }
        .sheet(isPresented: $addingCourse) {
            AddCourseSheet(workspace: model.workspace, semester: semester) { if let id = $0 { openLink(.course(id)) } }
        }
        .sheet(isPresented: $addingSemester) {
            AddSemesterSheet(workspace: model.workspace) { if let id = $0 { openLink(AppLink(.semester, id)) } }
        }
        .sheet(isPresented: $showingTimetable) {
            SheetPage(title: String(localized: .semesterTimetable)) {
                Timetable(model: model, layout: model.timetable(semester), today: model.markedWeekday(semester)) {
                    open($0.id)
                } menu: {
                    CourseMenu(courseId: $0.id)
                }
            }
        }
        .sheet(isPresented: $showingInfo) {
            SheetPage(title: semester.title) { SemesterInfo(model: model, semester: semester, open: open) }
        }
    }

    @ViewBuilder var semesters: some View {
        ForEach(model.listedSemesters) { item in
            Button {
                openLink(AppLink(.semester, item.id))
            } label: {
                if item.id == semester.id { Label(item.title, systemImage: "checkmark") } else { Text(item.title) }
            }
        }
        Divider()
        Button(.rootAddSemester, systemImage: "plus") { addingSemester = true }
    }

    func open(_ course: UUID) {
        showingTimetable = false
        showingInfo = false
        openLink(.course(course))
    }

    func row(_ course: LoadedCourse, last: Bool) -> some View {
        Button {
            open(course.id)
        } label: {
            CardRow(last: last) {
                CourseMark(icon: course.file.course.icon, color: model.color(course))
                Text(course.title).font(Theme.Typeface.bodyStrong).lineLimit(1)
                Spacer(minLength: Theme.Space.s)
                trailing(course)
                RowChevron()
            }
            .contentShape(.rect)
        }
        .buttonStyle(.pointing(.plain))
        .contextMenu { CourseMenu(courseId: course.id) }
    }

    @ViewBuilder func trailing(_ course: LoadedCourse) -> some View {
        if model.isOver {
            if let grade = model.finalGrade(course) {
                Text(grade).foregroundStyle(Theme.Palette.textSecondary).sensitive()
            }
        } else if let nearest = model.nearest(course) {
            Text(nearest.text).font(Theme.Typeface.caption.weight(nearest.emphasized ? .semibold : .regular)).monospacedDigit()
                .foregroundStyle(nearest.color).lineLimit(1)
        }
    }

    func pushRow(_ title: LocalizedStringResource, symbol: String, last: Bool = false, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            CardRow(last: last) {
                LineIcon(symbol: symbol)
                Text(title).font(Theme.Typeface.bodyStrong)
                Spacer(minLength: Theme.Space.s)
                RowChevron()
            }
            .contentShape(.rect)
        }
        .buttonStyle(.pointing(.plain))
    }
}
