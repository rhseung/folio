import FolioDomain
import SwiftUI

// 정리 노트의 문제집 화면이다. 문제집이 없거나 다시 고르는 중이면 재료와 문제를 골라 만들고, 있으면 그 문제집의 페이지를 보인다.
// 과목 열 없이 칸 전체를 쓴다.
struct BookletView: View {
    @State private var model: BookletModel
    @Environment(\.goBack) private var goBack
    @Environment(\.openLink) private var openLink

    init(workspace: Workspace, course: LoadedCourse, noteId: UUID, kind: ProblemKind) {
        _model = State(initialValue: BookletModel(workspace: workspace, courseId: course.id, noteId: noteId, kind: kind))
    }

    var body: some View {
        Group {
            if !model.exists {
                ContentUnavailableView(String(localized: .noteCardsMissing), systemImage: "questionmark.folder")
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else if let sheet = model.sheet {
                SolveSheet(model: sheet, onClose: { _, _ in close() }, onRemake: model.edit)
            } else {
                builder
            }
        }
        .background(Theme.Palette.page)
        .courseAccent(model.accent)
    }

    var builder: some View {
        let sources = model.sources
        let rows = model.rows
        return Page(maxWidth: Theme.Size.solveSheet) {
            HStack(alignment: .top, spacing: Theme.Space.m) {
                PageHeader(title: model.title, subtitle: model.subtitle)
                Spacer(minLength: Theme.Space.m)
                Button(model.editing ? .commonCancel : .commonClose) { model.editing ? model.cancelEdit() : close() }
                    .keyboardShortcut(.cancelAction)
            }
            Block(String(localized: .bookletSources)) {
                Card {
                    ForEach(Array(sources.enumerated()), id: \.element.id) { i, source in
                        BookletPickRow(
                            title: source.title, detail: source.detail, isOn: source.isOn, last: i == sources.count - 1,
                            toggle: { model.toggle(source.source) },
                            trailing: {
                                Text(source.count).font(Theme.Typeface.caption).monospacedDigit()
                                    .foregroundStyle(Theme.Palette.textSecondary).lineLimit(1).fixedSize()
                            })
                    }
                }
            }
            if rows.isEmpty {
                EmptyCard(
                    systemImage: "doc.text.magnifyingglass", title: String(localized: .bookletEmpty),
                    detail: String(localized: .bookletEmptyDetail))
            } else {
                Block(String(localized: .bookletProblems), note: model.problemsNote(rows)) {
                    Card {
                        ForEach(Array(rows.enumerated()), id: \.element.id) { i, row in
                            BookletPickRow(
                                title: row.title, detail: row.detail, isOn: row.picked, last: i == rows.count - 1,
                                toggle: { model.toggle(row) },
                                trailing: {
                                    if row.translates { Badge(String(localized: .bookletEnglishPending)) }
                                    if let menu = row.menu {
                                        PageMenuButton { ProblemMenu(courseId: model.courseId, set: menu.set, problem: menu.problem) }
                                    }
                                }
                            )
                            .contextMenu {
                                if let menu = row.menu { ProblemMenu(courseId: model.courseId, set: menu.set, problem: menu.problem) }
                            }
                        }
                    }
                }
            }
            footer
        }
    }

    // 좁은 칸에서는 단추가 요약 아래로 내려간다.
    var footer: some View {
        FoldingRow {
            Text(model.notice ?? model.footer).font(Theme.Typeface.caption)
                .foregroundStyle(model.notice == nil ? Theme.Palette.textTertiary : Theme.Palette.warning)
        } control: {
            if model.building { ProgressView().controlSize(.small) }
            if model.asksToReplace { Button(.solveCollectionReplace) { model.replace() }.buttonStyle(.secondary) }
            Button(model.makeTitle) { Task { await model.make() } }.buttonStyle(.prominent).disabled(!model.canMake)
        }
    }

    // 닫으면 이 화면을 연 곳으로 돌아간다. 돌아갈 곳이 없으면(주소로 바로 연 문제집) 과목의 문제 페이지로 간다.
    func close() {
        if !goBack() { openLink(.course(model.courseId, page: .problems), course: model.courseId) }
    }
}

// 넣고 빼는 행이다. 표시와 글 어디를 눌러도 같고, 뺀 행은 글자가 물러난다.
private struct BookletPickRow<Trailing: View>: View {
    let title: String
    let detail: String
    let isOn: Bool
    let last: Bool
    let toggle: () -> Void
    @ViewBuilder var trailing: Trailing
    @Environment(\.accent) private var accent

    var body: some View {
        CardRow(last: last) {
            Button(action: toggle) {
                HStack(spacing: Theme.Space.m) {
                    LineIcon(symbol: isOn ? "checkmark.circle" : "circle", filled: isOn)
                        .foregroundStyle(isOn ? accent.color : Theme.Palette.textTertiary)
                    VStack(alignment: .leading, spacing: Theme.Space.xxs) {
                        StudyText(text: title, look: .title).lineLimit(1)
                            .foregroundStyle(isOn ? Theme.Palette.text : Theme.Palette.textTertiary)
                        if !detail.isEmpty {
                            StudyText(text: detail, look: .prose).font(Theme.Typeface.caption)
                                .foregroundStyle(Theme.Palette.textTertiary).lineLimit(1)
                        }
                    }
                    Spacer(minLength: 0)
                }
                .contentShape(.rect)
            }
            .buttonStyle(.pointing(.plain))
            .accessibilityAddTraits(isOn ? .isSelected : [])
            trailing
        }
    }
}
