import SwiftUI

struct AdminFileSheet: View {
    let workspace: Workspace
    let url: URL
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            FileView(workspace: workspace, url: url)
                .environment(nil as CrumbTrail?)
                .navigationTitle(url.lastPathComponent)
                .toolbar { ToolbarItem(placement: .cancellationAction) { Button(.commonClose) { dismiss() } } }
        }
        .frame(
            minWidth: Theme.Size.sheetWindowMin.width, idealWidth: Theme.Size.sheetWindow.width,
            minHeight: Theme.Size.sheetWindowMin.height,
            idealHeight: Theme.Size.sheetWindow.height)
    }
}
