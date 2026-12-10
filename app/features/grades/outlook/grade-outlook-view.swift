import FolioDomain
import SwiftUI

// 성적 화면의 아래쪽 블록들이다. 성적별 비교, 재수강, 장학금, 앞으로 할 일의 차례로 선다.
struct GradeOutlookView: View {
    @State private var model: GradeOutlookModel

    init(workspace: Workspace) {
        _model = State(initialValue: GradeOutlookModel(workspace: workspace))
    }

    var body: some View {
        Group {
            WhatIfBlock(model: model)
            RetakeBlock(lines: model.retakes)
            ScholarshipBlock(model: model, lines: model.scholarships)
            AgendaBlock(groups: model.agenda, leaves: model.leaves)
        }
        .sheet(item: $model.editing) { ScholarshipSheet(model: $0) }
        .confirming($model.pending)
    }
}

private struct WhatIfBlock: View {
    @Bindable var model: GradeOutlookModel

    var body: some View {
        let options = model.whatIfOptions
        let lines = model.whatIf
        if !options.isEmpty {
            Block(
                title: String(localized: .gradesWhatIf), note: String(localized: .gradesWhatIfNote),
                trailing: { Select(selection: $model.whatIfCourse, options: options) },
                content: {
                    Card {
                        CardRow {
                            Text(.gradesWhatIfGrade).lineLimit(1).frame(maxWidth: .infinity, alignment: .leading)
                            cell(String(localized: .gradesWhatIfTerm))
                            cell(String(localized: .gradesWhatIfTotal))
                            cell(String(localized: .gradesPercentile))
                        }
                        .font(Theme.Typeface.label)
                        .foregroundStyle(Theme.Palette.textTertiary)
                        ForEach(Array(lines.enumerated()), id: \.element.id) { i, line in
                            CardRow(last: i == lines.count - 1) {
                                // 배지는 숫자 열 아래의 줄에 둔다. 같은 줄에 두면 좁은 폭에서 숫자 열을 밀어낸다.
                                VStack(alignment: .leading, spacing: Theme.Space.xs) {
                                    HStack(spacing: Theme.Space.s) {
                                        Text(line.grade).fontWeight(.semibold)
                                        Spacer(minLength: 0)
                                        cell(line.term)
                                        cell(line.total)
                                        cell(line.percentile)
                                    }
                                    // 배지를 쓰지 않고 글로 적는다. 줄마다 배지가 둘씩 붙으면 숫자보다 배지가 먼저 읽힌다.
                                    if let note = line.note {
                                        Text(note).font(Theme.Typeface.caption)
                                            .foregroundStyle(line.failing == nil ? Theme.Palette.textTertiary : Theme.Palette.danger)
                                    }
                                }
                            }
                        }
                    }
                    .sensitive(.block)
                })
        }
    }

    func cell(_ text: String) -> some View {
        Text(text).monospacedDigit().frame(width: Theme.Size.numberColumn, alignment: .trailing)
    }
}

private struct RetakeBlock: View {
    let lines: [GradeOutlookModel.RetakeLine]

    var body: some View {
        if !lines.isEmpty {
            Block(String(localized: .gradesRetake), note: String(localized: .gradesRetakeNote)) {
                Card {
                    ForEach(Array(lines.enumerated()), id: \.element.id) { i, line in
                        FormRow(
                            label: line.title, detail: line.warning ?? line.detail, warns: line.warning != nil, last: i == lines.count - 1
                        ) {
                            VStack(alignment: .trailing, spacing: Theme.Space.xxs) {
                                HStack(spacing: Theme.Space.s) {
                                    Text(line.before).foregroundStyle(Theme.Palette.textSecondary)
                                    Image(systemName: "arrow.right").font(Theme.Glyph.small).foregroundStyle(Theme.Palette.textTertiary)
                                        .accessibilityLabel(Text(.gradesRetakeBecomes))
                                    Text(line.after).fontWeight(.semibold)
                                }
                                .font(Theme.Typeface.figureSmall)
                                Text(line.afterDetail).font(Theme.Typeface.caption).foregroundStyle(Theme.Palette.textTertiary)
                            }
                        }
                    }
                }
                .sensitive(.block)
            }
        }
    }
}

private struct ScholarshipBlock: View {
    let model: GradeOutlookModel
    let lines: [GradeOutlookModel.ScholarshipLine]

    var body: some View {
        Block(
            title: String(localized: .gradesScholarships), note: nil,
            trailing: { Button(.gradesScholarshipAdd, systemImage: "plus") { model.add() }.buttonStyle(.ghost) },
            content: {
                Card {
                    if lines.isEmpty { CardRow(last: true) { EmptyLine(String(localized: .gradesScholarshipsEmpty)) } }
                    ForEach(Array(lines.enumerated()), id: \.element.id) { i, line in
                        let closes = i == lines.count - 1
                        CardRow(last: closes && line.terms.isEmpty) {
                            VStack(alignment: .leading, spacing: Theme.Space.xxs) {
                                Text(line.scholarship.name).fontWeight(.semibold)
                                Text(line.rule).font(Theme.Typeface.caption).foregroundStyle(Theme.Palette.textSecondary)
                            }
                            .frame(maxWidth: .infinity, alignment: .leading)
                            Text(line.failures).font(Theme.Typeface.caption).foregroundStyle(
                                line.tone == .plain ? Theme.Palette.textSecondary : line.tone.foreground
                            ).lineLimit(1)
                            Image(systemName: "chevron.right").font(Theme.Glyph.small).foregroundStyle(Theme.Palette.textTertiary)
                                .accessibilityHidden(true)
                        }
                        .opens { model.edit(line) }
                        .accessibilityAddTraits(.isButton)
                        .accessibilityHint(Text(.commonEdit))
                        .contextMenu {
                            Button(.commonEdit) { model.edit(line) }
                            Button(.commonDelete, role: .destructive) { model.remove(line) }
                        }
                        ForEach(Array(line.terms.enumerated()), id: \.element.id) { j, term in
                            CardRow(last: closes && j == line.terms.count - 1) {
                                VStack(alignment: .leading, spacing: Theme.Space.xxs) {
                                    Text(term.title)
                                    Text(term.detail).font(Theme.Typeface.caption).foregroundStyle(Theme.Palette.textTertiary)
                                        .monospacedDigit()
                                }
                                .padding(.leading, Theme.Space.l)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                Text(term.verdict).font(Theme.Typeface.caption).foregroundStyle(
                                    term.tone == .plain ? Theme.Palette.textSecondary : term.tone.foreground
                                )
                                .multilineTextAlignment(.trailing)
                            }
                        }
                    }
                }
                .sensitive(.block)
            })
    }
}

private struct AgendaBlock: View {
    let groups: [GradeOutlookModel.AgendaGroup]
    let leaves: String?

    var body: some View {
        if !groups.isEmpty || leaves != nil {
            Block(String(localized: .gradesAgenda)) {
                Card {
                    if let leaves { CardRow(last: groups.isEmpty) { Text(leaves).frame(maxWidth: .infinity, alignment: .leading) } }
                    ForEach(Array(groups.enumerated()), id: \.element.id) { i, group in
                        CardRow(last: i == groups.count - 1) {
                            VStack(alignment: .leading, spacing: Theme.Space.xs) {
                                Text(group.title).fontWeight(.semibold)
                                ForEach(group.lines, id: \.self) { line in
                                    Text(line).foregroundStyle(Theme.Palette.textSecondary)
                                }
                            }
                            .frame(maxWidth: .infinity, alignment: .leading)
                        }
                    }
                }
            }
        }
    }
}
