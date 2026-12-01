import FolioCore
import FolioDomain
import SwiftUI

struct SemesterPeriod: View {
    let model: SemesterModel
    let semester: Semester

    var body: some View {
        Block(String(localized: .semesterPeriod)) {
            Card {
                FormRow(label: String(localized: .semesterStart)) { dateChip(semester, \.start) }
                FormRow(label: String(localized: .semesterEnd)) { dateChip(semester, \.end) }
                FormRow(label: String(localized: .semesterMidtermWeek), detail: String(localized: .semesterMidtermWeekDetail)) {
                    examWeek(semester, \.midtermWeek, fallback: semester.defaultExamWeeks?.midterm)
                }
                FormRow(label: String(localized: .semesterFinalWeek), last: true) {
                    examWeek(semester, \.finalWeek, fallback: semester.defaultExamWeeks?.final)
                }
            }
        }
    }

    func examWeek(_ semester: Semester, _ key: WritableKeyPath<Semester, Int?>, fallback: Int?) -> some View {
        Select(
            selection: Binding(get: { semester[keyPath: key] ?? fallback }, set: { model.setWeek(semester, key, to: $0) }),
            options: model.weekOptions(semester, fallback: fallback))
    }

    func dateChip(_ semester: Semester, _ key: WritableKeyPath<Semester, LocalDate?>) -> some View {
        let binding = Binding<Date>(get: { model.date(semester, key) }, set: { model.setDate(semester, key, to: $0) })
        return Group {
            if semester[keyPath: key] == nil {
                Button(.semesterDateSet) { binding.wrappedValue = .now }.buttonStyle(.ghost)
            } else {
                DateChip(selection: binding, showsTime: false)
            }
        }
    }
}
