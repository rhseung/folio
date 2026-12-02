import SwiftUI

struct PDFPane: View {
    let controller: PDFController
    var thumbnails = true
    let strip: PageStripModel
    @Environment(\.phoneShell) private var phone
    @State private var listing = false

    var body: some View {
        if phone { page } else { columns }
    }

    // 쪽 열과 나란히 두면 PDF의 폭이 화면의 절반이 되므로, 쪽 번호를 눌러 시트로 연다.
    private var page: some View {
        PDFKitView(controller: controller)
            .overlay(alignment: .bottom) {
                Button {
                    listing = true
                } label: {
                    HStack(spacing: Theme.Space.s) {
                        Image(systemName: "square.grid.2x2").accessibilityHidden(true)
                        Text("\(controller.page + 1) / \(controller.pageCount)").monospacedDigit()
                    }
                    .font(Theme.Typeface.caption.weight(.semibold))
                    .foregroundStyle(Theme.Palette.text)
                    .padding(.horizontal, Theme.Space.l)
                    .frame(height: Theme.Size.phoneButton)
                    .glassEffect(.regular.interactive(), in: .capsule)
                    .contentShape(TouchTarget())
                }
                .buttonStyle(.pointing(.plain))
                .accessibilityHint(Text(.materialsViewerThumbnails))
                .padding(.bottom, Theme.Space.s)
            }
            .sheet(isPresented: $listing) { list }
    }

    private var list: some View {
        VStack(spacing: 0) {
            SheetHeader(title: String(localized: .materialsViewerPages)) {
                EmptyView()
            } trailing: {
                Button(.commonClose, systemImage: "xmark") { listing = false }.buttonStyle(.glassCircle)
            }
            .padding(Theme.Space.l)
            PageStrip(controller: controller, model: strip, fills: true).padding(.horizontal, Theme.Space.l)
        }
        .font(Theme.Typeface.body)
        .foregroundStyle(Theme.Palette.text)
        .presentationDetents([.medium, .large])
        .presentationDragIndicator(.visible)
        .presentationBackground(Theme.Palette.page)
        .onChange(of: controller.page) { if !strip.choosing { listing = false } }
    }

    private var columns: some View {
        HStack(spacing: 0) {
            if thumbnails {
                PageStrip(controller: controller, model: strip)
                Theme.Palette.lineSoft.frame(width: 1)
            }
            PDFKitView(controller: controller)
        }
    }
}
