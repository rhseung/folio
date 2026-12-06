import SwiftUI

// 모델과, 주면 그 모델이 생각하는 정도를 한 칩에서 고른다. 팝오버는 모델 목록과 단계 목록을 나란히 두어 두 값을 한 번 열어
// 함께 고르게 한다. 그래서 줄을 눌러도 팝오버를 닫지 않는다. `reset`이 있으면 아래에 기본 모델로 돌아가는 줄이 생긴다.
struct ModelMenu<Level: Hashable>: View {
    @Binding var selection: String
    let options: [ModelOption]
    var modelTitle: String?
    // 아직 고른 모델이 없을 때 칩에 보이는 글이다.
    var placeholder: String?
    var level: Binding<Level>?
    var levels: [(value: Level, label: String)] = []
    var levelTitle: String?
    // 지금 고른 모델이 받지 않는 단계는 흐리게 두고 누르지 못하게 한다.
    var levelEnabled: (Level) -> Bool = { _ in true }
    var reset: (label: String, value: String)?
    var tinted = false
    var compact = false
    @State private var open = false
    @State private var hovered: String?
    @Environment(\.phoneShell) private var phone

    var chosen: ModelOption? { options.first { $0.id == selection } }
    var chosenLevel: String? { level.flatMap { l in levels.first { $0.value == l.wrappedValue }?.label } }

    var body: some View {
        Button {
            open.toggle()
        } label: {
            chip
        }
        .buttonStyle(.pointing(.plain))
        .fixedSize()
        .accessibilityLabel([chosen?.name ?? selection, chosenLevel].compactMap { $0 }.joined(separator: ", "))
        .popover(isPresented: $open, arrowEdge: phone ? nil : .bottom) {
            panel.presentationCompactAdaptation(.popover)
        }
    }

    @ViewBuilder var chip: some View {
        let label = HStack(spacing: Theme.Space.xs) {
            if let chosen {
                logo(chosen, size: Theme.Size.logo).padding(.trailing, Theme.Space.xxs)
            }
            Text(chosen?.name ?? (selection.isEmpty ? placeholder ?? selection : selection)).lineLimit(1)
            if let chosenLevel { Text(chosenLevel).foregroundStyle(Theme.Palette.textSecondary).lineLimit(1) }
            Image(systemName: "chevron.down").font(Theme.Glyph.small).foregroundStyle(Theme.Palette.textTertiary)
                .accessibilityHidden(true)
        }
        if compact {
            label.font(Theme.Typeface.caption)
                .foregroundStyle(tinted ? AnyShapeStyle(.tint) : AnyShapeStyle(Theme.Palette.textSecondary))
                .contentShape(.rect)
                // 줄의 가운데는 글자 상자의 가운데라 아래 내림 자리만큼 글자가 위로 떠 보인다. 옆의 아이콘과 맞추려고 대문자 높이
                // (12pt 글자에서 약 8.5pt)의 가운데, 즉 baseline에서 4pt 위를 가운데로 삼는다.
                .alignmentGuide(VerticalAlignment.center) { $0[.firstTextBaseline] - Theme.Space.xs }
        } else {
            label.font(Theme.Typeface.body).foregroundStyle(Theme.Palette.text).chip()
        }
    }

    var panel: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .top, spacing: 0) {
                column(modelTitle) {
                    ForEach(options) { option in
                        row(
                            option.id, selected: option.id == selection, pick: { selection = option.id },
                            content: {
                                logo(option, size: Theme.Size.smallIcon)
                                VStack(alignment: .leading, spacing: Theme.Space.xxs) {
                                    Text(option.name).lineLimit(1)
                                    if let detail = option.detail {
                                        Text(detail).font(Theme.Typeface.caption).foregroundStyle(Theme.Palette.textTertiary).lineLimit(1)
                                    }
                                }
                            })
                    }
                }
                if let level {
                    Theme.Palette.lineSoft.frame(width: 1).padding(.vertical, Theme.Space.s)
                    column(levelTitle) {
                        ForEach(levels.indices, id: \.self) { i in
                            row(
                                "level-\(i)", selected: levels[i].value == level.wrappedValue, enabled: levelEnabled(levels[i].value),
                                pick: { level.wrappedValue = levels[i].value },
                                content: {
                                    Image(systemName: Self.gauge(i, of: levels.count)).foregroundStyle(Theme.Palette.textSecondary)
                                        .accessibilityHidden(true)
                                    Text(levels[i].label).lineLimit(1)
                                })
                        }
                    }
                }
            }
            .fixedSize()
            if let reset {
                Theme.Palette.lineSoft.frame(height: 1)
                Button {
                    selection = reset.value
                } label: {
                    Text(reset.label)
                        .foregroundStyle(selection == reset.value ? Theme.Palette.textTertiary : Theme.Palette.textSecondary)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.horizontal, Theme.Space.m)
                        .padding(.vertical, Theme.Space.s)
                        .contentShape(.rect)
                }
                .buttonStyle(.pointing(.plain))
                .disabled(selection == reset.value)
            }
        }
        .font(Theme.Typeface.body)
        .fixedSize()
    }

    func column(_ title: String?, @ViewBuilder rows: () -> some View) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            if let title {
                Caption(title).padding(.horizontal, Theme.Space.m).padding(.top, Theme.Space.s).padding(.bottom, Theme.Space.xxs)
            }
            rows()
        }
        .padding(.vertical, Theme.Space.xs)
    }

    func row(
        _ id: String, selected: Bool, enabled: Bool = true, pick: @escaping () -> Void, @ViewBuilder content: () -> some View
    ) -> some View {
        Button(action: pick) {
            HStack(spacing: Theme.Space.s) {
                // 고른 줄은 `isSelected`로 읽으므로 체크 표시는 VoiceOver에서 뺀다. 숨긴 줄의 표시도 자리를 지켜야 줄의 글자가 맞는다.
                Image(systemName: "checkmark").font(Theme.Glyph.regular).opacity(selected ? 1 : 0).accessibilityHidden(true)
                content()
                Spacer(minLength: 0)
            }
            .padding(.horizontal, Theme.Space.m)
            .padding(.vertical, Theme.Space.tight)
            .frame(minHeight: phone ? Theme.Size.touchTarget : nil)
            .background(hovered == id && enabled ? Theme.Palette.fill : .clear, in: .rect(cornerRadius: Theme.Radius.control))
            .padding(.horizontal, Theme.Space.xs)
            .contentShape(.rect)
        }
        .buttonStyle(.pointing(.plain))
        .disabled(!enabled)
        .opacity(enabled ? 1 : Theme.Opacity.disabled)
        .onHover { hovered = $0 ? id : (hovered == id ? nil : hovered) }
        .accessibilityAddTraits(selected ? .isSelected : [])
    }

    // 로고는 모델 이름 옆에만 놓이므로 VoiceOver는 이름만 읽는다.
    @ViewBuilder func logo(_ option: ModelOption, size: CGFloat) -> some View {
        Group {
            if let logo = option.logo {
                Image(decorative: logo).resizable()
            } else {
                Image(systemName: "cpu").resizable().accessibilityHidden(true)
            }
        }
        .scaledToFit()
        .frame(width: size, height: size)
    }

    // 단계의 차례를 계기판 바늘로 보인다. SF Symbols에 있는 바늘 자리는 다섯 개뿐이라 가장 가까운 것을 고른다.
    static func gauge(_ index: Int, of count: Int) -> String {
        let marks = [0, 33, 50, 67, 100]
        let percent = count > 1 ? index * 100 / (count - 1) : 0
        let mark = marks.min { abs($0 - percent) < abs($1 - percent) } ?? 0
        return "gauge.with.dots.needle.\(mark)percent"
    }
}

extension ModelMenu where Level == Never {
    init(
        selection: Binding<String>, options: [ModelOption], placeholder: String? = nil, reset: (label: String, value: String)? = nil,
        tinted: Bool = false, compact: Bool = false
    ) {
        self.init(
            selection: selection, options: options, placeholder: placeholder, level: nil, reset: reset, tinted: tinted, compact: compact)
    }
}
