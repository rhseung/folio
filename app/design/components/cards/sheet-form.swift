import FolioDomain
import SwiftUI

struct SheetForm<Rows: View>: View {
    @Environment(\.dismiss) private var dismiss
    let title: String
    let confirm: String
    var isDisabled = false
    var note: String?
    var carded = true
    var width: CGFloat = 460
    var deleteTitle: String?
    var onDelete: (() -> Void)?
    var mark: CourseMark?
    var cancel: String?
    var step: String?
    var cancellable = true
    var stretches = false
    // 시트가 아니라 화면에 둔 폼(풀기 고르기)은 닫을 시트가 없으므로 취소가 이 동작을 부르고, 좁은 칸에서는 폭을 줄인다.
    var onCancel: (() -> Void)?
    @ViewBuilder var rows: Rows
    let onConfirm: () -> Void
    @Environment(\.sheetRoom) private var room
    @Environment(\.sheetWidthRoom) private var widthRoom
    @Environment(\.accent) private var accent
    @Environment(\.phoneShell) private var phone
    @State private var rowsHeight: CGFloat = 0
    @State private var chrome: CGFloat = 0
    @State private var sheetHeight: CGFloat = 0
    @State private var nudge: CGFloat = 0

    var body: some View {
        // 화면에 둔 폼은 시트가 아니므로 iPhone에서도 그 화면의 배치를 따른다.
        if phone, onCancel == nil { phoneSheet } else { window }
    }

    private var phoneSheet: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Theme.Space.l) {
                form
                if let note {
                    Text(note).font(Theme.Typeface.caption).foregroundStyle(Theme.Palette.textTertiary)
                        .padding(.horizontal, Theme.Space.l)
                }
                if let deleteTitle, let onDelete {
                    Button(role: .destructive, action: onDelete) {
                        Card {
                            CardRow(last: true) {
                                Text(deleteTitle).foregroundStyle(Theme.Palette.danger).frame(maxWidth: .infinity)
                            }
                        }
                        .contentShape(.rect)
                    }
                    .buttonStyle(.pointing(.plain))
                }
            }
            .padding(.horizontal, Theme.Space.l)
            .padding(.vertical, Theme.Space.s)
            .onGeometryChange(for: CGFloat.self) {
                $0.size.height
            } action: {
                rowsHeight = $0
            }
        }
        .scrollBounceBehavior(.basedOnSize)
        .scrollEdgeEffectHidden(true, for: .top)
        .foregroundStyle(Theme.Palette.text)
        .safeAreaBar(edge: .top, spacing: 0) {
            SheetHeader(title: title, mark: mark, step: step) {
                if cancellable { Button(cancel ?? String(localized: .commonCancel)) { dismiss() }.buttonStyle(.glass) }
            } trailing: {
                Button(confirm, action: onConfirm).buttonStyle(.glassProminent)
                    .tint(accent == .gray ? Color.accentColor : accent.fill).disabled(isDisabled)
            }
            .font(Theme.Typeface.body)
            .padding(.horizontal, Theme.Space.l)
            .padding(.vertical, Theme.Space.l)
            // 시트 안에서는 시스템의 가장자리 흐림이 그려지지 않아 지나가는 글자가 제목과 겹친다.
            .background {
                LinearGradient(
                    stops: [
                        .init(color: Theme.Palette.page, location: 0), .init(color: Theme.Palette.page, location: 0.7),
                        .init(color: Theme.Palette.page.opacity(0), location: 1),
                    ], startPoint: .top, endPoint: .bottom
                )
                .ignoresSafeArea(edges: .top)
            }
            .onGeometryChange(for: CGFloat.self) {
                $0.size.height
            } action: {
                chrome = $0
            }
        }
        .keyboardDismissal()
        .font(Theme.Typeface.body)
        .environment(\.sheetRoom, nil)
        .onGeometryChange(for: CGFloat.self) {
            $0.size.height + $0.safeAreaInsets.top
        } action: {
            sheetHeight = $0
        }
        .presentationDetents([.height(wanted + nudge)])
        // 시트가 올라오는 동안 바뀐 높이는 무시될 때가 있고 언제 다 올라오는지 알 수 없어, 원하는 높이가 될 때까지 다른 값으로 다시 준다.
        .task(id: wanted) {
            for delay in [450, 450, 700, 1200] {
                try? await Task.sleep(for: .milliseconds(delay))
                guard !Task.isCancelled, sheetHeight < wanted - Theme.Space.xl * 2 else { continue }
                nudge = nudge == 0 ? 1 : 0
            }
        }
        .presentationDragIndicator(.visible)
        .presentationBackground(Theme.Palette.page)
    }

    private var wanted: CGFloat { max(rowsHeight + chrome, Theme.Size.rowHeight * 4) }

    private var window: some View {
        VStack(alignment: .leading, spacing: Theme.Space.l) {
            HStack(spacing: Theme.Space.s) {
                if let mark { mark }
                Text(title).font(Theme.Typeface.columnTitle).lineLimit(1)
                if let step {
                    Spacer(minLength: Theme.Space.s)
                    Text(step).font(Theme.Typeface.caption).foregroundStyle(Theme.Palette.textTertiary).monospacedDigit().fixedSize()
                }
            }
            if let room {
                let viewport = max(room - chrome, Self.leastRows)
                ScrollView {
                    form.onGeometryChange(for: CGFloat.self) {
                        $0.size.height
                    } action: {
                        rowsHeight = $0
                    }
                }
                .scrollBounceBehavior(.basedOnSize)
                .overflowFade(.vertical)
                .frame(minHeight: 0, idealHeight: min(rowsHeight, viewport), maxHeight: min(rowsHeight, viewport))
                .environment(\.textAreaRoom, viewport)
            } else {
                form
            }
            if let note {
                Text(note).font(Theme.Typeface.caption).foregroundStyle(Theme.Palette.textTertiary).padding(.horizontal, Theme.Space.m)
            }
            HStack {
                if let deleteTitle, let onDelete {
                    Button(deleteTitle, role: .destructive, action: onDelete).buttonStyle(.pointing(.bordered)).foregroundStyle(
                        Theme.Palette.danger)
                }
                Spacer()
                if cancellable {
                    Button(cancel ?? String(localized: .commonCancel)) { if let onCancel { onCancel() } else { dismiss() } }
                        .keyboardShortcut(.cancelAction)
                }
                Button(confirm, action: onConfirm).buttonStyle(.prominent).keyboardShortcut(.defaultAction).disabled(isDisabled)
            }
        }
        #if os(macOS)
        .onExitCommand(perform: cancellable ? nil : onConfirm)
        #endif
        .padding(Theme.Space.xl)
        .onGeometryChange(for: CGFloat.self) {
            $0.size.height
        } action: {
            chrome = $0 - shown
        }
        .frame(width: fixedWidth)
        .frame(maxWidth: widest)
        .background(Theme.Palette.page)
        .font(Theme.Typeface.body)
        .controlSize(.large)
    }

    // 시트는 고정 폭이고 창 안쪽 폭보다 넓어지지 않는다. 화면에 둔 폼은 칸의 폭을 따른다. iPad에서 쪽 크기로 띄운 시트(`stretches`)는
    // 시트의 폭을 채운다. 고정 폭이 시트보다 넓으면 잘리기 때문이다.
    private var fixedWidth: CGFloat? {
        #if os(iOS)
        if stretches { return nil }
        #endif
        guard onCancel == nil else { return nil }
        return min(width, widthRoom.map { $0 - Theme.Space.xl * 2 } ?? width)
    }

    private var widest: CGFloat? {
        #if os(iOS)
        if stretches { return .infinity }
        #endif
        return onCancel == nil ? nil : width
    }

    @ViewBuilder private var form: some View {
        VStack(alignment: .leading, spacing: Theme.Space.l) {
            if carded { Card { rows } } else { rows }
        }
    }

    private var shown: CGFloat { room.map { min(rowsHeight, max($0 - chrome, Self.leastRows)) } ?? rowsHeight }

    private static var leastRows: CGFloat { Theme.Size.rowHeight * 3 }
}
