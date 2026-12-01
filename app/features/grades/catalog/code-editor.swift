import FolioDomain
import SwiftUI

struct CodeEditor: View {
    let model: CodesModel
    @Environment(\.openLink) private var openLink
    @Binding var code: CourseCode
    let programs: [String]
    let courses: [UUID]
    let remove: @MainActor () -> Void

    @Environment(\.dismiss) private var dismiss
    @Environment(\.phoneShell) private var phone

    var body: some View {
        if phone { sheet } else { popover }
    }

    private var sheet: some View {
        let records = model.courses(using: courses)
        return VStack(alignment: .leading, spacing: Theme.Space.l) {
            SheetHeader(title: code.prefix) {
                EmptyView()
            } trailing: {
                Button(.commonDone, systemImage: "checkmark") { dismiss() }.buttonStyle(.glassCircleProminent)
            }
            Card {
                FormRow(label: String(localized: .codesFieldPrefix)) {
                    InlineField("EC", text: $code.prefix)  // strings: data, a code prefix
                }
                FormRow(label: String(localized: .codesFieldDepartment)) {
                    InlineField(String(localized: .codesFieldDepartmentExample), text: $code.department)
                }
                FormRow(label: String(localized: .codesFieldProgram)) {
                    Select(selection: $code.program, options: programs.map { ($0, CodesModel.programTitle($0)) })
                }
                FormRow(label: String(localized: .codesFieldSource), last: true) {
                    InlineField(String(localized: .codesFieldSourceExample), text: $code.source)
                }
            }
            if !records.isEmpty {
                Block(String(localized: .codesUsedBy(records.count))) {
                    Card {
                        ForEach(records) { c in
                            CardRow(last: c.id == records.last?.id) {
                                CourseMark(model.workspace, c.id)
                                RowTitle(title: c.title, detail: model.semesterTitle(c))
                                Spacer(minLength: Theme.Space.s)
                                RowChevron()
                            }
                            .opens {
                                dismiss()
                                openLink(.course(c.id), course: c.id)
                            }
                        }
                    }
                }
            }
            let refusal = model.removal(code.id)
            Button(role: .destructive) {
                dismiss()
                remove()
            } label: {
                Card {
                    CardRow(last: true) {
                        Text(.commonDelete).foregroundStyle(refusal == nil ? Theme.Palette.danger : Theme.Palette.textTertiary)
                            .frame(maxWidth: .infinity)
                    }
                }
                .contentShape(.rect)
            }
            .buttonStyle(.pointing(.plain)).disabled(refusal != nil)
            if let refusal { Text(refusal).font(Theme.Typeface.caption).foregroundStyle(Theme.Palette.textTertiary) }
        }
        .padding(Theme.Space.l)
        .font(Theme.Typeface.body)
        .foregroundStyle(Theme.Palette.text)
        .fittedSheet()
    }

    @ViewBuilder private var popover: some View {
        let records = model.courses(using: courses)
        VStack(alignment: .leading, spacing: Theme.Space.m) {
            if !records.isEmpty {
                VStack(alignment: .leading, spacing: Theme.Space.xxs) {
                    Caption(String(localized: .codesUsedBy(records.count)))
                    ScrollView {
                        VStack(alignment: .leading, spacing: 0) {
                            ForEach(records) { c in
                                Button {
                                    openLink(.course(c.id), course: c.id)
                                } label: {
                                    HStack(spacing: Theme.Space.s) {
                                        CourseMark(model.workspace, c.id, inline: true)
                                        Text(c.title).lineLimit(1)
                                        Spacer(minLength: Theme.Space.s)
                                        Text(model.semesterTitle(c) ?? "").font(Theme.Typeface.caption).foregroundStyle(
                                            Theme.Palette.textTertiary)
                                    }
                                    .padding(.vertical, Theme.Space.tight)
                                    .contentShape(.rect)
                                }
                                .buttonStyle(.pointing(.plain))
                                .help(Text(.commonOpenNamed(c.title)))
                            }
                        }
                    }
                    .overflowFade(.vertical)
                    .frame(maxHeight: Theme.Size.popoverList)
                    .fixedSize(horizontal: false, vertical: true)
                }
                Divider()
            }
            Grid(alignment: .leading, horizontalSpacing: Theme.Space.m, verticalSpacing: Theme.Space.s) {
                GridRow {
                    Text(.codesFieldPrefix)
                    TextField("EC", text: $code.prefix)  // strings: data, a code prefix
                        .pill(width: Theme.Size.prefixField, alignment: .leading)
                }
                GridRow {
                    Text(.codesFieldDepartment)
                    TextField(String(localized: .codesFieldDepartmentExample), text: $code.department).pill(width: nil, alignment: .leading)
                }
                GridRow {
                    Text(.codesFieldProgram)
                    Select(selection: $code.program, options: programs.map { ($0, CodesModel.programTitle($0)) })
                }
                GridRow {
                    Text(.codesFieldSource)
                    TextField(String(localized: .codesFieldSourceExample), text: $code.source).pill(width: nil, alignment: .leading)
                }
            }
            HStack {
                Spacer()
                let refusal = model.removal(code.id)
                Button(.commonDelete, role: .destructive, action: remove).buttonStyle(.ghost).disabled(refusal != nil)
                    .help(refusal ?? String(localized: .codesRemoveHelp))
            }
        }
        .padding(Theme.Space.l)
        .frame(width: Theme.Size.popover)
    }
}
