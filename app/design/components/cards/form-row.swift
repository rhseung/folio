import FolioDomain
import SwiftUI

struct FormRow<Control: View>: View {
    let label: String
    var detail: String?
    var device = false
    var warns = false
    var last = false
    @ViewBuilder var control: Control
    @Environment(\.phoneShell) var phone

    var body: some View {
        CardRow(last: last) {
            if phone {
                VStack(alignment: .leading, spacing: Theme.Space.xxs) {
                    FoldingRow(labelRoom: nil) {
                        name
                    } control: {
                        control.environment(\.flatControls, true)
                    }
                    note
                }
            } else {
                FoldingRow {
                    VStack(alignment: .leading, spacing: Theme.Space.xxs) {
                        name
                        note
                    }
                } control: {
                    control
                }
            }
        }
    }

    private var name: some View {
        HStack(spacing: Theme.Space.tight) {
            Text(label).lineLimit(1)
            if device { DeviceTag() }
        }
    }

    @ViewBuilder private var note: some View {
        if let detail {
            Text(detail).font(Theme.Typeface.caption).foregroundStyle(warns ? Theme.Palette.warning : Theme.Palette.textTertiary)
        }
    }
}
