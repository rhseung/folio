import FolioDomain
import SwiftUI

struct ExamList: View {
    @Environment(\.accent) private var accent
    @Environment(\.openLink) private var openLink
    @Bindable var model: ExamsModel
    let coming: [Exam]
    let past: [Exam]

    var body: some View {
        Page {
            PageHeader(
                title: String(localized: .examsTitle),
                subtitle: coming.isEmpty && past.isEmpty ? nil : model.subtitle(coming: coming.count, past: past.count))
            if coming.isEmpty && past.isEmpty {
                EmptyCard(systemImage: "flag", title: String(localized: .examsEmptySubtitle), detail: String(localized: .examsEmpty))
            }
            if !coming.isEmpty {
                Block(String(localized: .examsComing)) {
                    Card { ForEach(coming) { row($0, symbol: "flag", line: model.listLine($0), last: $0.id == coming.last?.id) } }
                }
            }
            if !past.isEmpty {
                Block(String(localized: .examsPast)) {
                    Card {
                        ForEach(past) { row($0, symbol: "checkmark.circle", line: model.pastLine($0), last: $0.id == past.last?.id) }
                    }
                }
            }
            Button(.examsAdd) { model.add() }.buttonStyle(.prominent)
        }
    }

    func row(_ exam: Exam, symbol: String, line: String, last: Bool) -> some View {
        Button {
            openLink(AppLink(.exam, exam.id), course: model.course.id)
        } label: {
            CardRow(last: last) {
                LineIcon(symbol: symbol).foregroundStyle(past.contains(exam) ? Theme.Palette.textSecondary : accent.color)
                RowTitle(title: exam.title, detail: line)
                Spacer(minLength: Theme.Space.s)
                if let start = exam.start, coming.contains(exam) {
                    let days = model.days(to: start)
                    Text(DateTimeText.dday(days: days)).font(Theme.Typeface.caption.weight(.semibold)).monospacedDigit()
                        .foregroundStyle(model.urgencyColor(days)).fixedSize()
                }
                RowChevron()
            }
            .contentShape(.rect)
        }
        .buttonStyle(.pointing(.plain))
        .contextMenu { ExamMenu(courseId: model.course.id, examId: exam.id, host: .own, summary: .some(model.notes[exam.id])) }
    }
}
