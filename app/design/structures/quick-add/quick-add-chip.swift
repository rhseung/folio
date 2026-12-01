import FolioDomain
import SwiftUI

struct QuickAddChip: View {
    static let inset = Theme.Inset.control.leading
    let model: QuickAddModel
    let chip: QuickAddModel.Chip
    var row = false
    @State private var pickingDue = false
    @State private var pickingRepeat = false
    @State private var rule = AssignmentRepeat.weekly
    @Environment(\.screenRequests) private var requests

    var body: some View {
        Group {
            switch chip {
            case let .course(id): courseChip(id)
            case let .due(date): dueChip(date)
            case let .repeats(repeats): repeatsChip(repeats)
            case let .folder(name): folderChip(name)
            }
        }
        .task {
            let asked = requests.quickAdd
            switch chip {
            case .due where asked?.due == true:
                try? await Task.sleep(for: .seconds(0.6))
                pickingDue = true
            case let .repeats(repeats?) where asked?.repeats == true:
                try? await Task.sleep(for: .seconds(0.6))
                rule = repeats
                pickingRepeat = true
            default: break
            }
        }
    }

    private func courseChip(_ id: UUID?) -> some View {
        Menu {
            ForEach(model.courses, id: \.id) { c in
                Button {
                    model.pickCourse(c.id)
                } label: {
                    if c.id == id { Label(c.title, systemImage: "checkmark") } else { Text(c.title) }
                }
            }
        } label: {
            if row {
                value(id.flatMap { model.courseTitle($0) }) { if let id { CourseMark(model.workspace, id, inline: true) } }
            } else if let id, let title = model.courseTitle(id) {
                let accent = model.accent(id)
                label(fill: accent.read) {
                    CourseMark(model.workspace, id, inline: true)
                    Text(title).foregroundStyle(accent.ink)
                }
            } else if model.isDimmed(chip) {
                dimmed("book.closed", .quickAddChipCourse)
            } else {
                label(fill: Theme.Palette.dangerFill) {
                    Image(systemName: "exclamationmark.circle")
                    Text(.quickAddPickCourse)
                }
                .foregroundStyle(Theme.Palette.danger)
            }
        }
        .menuButton(indicator: .hidden)
        .fixedSize()
    }

    private func dueChip(_ date: Date?) -> some View {
        Button {
            pickingDue = true
        } label: {
            if row {
                value(date == nil ? nil : model.due(model.read))
            } else if model.isDimmed(chip) {
                dimmed("clock", .quickAddChipDue)
            } else {
                dueLabel(date)
            }
        }
        .buttonStyle(.pointing(.plain))
        .popover(isPresented: Binding(get: { pickingDue && !row }, set: { pickingDue = $0 }), arrowEdge: .bottom) {
            duePanel(date)
                .frame(width: 280)
                // popover는 열릴 때의 높이를 제안하므로, 첫 날짜를 골라 아래에 지우기 버튼이 생기면 높이가 모자란다.
                .fixedSize(horizontal: false, vertical: true)
        }
        // 좁은 창의 popover는 시트로 바뀌지만 뒤늦게 잰 높이를 따라 커지지 않아 달력 아래가 잘린다.
        .sheet(isPresented: Binding(get: { pickingDue && row }, set: { pickingDue = $0 })) {
            QuickAddDueSheet(model: model, date: date, repeats: repeating)
        }
    }

    private var repeating: Binding<Bool> {
        Binding(
            get: { model.parsed?.repeats != nil },
            set: { on in
                if on, model.parsed?.due == nil { model.pickDue(model.newDue) }
                model.pickRepeats(on ? .weekly : nil)
            })
    }

    private func duePanel(_ date: Date?) -> some View {
        VStack(alignment: .leading, spacing: Theme.Space.m) {
            DatePanel(date: Binding(get: { date ?? model.newDue }, set: { model.pickDue($0) }))
            Divider()
            Toggle(String(localized: .quickAddRepeatToggle), isOn: repeating)
            if date != nil {
                Button(String(localized: .quickAddClearDue), role: .destructive) {
                    model.pickDue(nil)
                    pickingDue = false
                }
                .buttonStyle(.ghost)
            }
        }
        .padding(Theme.Space.l)
    }

    private func dueLabel(_ date: Date?) -> some View {
        label(fill: Theme.Palette.readDue) {
            Image(systemName: "clock")
            if let date, let parsed = model.parsed, let text = model.due(parsed) {
                Text(text).foregroundStyle(model.overdue(date) ? Theme.Palette.danger : Theme.Palette.readDueInk)
            } else {
                Text(.quickAddAddDue)
            }
        }
        .foregroundStyle(Theme.Palette.readDueInk)
        .monospacedDigit()
    }

    private func repeatsChip(_ repeats: AssignmentRepeat?) -> some View {
        Menu {
            RepeatMenuItems(
                selection: repeats, custom: repeats.map { !AssignmentRepeat.presets.contains($0) } ?? false,
                pick: { model.pickRepeats($0) },
                customize: {
                    rule = repeats ?? .weekly
                    if repeats == nil { model.pickRepeats(rule) }
                    pickingRepeat = true
                })
        } label: {
            if row {
                value(repeats?.label)
            } else if model.isDimmed(chip) {
                dimmed("repeat", .quickAddChipRepeat)
            } else {
                label(fill: Theme.Palette.readDue) {
                    Image(systemName: "repeat")
                    Text(repeats?.label ?? "")
                }
                .foregroundStyle(Theme.Palette.readDueInk)
            }
        }
        .menuButton(indicator: .hidden)
        .fixedSize()
        .popover(isPresented: $pickingRepeat, arrowEdge: .bottom) {
            Card {
                RepeatRuleRows(
                    rule: Binding(
                        get: { rule },
                        set: {
                            rule = $0; model.pickRepeats($0)
                        }), dueWeekday: model.dueWeekday, last: true)
            }
            .padding(Theme.Space.l)
            .frame(width: 360)
            // popover는 마지막에 받은 높이를 제안한다. 개월로 바꿨다가 주로 돌아오면 요일 줄이 더 낮은 높이에 눌려 행이
            // 카드 가장자리 밖으로 넘쳤다.
            .fixedSize(horizontal: false, vertical: true)
        }
    }

    private func folderChip(_ name: String?) -> some View {
        let current = model.kind
        return Menu {
            Section(String(localized: .quickAddKind)) {
                ForEach(model.kinds, id: \.self) { kind in
                    Button {
                        model.renumber(kind: kind, number: current?.number ?? 1)
                    } label: {
                        if kind == current?.kind { Label(kind.prefix, systemImage: "checkmark") } else { Text(kind.prefix) }
                    }
                }
            }
            Menu(String(localized: .quickAddNumber)) {
                ForEach(1...20, id: \.self) { n in
                    Button {
                        model.renumber(kind: current?.kind ?? .homework, number: n)
                    } label: {
                        if n == current?.number { Label(String(n), systemImage: "checkmark") } else { Text(String(n)) }
                    }
                }
            }
        } label: {
            if row {
                value(name)
            } else if let name {
                label(fill: Theme.Palette.readFolder) {
                    Image(systemName: "folder")
                    Text(verbatim: name)
                }
                .foregroundStyle(Theme.Palette.readFolderInk)
            } else {
                dimmed("folder", .quickAddChipFolder)
            }
        }
        .menuButton(indicator: .hidden)
        .fixedSize()
    }

    private func value<Mark: View>(_ text: String?, @ViewBuilder mark: () -> Mark = { EmptyView() }) -> some View {
        HStack(spacing: Theme.Space.s) {
            mark()
            if let text {
                Text(text).foregroundStyle(Theme.Palette.text)
            } else {
                Text(.componentSheetUnset).foregroundStyle(Theme.Palette.textTertiary)
            }
        }
        .lineLimit(1)
        .contentShape(TouchTarget())
    }

    private func dimmed(_ icon: String, _ title: LocalizedStringResource) -> some View {
        label(fill: Theme.Palette.text.opacity(Theme.Opacity.wash)) {
            Image(systemName: icon)
            Text(title)
        }
        .foregroundStyle(Theme.Palette.textTertiary)
    }

    private func label<Content: View>(fill: Color, @ViewBuilder _ content: () -> Content) -> some View {
        HStack(spacing: Theme.Space.tight) { content() }
            .font(Theme.Typeface.caption)
            .lineLimit(1)
            .chip(fill: fill)
            #if os(iOS)
        .padding(.vertical, Theme.Space.s)
        .contentShape(.rect)
            #endif
    }
}
