import Charts
import FolioDomain
import SwiftUI

struct GradesView: View {
    @State private var model: GradesModel
    @State private var hovered: String?
    @Environment(\.screenRequests) private var requests

    init(workspace: Workspace) {
        _model = State(initialValue: GradesModel(workspace: workspace))
    }

    var body: some View {
        let cumulative = model.cumulative

        Page {
            PageHeader(title: String(localized: .gradesTitle), subtitle: model.subtitle)

            StatGroup(items: model.stats)

            UnfiledCoursesNotice(workspace: model.workspace)

            Fold(wideFrom: 620, spacing: Theme.Space.l + 2, stackSpacing: Theme.Space.section) {
                Block(String(localized: .gradesTrend)) {
                    Card(padding: Theme.Space.l) {
                        trend(model.points)
                    }
                    .sensitive(.block)
                }
                .frame(maxWidth: .infinity)
                .layoutPriority(1)

                Block(String(localized: .gradesGoal)) {
                    Card {
                        if !model.programs.isEmpty {
                            FormRow(label: String(localized: .gradesGoalTarget), detail: model.goalNow) {
                                Select(selection: $model.targetProgram, options: model.targetOptions)
                            }
                        }
                        FormRow(label: String(localized: .gradesGoalGpa)) {
                            NumberField(value: $model.target, in: 0...model.maxPoints, step: 0.01, fractionLength: 2, width: 96)
                        }
                        FormRow(label: String(localized: .gradesGoalRemaining), detail: model.remainingDetail) {
                            NumberField(value: $model.remaining, in: 0...200, step: 1, width: 96)
                        }
                        FormRow(label: String(localized: .gradesGoalNeed), detail: model.needDetail, last: true) {
                            Text(model.needText).rolling(model.needText)
                                .font(Theme.Typeface.figureSmall)
                                .foregroundStyle(model.unreachable ? Theme.Palette.danger : Theme.Palette.text)
                        }
                    }
                    .sensitive(.block)
                }
                .frame(minWidth: Theme.Size.cardMin, maxWidth: .infinity)
            }

            Block(String(localized: .gradesBySemester)) {
                Card {
                    CardRow {
                        Text(.gradesColumnSemester).frame(maxWidth: .infinity, alignment: .leading)
                        column(String(localized: .gradesColumnCredits), muted: true)
                        column(String(localized: .gradesColumnEffective), muted: true)
                        column("GPA", muted: true)
                    }
                    .font(Theme.Typeface.label)
                    .foregroundStyle(Theme.Palette.textTertiary)
                    ForEach(model.semesterRows, id: \.semester.id) { row in
                        let s = row.semester, sum = row.summary, inProgress = row.inProgress
                        let open = model.expanded == s.id
                        let toggle = { withAnimation(Theme.Motion.quick) { model.toggle(s.id) } }
                        Button(action: toggle) {
                            CardRow {
                                HStack(spacing: Theme.Space.s) {
                                    Image(systemName: "chevron.right")
                                        .font(Theme.Glyph.small)
                                        .foregroundStyle(Theme.Palette.textTertiary)
                                        .rotationEffect(.degrees(open ? 90 : 0))
                                    VStack(alignment: .leading, spacing: Theme.Space.xxs) {
                                        ViewThatFits(in: .horizontal) {
                                            HStack(spacing: Theme.Space.s) {
                                                Text(s.title).fontWeight(.semibold)
                                                if inProgress { Badge(String(localized: .gradesEnrolled)) }
                                                if let leave = row.leave { Badge(leave, truncates: true) }
                                                if let expected = row.expected { Badge(expected, tone: .info, truncates: true) }
                                            }
                                            VStack(alignment: .leading, spacing: Theme.Space.xs) {
                                                Text(s.title).fontWeight(.semibold)
                                                if inProgress { Badge(String(localized: .gradesEnrolled)) }
                                                if let leave = row.leave { Badge(leave, truncates: true) }
                                                if let expected = row.expected { Badge(expected, tone: .info, truncates: true) }
                                            }
                                        }
                                        if let percentile = row.percentile {
                                            Text(percentile).font(Theme.Typeface.caption).foregroundStyle(Theme.Palette.textTertiary)
                                                .monospacedDigit()
                                        }
                                    }
                                }
                                .frame(maxWidth: .infinity, alignment: .leading)
                                column(inProgress ? row.enrolled.formatted() : sum.totalCredits.formatted(), muted: inProgress)
                                column(inProgress ? "-" : sum.effectiveCredits.formatted(), muted: inProgress)
                                column(GradesModel.gpa(sum), strong: true, muted: inProgress)
                            }
                            .contentShape(.rect)
                        }
                        .buttonStyle(.pointing(.plain))
                        .contextMenu {
                            Button(open ? .gradesCollapseCourses : .gradesShowCourses, action: toggle).disabled(row.members.isEmpty)
                        }
                        if open {
                            ForEach(row.members) { c in
                                let grade = model.gradeText(c)
                                CardRow {
                                    VStack(alignment: .leading, spacing: Theme.Space.xxs) {
                                        Text(c.title)
                                        Text(model.memberDetail(c)).font(Theme.Typeface.caption).foregroundStyle(Theme.Palette.textTertiary)
                                    }
                                    .padding(.leading, Theme.Space.l + 2)
                                    .frame(maxWidth: .infinity, alignment: .leading)
                                    column(c.credits.formatted(), muted: true)
                                    column(model.countsInGpa(c) ? c.credits.formatted() : "-", muted: true)
                                    column(grade.text, strong: grade.known, muted: !grade.known)
                                }
                                .transition(.opacity)
                            }
                        }
                    }
                    CardRow(last: true) {
                        Text(.gradesCumulative).frame(maxWidth: .infinity, alignment: .leading)
                        column(cumulative.totalCredits.formatted())
                        column(cumulative.effectiveCredits.formatted())
                        column(GradesModel.gpa(cumulative))
                    }
                    .font(Theme.Typeface.bodyStrong)
                }
                .sensitive(.block)
            }

            simulation(cumulative: cumulative)

            GradeOutlookView(workspace: model.workspace)
        }
        .navigationTitle(.gradesTitle)
        .onChange(of: requests.expanded, initial: true) { _, id in if let id { model.expanded = id } }
    }

    func simulation(cumulative: GPACalculator.Summary) -> some View {
        let members = model.currentMembers
        let term = model.simulatedTerm
        let total = model.simulatedTotal
        return Block(
            title: String(localized: .gradesSimulation), note: model.workspace.currentSemester?.title,
            trailing: {
                if model.hasPicks { Button(.gradesSimulationReset) { model.resetPicks() }.buttonStyle(.ghost) }
            }
        ) {
            Card {
                if members.isEmpty { CardRow { EmptyLine(String(localized: .gradesSimulationEmpty)) } }
                ForEach(members) { c in
                    let pick = Binding(get: { model.pick(c) }, set: { model.setPick($0, for: c) })
                    let grades = model.gradeOptions(c)
                    let confirmed = model.isConfirmed(c)
                    FormRow(label: c.title, detail: model.courseDetail(c)) {
                        if confirmed {
                            Badge(model.confirmedGrade(c))
                        } else {
                            GradeSteps(selection: pick, grades: grades.map { ($0.id, $0.symbol, $0.points != nil) })
                        }
                    }
                    .contextMenu {
                        if !confirmed {
                            Picker(String(localized: .gradesSimulationExpectedGrade), selection: pick) {
                                ForEach(grades) { Text($0.symbol).tag(Optional($0.id)) }
                                Text(.gradesSimulationUndecided).tag(UUID?.none)
                            }
                            .pickerStyle(.inline)
                        }
                        if model.hasPicks {
                            Divider()
                            Button(.gradesSimulationResetAll) { model.resetPicks() }
                        }
                    }
                }
                FormRow(label: String(localized: .gradesSimulationTermGpa), detail: model.simulatedTermDetail) {
                    HStack(spacing: Theme.Space.s) {
                        if let percentile = model.simulatedPercentile {
                            Text(.gradesPercentileValue(percentile)).font(Theme.Typeface.caption).foregroundStyle(
                                Theme.Palette.textSecondary
                            )
                            .monospacedDigit()
                        }
                        Text(term.map(GradesModel.gpa) ?? "-").font(Theme.Typeface.figureSmall).rolling(term.map(GradesModel.gpa) ?? "-")
                    }
                }
                FormRow(
                    label: String(localized: .gradesSimulationCumulativeGpa),
                    detail: String(localized: .gradesGoalNow(GradesModel.gpa(cumulative))), last: true
                ) {
                    HStack(spacing: Theme.Space.s) {
                        if let change = model.simulatedChange {
                            Text(String(format: "%+.3f", change))
                                .font(Theme.Typeface.caption)
                                .foregroundStyle(change > 0 ? Theme.Palette.success : Theme.Palette.danger)
                        }
                        Text(GradesModel.gpa(total)).font(Theme.Typeface.figureSmall).rolling(GradesModel.gpa(total))
                    }
                }
            }
            .sensitive(.block)
        }
    }

    func trend(_ points: [GradesModel.Point]) -> some View {
        let semester = points.filter { $0.series == .semester }
        let cumulative = points.filter { $0.series == .cumulative }
        let low = GradesModel.floor(points)
        let axis = GradesModel.axis(from: low, to: model.maxPoints)
        let widest = semester.map(\.credits).max() ?? 0
        func width(_ p: GradesModel.Point) -> MarkDimension { .ratio(widest > 0 ? max(0.08, 0.6 * p.credits / widest) : 0.4) }
        func value(_ series: GradesModel.Series) -> some View {
            Text(GradesModel.legendValue(points, series: series, at: hovered))
                .monospacedDigit().fontWeight(.semibold).foregroundStyle(Theme.Palette.text)
        }
        let solid = cumulative.filter { !$0.simulated }
        let dashed = GradesModel.dashed(cumulative)
        let termLabel = String(localized: .gradesColumnSemester)
        let lineLabel = String(localized: .gradesTrendSeries)
        return VStack(alignment: .leading, spacing: Theme.Space.xl) {
            HStack(spacing: Theme.Space.l) {
                HStack(spacing: Theme.Space.tight) {
                    RoundedRectangle(cornerRadius: Theme.Radius.mark).fill(Theme.Series.one).frame(
                        width: Theme.Size.swatch, height: Theme.Size.swatch)
                    Text(.gradesTrendSemesterGpa)
                    value(.semester)
                }
                HStack(spacing: Theme.Space.tight) {
                    ZStack {
                        Capsule().fill(Theme.Series.oneCompanion).frame(Theme.Size.legendLine)
                        Circle().fill(Theme.Series.oneCompanion).frame(width: Theme.Size.dot, height: Theme.Size.dot)
                    }
                    Text(.gradesCumulativeGpa)
                    value(.cumulative)
                }
                if !dashed.isEmpty {
                    HStack(spacing: Theme.Space.tight) {
                        RoundedRectangle(cornerRadius: Theme.Radius.mark).fill(Theme.Series.one.opacity(Theme.Opacity.projected)).frame(
                            width: Theme.Size.swatch, height: Theme.Size.swatch)
                        Text(.gradesTrendSimulated)
                    }
                }
                Spacer()
                if let hovered { Text(hovered).fontWeight(.semibold).foregroundStyle(Theme.Palette.text) }
            }
            .font(Theme.Typeface.caption)
            .foregroundStyle(Theme.Palette.textSecondary)

            Chart {
                ForEach(semester) { p in
                    let c = Theme.Series.one.opacity(
                        (hovered == nil || hovered == p.label ? 1 : Theme.Opacity.faded) * (p.simulated ? Theme.Opacity.projected : 1))
                    // 흐려지는 막대 아래에 불투명한 바탕을 깐다. 그러지 않으면 끝 막대의 절반에 누적 채움이 비친다.
                    BarMark(x: .value(termLabel, p.label), yStart: .value("GPA", low), yEnd: .value("GPA", p.gpa), width: width(p))
                        .foregroundStyle(Theme.Palette.card)
                        .clipShape(UnevenRoundedRectangle(topLeadingRadius: 6, topTrailingRadius: 6))
                    BarMark(x: .value(termLabel, p.label), yStart: .value("GPA", low), yEnd: .value("GPA", p.gpa), width: width(p))
                        .foregroundStyle(LinearGradient(colors: [c, c.opacity(Theme.Opacity.tint)], startPoint: .top, endPoint: .bottom))
                        .clipShape(UnevenRoundedRectangle(topLeadingRadius: 6, topTrailingRadius: 6))
                }
                ForEach(solid) { p in
                    AreaMark(
                        x: .value(termLabel, p.label), yStart: .value("GPA", low), yEnd: .value("GPA", p.gpa),
                        series: .value(lineLabel, "recorded")
                    )
                    .foregroundStyle(
                        LinearGradient(
                            colors: [Theme.Series.oneCompanion.opacity(Theme.Opacity.area), Theme.Series.oneCompanion.opacity(0)],
                            startPoint: .top,
                            endPoint: .bottom)
                    )
                    .interpolationMethod(.monotone)
                    .zIndex(-1)
                    LineMark(x: .value(termLabel, p.label), y: .value("GPA", p.gpa), series: .value(lineLabel, "recorded"))
                        .foregroundStyle(Theme.Series.oneCompanion)
                        .lineStyle(StrokeStyle(lineWidth: 2, lineCap: .round))
                        .interpolationMethod(.monotone)
                }
                ForEach(dashed) { p in
                    LineMark(x: .value(termLabel, p.label), y: .value("GPA", p.gpa), series: .value(lineLabel, "simulated"))
                        .foregroundStyle(Theme.Series.oneCompanion)
                        .lineStyle(StrokeStyle(lineWidth: 2, lineCap: .round, dash: [4, 4]))
                }
                ForEach(cumulative) { p in
                    PointMark(x: .value(termLabel, p.label), y: .value("GPA", p.gpa))
                        .symbol {
                            Circle().fill(p.simulated ? Theme.Palette.card : Theme.Series.oneCompanion).frame(
                                width: Theme.Size.dot, height: Theme.Size.dot
                            )
                            .overlay(Circle().stroke(p.simulated ? Theme.Series.oneCompanion : Theme.Palette.card, lineWidth: 2))
                        }
                }
                if let hovered {
                    RuleMark(x: .value(termLabel, hovered))
                        .foregroundStyle(Theme.Palette.line)
                        .zIndex(-1)
                }
            }
            .chartYScale(domain: axis.domain)
            .chartYAxis {
                AxisMarks(position: .leading, values: axis.ticks) {
                    AxisGridLine().foregroundStyle(Theme.Palette.lineSoft)
                    AxisValueLabel(format: FloatingPointFormatStyle<Double>.number.precision(.fractionLength(1))).foregroundStyle(
                        Theme.Palette.textTertiary)
                }
            }
            .chartXAxis { AxisMarks { AxisValueLabel().foregroundStyle(Theme.Palette.textTertiary) } }
            .chartXSelection(value: $hovered)
            .frame(height: Theme.Size.chart)
        }
    }

    func column(_ text: String, strong: Bool = false, muted: Bool = false) -> some View {
        Text(text)
            .fontWeight(strong ? .semibold : nil)
            .foregroundStyle(muted ? Theme.Palette.textTertiary : Theme.Palette.text)
            .monospacedDigit()
            .frame(width: Theme.Size.numberColumn, alignment: .trailing)
    }
}
