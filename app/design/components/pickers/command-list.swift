import FolioDomain
import SwiftUI

struct CommandList<ID: Hashable, Label: View>: View {
    let options: [SelectOption<ID>]
    var isSelected: (ID) -> Bool = { _ in false }
    let onSelect: (ID) -> Void
    var multiple = false
    var prompt = String(localized: .commonSearch)
    var flexible = false
    var onCreate: ((String) -> Void)?
    var createLabel: (String) -> String = { $0 }
    // 바깥에서 여닫으면 `label`을 단추로 감싸지 않는다. 단추 모양(`.secondary`)을 부르는 쪽이 정하게 하려는 것이다.
    var isPresented: Binding<Bool>?
    @ViewBuilder let label: Label
    @Environment(\.flatControls) private var flat
    @Environment(\.phoneShell) private var phone
    @State private var open = false
    @State private var query = ""
    @State private var highlighted: ID?
    @FocusState private var focused: Bool

    var filtered: [SelectOption<ID>] {
        let q = query.trimmingCharacters(in: .whitespaces)
        guard !q.isEmpty else { return options }
        return options.filter { o in [o.label, o.detail, o.section].contains { $0?.localizedCaseInsensitiveContains(q) == true } }
    }

    var creatable: String? {
        let q = query.trimmingCharacters(in: .whitespaces)
        guard onCreate != nil, !q.isEmpty, !options.contains(where: { $0.label.caseInsensitiveCompare(q) == .orderedSame }) else {
            return nil
        }
        return q
    }

    private var shown: Binding<Bool> { isPresented ?? $open }

    var body: some View {
        if let isPresented {
            label.popover(isPresented: isPresented, arrowEdge: phone ? nil : .bottom) {
                panel.environment(\.flatControls, false).presentationCompactAdaptation(.popover)
            }
        } else {
            Button {
                open.toggle()
            } label: {
                label
            }
            .buttonStyle(.pointing(.plain))
            .fixedSize(horizontal: !flexible && !flat, vertical: true)
            .popover(isPresented: $open, arrowEdge: phone ? nil : .bottom) {
                panel.environment(\.flatControls, false).presentationCompactAdaptation(.popover)
            }
        }
    }

    var panel: some View {
        let rows = filtered
        return VStack(spacing: 0) {
            HStack(spacing: Theme.Space.tight) {
                Image(systemName: "magnifyingglass").foregroundStyle(Theme.Palette.textTertiary)
                TextField(prompt, text: $query)
                    .textFieldStyle(.plain)
                    .focused($focused)
                    .onSubmit {
                        if let id = highlighted ?? rows.first?.id { choose(id) } else if let title = creatable { make(title) }
                    }
                    .onKeyPress(.downArrow) {
                        step(1, in: rows); return .handled
                    }
                    .onKeyPress(.upArrow) {
                        step(-1, in: rows); return .handled
                    }
            }
            .padding(Theme.Space.m)
            Theme.Palette.line.frame(height: 1)
            if let title = creatable {
                createRow(title)
                if !rows.isEmpty { Theme.Palette.lineSoft.frame(height: 1) }
            }
            if rows.isEmpty {
                if creatable == nil {
                    EmptyLine(String(localized: .designNoMatch)).padding(Theme.Space.m).frame(maxWidth: .infinity, alignment: .leading)
                }
            } else {
                ScrollViewReader { proxy in
                    ScrollView {
                        LazyVStack(alignment: .leading, spacing: 0) {
                            ForEach(Array(rows.enumerated()), id: \.element.id) { i, o in
                                if let section = o.section, i == 0 || rows[i - 1].section != section {
                                    Caption(section).padding(.horizontal, Theme.Space.m).padding(.top, Theme.Space.s).padding(
                                        .bottom, Theme.Space.xxs)
                                }
                                row(o).id(o.id)
                            }
                        }
                        .padding(.vertical, Theme.Space.xs)
                    }
                    .overflowFade(.vertical)
                    .onChange(of: highlighted) { _, id in if let id { proxy.scrollTo(id) } }
                }
                .frame(maxHeight: 340)
            }
        }
        .frame(width: 340)
        .font(Theme.Typeface.body)
        .onAppear {
            query = ""
            highlighted = options.first { isSelected($0.id) }?.id
            focused = true
        }
        .onChange(of: query) { highlighted = filtered.first?.id }
    }

    func row(_ o: SelectOption<ID>) -> some View {
        Button {
            choose(o.id)
        } label: {
            HStack(spacing: Theme.Space.s) {
                Image(systemName: "checkmark").font(Theme.Glyph.regular)
                    .opacity(isSelected(o.id) ? 1 : 0)
                VStack(alignment: .leading, spacing: Theme.Space.xxs) {
                    if o.isFile { FileName(o.label, lineLimit: 1) } else { Text(o.label).lineLimit(1) }
                    if let detail = o.detail {
                        Text(detail).font(Theme.Typeface.caption).foregroundStyle(Theme.Palette.textTertiary).lineLimit(1)
                    }
                }
                Spacer(minLength: 0)
                if let badge = o.badge { Badge(badge, tone: .accent) }
            }
            .padding(.leading, Theme.Space.m + CGFloat(o.depth) * Theme.Space.m)
            .padding(.trailing, Theme.Space.m)
            .padding(.vertical, Theme.Space.tight)
            .background(highlighted == o.id ? Theme.Palette.fill : .clear, in: .rect(cornerRadius: Theme.Radius.control))
            .padding(.horizontal, Theme.Space.xs)
            .contentShape(.rect)
        }
        .buttonStyle(.pointing(.plain))
        .disabled(o.isDisabled && !isSelected(o.id))
        .opacity(o.isDisabled && !isSelected(o.id) ? 0.45 : 1)
        .onHover { if $0 { highlighted = o.id } }
    }

    func createRow(_ title: String) -> some View {
        Button {
            make(title)
        } label: {
            HStack(spacing: Theme.Space.s) {
                Image(systemName: "plus").font(Theme.Glyph.regular)
                Text(createLabel(title)).lineLimit(1)
                Spacer(minLength: 0)
            }
            .foregroundStyle(.tint)
            .padding(.horizontal, Theme.Space.m)
            .padding(.vertical, Theme.Space.tight)
            .background(rowsEmpty ? Theme.Palette.fill : .clear, in: .rect(cornerRadius: Theme.Radius.control))
            .padding(Theme.Space.xs)
            .contentShape(.rect)
        }
        .buttonStyle(.pointing(.plain))
    }

    private var rowsEmpty: Bool { filtered.isEmpty }

    func make(_ title: String) {
        onCreate?(title)
        query = ""
        if !multiple { shown.wrappedValue = false }
    }

    func step(_ delta: Int, in rows: [SelectOption<ID>]) {
        guard !rows.isEmpty else { return }
        let i = highlighted.flatMap { id in rows.firstIndex { $0.id == id } } ?? (delta > 0 ? -1 : rows.count)
        highlighted = rows[min(max(i + delta, 0), rows.count - 1)].id
    }

    func choose(_ id: ID) {
        // 강조한 행에서 Return을 누르면 버튼을 거치지 않고 여기로 오므로, isDisabled 검사를 한 번 더 한다.
        if options.first(where: { $0.id == id })?.isDisabled == true, !isSelected(id) { return }
        onSelect(id)
        if !multiple { shown.wrappedValue = false }
    }
}
