import FolioCore
import FolioDomain
import SwiftUI

struct DatePanel: View {
    @Environment(Workspace.self) private var workspace
    @Environment(\.phoneShell) private var phone
    @Binding var date: Date
    var showsTime = true
    var picked: () -> Void = {}

    static let presets = [9 * 60, 12 * 60, 18 * 60, 23 * 60 + 59]

    var body: some View {
        VStack(alignment: .leading, spacing: Theme.Space.m) {
            MonthCalendar(
                date: Binding(
                    get: { date },
                    set: { day in
                        date =
                            workspace.calendar.date(byAdding: .minute, value: minuteOfDay, to: workspace.calendar.startOfDay(for: day))
                            ?? day
                        picked()
                    }))
            if showsTime {
                Divider()
                HStack(spacing: Theme.Space.s) {
                    Text(.designTime).foregroundStyle(Theme.Palette.textSecondary)
                    Spacer()
                    TimePicker(selection: Binding(get: { minuteOfDay }, set: { setMinute($0) }))
                }
                FlowLayout(spacing: Theme.Space.tight) {
                    ForEach(Self.presets, id: \.self) { m in
                        Button(TimePicker.label(m)) { setMinute(m) }
                            .lineLimit(1)
                            .buttonStyle(.pointing(.plain))
                            .font(Theme.Typeface.caption.monospacedDigit())
                            .foregroundStyle(m == minuteOfDay ? Theme.Palette.text : Theme.Palette.textSecondary)
                            .padding(.horizontal, Theme.Space.s)
                            .padding(.vertical, Theme.Space.xs)
                            .background(m == minuteOfDay ? Theme.Palette.fill : .clear, in: .capsule)
                    }
                }
                // 고르지 않은 시각은 배경이 없어, 글자가 위 행의 글자와 같은 선에서 시작해야 한다.
                .padding(.leading, phone ? -Theme.Space.s : 0)
            }
        }
    }

    var minuteOfDay: Int { workspace.calendar.minuteOfDay(date) }

    func setMinute(_ m: Int) {
        let day = workspace.calendar.startOfDay(for: date)
        date = workspace.calendar.date(byAdding: .minute, value: m, to: day) ?? date
    }
}
