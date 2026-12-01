import FolioDomain
import SwiftUI

// iPhone의 학기 정보 시트다. 과목 목록에 없는 것(학기 통계, 시험 일정, 최종 성적, 기간)을 모은다.
struct SemesterInfo: View {
    @Bindable var model: SemesterModel
    let semester: Semester
    let open: (UUID) -> Void
    @State private var confirmingSource = false
    @State private var viewing: AdminFile?

    var body: some View {
        let courses = model.courses(in: semester)
        VStack(alignment: .leading, spacing: Theme.Space.xl) {
            StatGroup(items: model.stats(semester))
            if semester.term == .credited { source } else { exams(courses) }
            if !courses.isEmpty { grades(courses) }
            if semester.term != .credited { SemesterPeriod(model: model, semester: semester) }
            files
        }
        .onAppear { model.loadSource() }
        .sheet(item: $viewing) { AdminFileSheet(workspace: model.workspace, url: $0.url) }
    }

    @ViewBuilder func exams(_ courses: [LoadedCourse]) -> some View {
        let exams = model.exams(of: courses)
        if !exams.isEmpty {
            Block(String(localized: .semesterExams)) {
                Card {
                    ForEach(exams, id: \.exam.id) { item in
                        Button {
                            open(item.course.id)
                        } label: {
                            CardRow(last: item.exam.id == exams.last?.exam.id) {
                                CourseMark(icon: item.course.file.course.icon, color: model.color(item.course))
                                RowTitle(title: item.exam.title, detail: model.examLine(item))
                                Spacer(minLength: Theme.Space.s)
                                if let days = model.daysLeft(item) {
                                    Text(DateTimeText.dday(days: days)).font(Theme.Typeface.caption.weight(.semibold))
                                        .foregroundStyle(DdayBadge.heat(days, model.urgency))
                                } else {
                                    Text(.commonEnded).font(Theme.Typeface.caption).foregroundStyle(Theme.Palette.textTertiary)
                                }
                                RowChevron()
                            }
                            .contentShape(.rect)
                        }
                        .buttonStyle(.pointing(.plain))
                    }
                }
            }
        }
    }

    func grades(_ courses: [LoadedCourse]) -> some View {
        Block(String(localized: .semesterFinalGrades)) {
            Card {
                ForEach(courses) { item in
                    CardRow(last: item.id == courses.last?.id) {
                        CourseMark(icon: item.file.course.icon, color: model.color(item))
                        RowTitle(title: item.title, detail: model.credits(item))
                        Spacer(minLength: Theme.Space.s)
                        Select(selection: grade(of: item), options: model.gradeOptions(item)).sensitive(.control)
                    }
                }
            }
        }
    }

    func grade(of item: LoadedCourse) -> Binding<UUID?> {
        Binding(get: { item.file.course.finalGrade }, set: { model.setFinalGrade($0, of: item.file.course) })
    }

    var source: some View {
        Card {
            FormRow(label: String(localized: .semesterSource), detail: model.sourceRefusal ?? model.sourceFolder, last: true) {
                InlineField(String(localized: .semesterSourceExample), text: $model.source)
                Button(.commonSave) { confirmingSource = true }.buttonStyle(.ghost).disabled(!model.canSaveSource)
            }
        }
        .confirmationDialog(model.sourceConfirmation(), isPresented: $confirmingSource) {
            Button(.commonSave) { model.saveSource() }
        }
    }

    @ViewBuilder var files: some View {
        let files = model.adminFiles(semester)
        if !files.isEmpty {
            Block(String(localized: .semesterAdmin)) {
                Card {
                    ForEach(files, id: \.self) { url in
                        Button {
                            viewing = AdminFile(url: url)
                        } label: {
                            CardRow(last: url == files.last) {
                                LineIcon(symbol: "doc")
                                FileName(url.lastPathComponent)
                                Spacer(minLength: Theme.Space.s)
                                RowChevron()
                            }
                            .contentShape(.rect)
                        }
                        .buttonStyle(.pointing(.plain))
                    }
                }
            }
        }
    }
}
