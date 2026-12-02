import FolioDomain
import SwiftUI

struct DateChip: View {
    @Binding var selection: Date
    var showsTime = true
    // 한 학기 안의 날짜를 나란히 둘 때는 해를 빼서 좁은 칸에서도 두 칩이 한 줄에 들어가게 한다.
    var showsYear = true
    @State private var open = false
    @Environment(\.phoneShell) private var phone

    var body: some View {
        Button {
            open = true
        } label: {
            Text(
                selection.formatted(
                    showsTime
                        ? .dateTime.month().day().weekday().hour().minute()
                        : showsYear ? .dateTime.year().month().day().weekday() : .dateTime.month().day().weekday())
            )
            .monospacedDigit().lineLimit(1).fixedSize()
            .chip()
        }
        .buttonStyle(.pointing(.plain))
        .popover(isPresented: Binding(get: { open && !phone }, set: { open = $0 }), arrowEdge: .bottom) {
            panel.frame(width: 280)
        }
        .sheet(isPresented: Binding(get: { open && phone }, set: { open = $0 })) {
            VStack(spacing: Theme.Space.l) {
                SheetHeader(title: String(localized: showsTime ? .designDateTime : .designDate)) {
                    EmptyView()
                } trailing: {
                    Button(.commonDone, systemImage: "checkmark") { open = false }.buttonStyle(.glassCircleProminent)
                }
                Card { panel }
            }
            .padding(Theme.Space.l)
            .environment(\.flatControls, false)
            .fittedSheet()
        }
    }

    private var panel: some View {
        DatePanel(date: $selection, showsTime: showsTime) { if !showsTime { open = false } }
            .padding(Theme.Space.l)
    }
}
