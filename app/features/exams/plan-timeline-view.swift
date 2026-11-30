import FolioDomain
import SwiftUI

// 계획 화면의 타임라인이다. 시험마다 한 줄이고 하루가 한 칸이다. 무엇이 어느 칸이고 얼마나 찼는지는 `PlanTimeline`이 정한다.
// 칸은 폭이 일정하고 날짜 칸만 가로로 스크롤된다. 폭에 맞춰 칸을 줄이면 한 달이 넘는 기간에서 칸이 몇 pt로 줄어 읽히지 않았다
// (사용자, 2026-11-30). 줄 이름은 스크롤 밖에 두어 어느 날을 보든 남는다.
struct PlanTimelineView: View {
    let model: PlanModel
    let timeline: PlanTimeline
    @Environment(\.openLink) private var openLink

    var body: some View {
        let labels = model.dayLabels(timeline)
        VStack(alignment: .leading, spacing: Theme.Space.m) {
            // 날짜 칸은 스크롤되어 어느 폭에나 들어간다. 그래서 들어가는지가 아니라 블록의 폭으로 고르고, 좁으면 이름을 칸 위에 얹는다.
            ViewThatFits(in: .horizontal) {
                beside(labels).frame(idealWidth: Theme.Size.planTimelineWide)
                stacked(labels)
            }
            PlanTimelineKey()
        }
        .padding(Theme.Space.l)
    }

    func beside(_ labels: [PlanModel.DayLabel]) -> some View {
        HStack(alignment: .top, spacing: Theme.Space.m) {
            VStack(alignment: .leading, spacing: Theme.Space.xs) {
                gap(Theme.Size.planHeader)
                ForEach(timeline.lanes) { lane in name(lane) }
            }
            .frame(width: Theme.Size.planLane, alignment: .leading)
            days(labels) { lane in cells(lane).frame(height: Theme.Size.touchTarget) }
        }
    }

    // 이름은 스크롤 위에 겹쳐 놓고, 스크롤 안에는 이름의 높이만큼 빈 줄을 둔다. 이름을 스크롤 안에 두면 날짜와 함께 밀려 나간다.
    func stacked(_ labels: [PlanModel.DayLabel]) -> some View {
        ZStack(alignment: .topLeading) {
            days(labels) { lane in
                VStack(alignment: .leading, spacing: Theme.Space.xs) {
                    gap(Theme.Size.touchTarget)
                    cells(lane)
                }
            }
            VStack(alignment: .leading, spacing: Theme.Space.xs) {
                gap(Theme.Size.planHeader)
                ForEach(timeline.lanes) { lane in
                    name(lane)
                    gap(Theme.Size.planCell)
                }
            }
        }
    }

    // 폭이 없어야 스크롤 위에 겹쳐도 그 아래의 손짓을 가리지 않는다.
    func gap(_ height: CGFloat) -> some View { Color.clear.frame(width: 0, height: height) }

    func days<Row: View>(_ labels: [PlanModel.DayLabel], @ViewBuilder row: @escaping (PlanTimeline.Lane) -> Row) -> some View {
        ScrollViewReader { proxy in
            ScrollView(.horizontal) {
                VStack(alignment: .leading, spacing: Theme.Space.xs) {
                    PlanTimelineHeader(labels: labels).frame(height: Theme.Size.planHeader)
                    ForEach(timeline.lanes) { lane in row(lane).courseAccent(model.laneAccent(lane)) }
                }
                // 스크롤 막대가 마지막 줄의 칸을 덮지 않게 한다.
                .padding(.bottom, Theme.Space.m)
            }
            .onAppear { if let day = model.timelineStart(timeline) { proxy.scrollTo(day, anchor: .leading) } }
        }
        .accessibilityHidden(true)
    }

    func cells(_ lane: PlanTimeline.Lane) -> some View {
        HStack(spacing: Theme.Space.xxs) {
            ForEach(lane.cells) { cell in PlanTimelineCell(cell: cell, isToday: cell.day == model.today) }
        }
    }

    func name(_ lane: PlanTimeline.Lane) -> some View {
        HStack(spacing: Theme.Space.s) {
            CourseMark(model.workspace, lane.courseId)
            VStack(alignment: .leading, spacing: Theme.Space.xxs) {
                Text(model.laneTitle(lane)).font(Theme.Typeface.bodyStrong).lineLimit(1)
                Text(model.laneDetail(lane)).font(Theme.Typeface.caption).foregroundStyle(Theme.Palette.textSecondary).lineLimit(1)
            }
        }
        .frame(height: Theme.Size.touchTarget)
        .opens { open(lane) }
        // 화면 낭독은 줄 하나를 한 문장으로 읽는다. 칸마다 읽으면 한 줄에서 스무 번 넘게 멈춘다.
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(model.laneSpoken(lane))
        .accessibilityAddTraits(.isLink)
        .accessibilityAction { open(lane) }
    }

    func open(_ lane: PlanTimeline.Lane) { openLink(AppLink(.exam, lane.examId), course: lane.courseId) }
}

// 날짜의 머리다. 달은 첫 칸과 1일에만 적고, 오늘의 칸은 바탕을 채운다.
private struct PlanTimelineHeader: View {
    let labels: [PlanModel.DayLabel]

    var body: some View {
        HStack(spacing: Theme.Space.xxs) {
            ForEach(labels) { label in
                VStack(spacing: 0) {
                    Text(label.month ?? " ").font(Theme.Typeface.label).foregroundStyle(Theme.Palette.textTertiary)
                    Text(label.number).font(Theme.Typeface.caption.weight(.semibold)).monospacedDigit()
                        .foregroundStyle(label.isToday ? Theme.Palette.text : Theme.Palette.textSecondary)
                    Text(label.weekday).font(Theme.Typeface.label).foregroundStyle(Theme.Palette.textTertiary)
                }
                .lineLimit(1)
                .frame(width: Theme.Size.planDay)
                .padding(.vertical, Theme.Space.xs)
                .background(label.isToday ? Theme.Palette.fill : .clear, in: .rect(cornerRadius: Theme.Radius.tile))
                .id(label.day)
            }
        }
    }
}

private struct PlanTimelineCell: View {
    let cell: PlanTimeline.Cell
    let isToday: Bool
    @Environment(\.accent) private var accent

    var body: some View {
        shape.frame(width: Theme.Size.planDay, height: Theme.Size.planCell)
    }

    var box: RoundedRectangle { RoundedRectangle(cornerRadius: Theme.Radius.small) }

    @ViewBuilder var shape: some View {
        switch cell.kind {
        case .off: Color.clear
        case .study: filled(accent.tint)
        case .mock:
            filled(.clear).overlay { box.strokeBorder(Theme.Palette.lineStrong, lineWidth: 1) }
                .overlay { word(.planCellMock, Theme.Palette.textSecondary) }
        case .exam: box.fill(Theme.Palette.dangerFill).overlay { word(.planCellExam, Theme.Palette.danger) }
        }
    }

    // 칸은 그날 한 만큼 왼쪽부터 과목 색으로 찬다. 오늘의 칸은 테두리를 두른다.
    func filled(_ base: Color) -> some View {
        box.fill(base)
            .overlay(alignment: .leading) { accent.color.frame(width: Theme.Size.planDay * cell.fraction) }
            .clipShape(box)
            .overlay { if isToday { box.strokeBorder(accent.color, lineWidth: 2) } }
    }

    func word(_ key: LocalizedStringResource, _ color: Color) -> some View {
        Text(key).font(Theme.Typeface.label).foregroundStyle(color).lineLimit(1)
    }
}

// 줄마다 과목 색이 달라서 범례의 "한 만큼"과 "남은 양"은 색 없이 짙고 옅은 것으로만 보인다.
private struct PlanTimelineKey: View {
    var body: some View {
        FlowLayout(spacing: Theme.Space.l) {
            key(.planKeyDone) { $0.fill(Theme.Palette.textSecondary) }
            key(.planKeyLeft) { $0.fill(Theme.Palette.fill) }
            key(.planAfterMock) { $0.strokeBorder(Theme.Palette.lineStrong, lineWidth: 1) }
            key(.planCellExam) { $0.fill(Theme.Palette.dangerFill) }
        }
        .accessibilityHidden(true)
    }

    func key<Swatch: View>(_ name: LocalizedStringResource, swatch: (RoundedRectangle) -> Swatch) -> some View {
        HStack(spacing: Theme.Space.tight) {
            swatch(RoundedRectangle(cornerRadius: Theme.Radius.small)).frame(width: Theme.Space.m, height: Theme.Space.m)
            Text(name).font(Theme.Typeface.caption).foregroundStyle(Theme.Palette.textTertiary).lineLimit(1)
        }
    }
}
