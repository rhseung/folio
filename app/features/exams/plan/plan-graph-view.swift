import FolioDomain
import SwiftUI

// 계획의 레일 그래프다. 과목마다 곧은 레일 하나가 있고 줄은 제 과목의 레일에 마디로 선다. 위에서 아래가 할 차례이고, 줄을 끌어
// 다른 줄에 놓으면 차례가 바뀐다. 무엇이 어느 레일의 어느 줄인지는 `PlanGraph`가 정한다. 레일을 따로 세울 폭이 안 되면 한 줄로
// 접고 마디의 색으로만 과목을 가른다.
struct PlanGraphView: View {
    let model: PlanModel
    let graph: PlanGraph

    var body: some View {
        if graph.lanes.count > 1 {
            ViewThatFits(in: .horizontal) {
                card(graph).frame(idealWidth: Theme.Size.planGraphWide)
                card(graph.collapsed())
            }
        } else {
            card(graph)
        }
    }

    func card(_ graph: PlanGraph) -> some View {
        Card {
            if graph.lanes.count > 1 { PlanRailKeys(model: model, graph: graph) }
            ForEach(graph.lines) { line in PlanGraphLine(model: model, graph: graph, line: line) }
        }
    }
}

private struct PlanGraphLine: View {
    let model: PlanModel
    let graph: PlanGraph
    let line: PlanGraph.Line
    @State private var targeted = false

    var body: some View {
        content
            .padding(.leading, width)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(alignment: .leading) { rails.frame(width: width) }
            .background(targeted ? Theme.Palette.fill : .clear)
    }

    var width: CGFloat { Theme.Size.planRailInset + Theme.Size.planRail * CGFloat(max(line.upper.count, 1) - 1) + Theme.Space.s }

    @ViewBuilder var content: some View {
        switch line.mark {
        case nil:
            Text(model.graphDay(line.day)).font(Theme.Typeface.caption.weight(.semibold)).monospacedDigit()
                .foregroundStyle(line.day == model.today ? Theme.Palette.text : Theme.Palette.textSecondary)
                .padding(.top, Theme.Space.m)
                .padding(.bottom, Theme.Space.xs)
                // 줄의 이름과 같은 자리에서 시작한다.
                .padding(.leading, Theme.Inset.row.leading)
                .accessibilityAddTraits(.isHeader)
        case .row(let row):
            PlanRowView(model: model, row: row, last: true, marks: false)
                .draggable(row.id)
                .dropDestination(for: String.self) { ids, _ in
                    ids.first.map { model.drop($0, on: row) } ?? false
                } isTargeted: {
                    targeted = $0
                }
                .accessibilityValue(Text(model.spoken(row)))
        case .exam(let exam):
            HStack(spacing: Theme.Space.s) {
                Text(model.examLabel(exam)).font(Theme.Typeface.bodyStrong).lineLimit(1)
                Badge(String(localized: .planGraphExam), tone: .danger)
            }
            .padding(.vertical, Theme.Space.m)
            .padding(.leading, Theme.Inset.row.leading)
        }
    }

    // 레일과 마디는 줄의 높이를 따라 그린다. 줄마다 따로 그려도 위아래 줄의 선이 같은 자리에서 만나 한 레일로 이어진다.
    var rails: some View {
        let colors = model.railColors(graph, count: line.upper.count)
        let node = line.mark.map { model.accent($0.courseId).color }
        let fraction: Double = if case .row(let row) = line.mark { model.fraction(row) } else { 0 }
        let isExam = if case .exam = line.mark { true } else { false }
        return Canvas { context, size in
            let middle = size.height / 2
            for lane in line.upper.indices {
                let x = Theme.Size.planRailInset + Theme.Size.planRail * CGFloat(lane)
                var path = Path()
                if line.upper[lane] {
                    path.move(to: CGPoint(x: x, y: 0))
                    path.addLine(to: CGPoint(x: x, y: middle))
                }
                if line.lower[lane] {
                    path.move(to: CGPoint(x: x, y: middle))
                    path.addLine(to: CGPoint(x: x, y: size.height))
                }
                context.stroke(path, with: .color(colors[lane]), lineWidth: Theme.Size.line)
            }
            guard let node else { return }
            let radius = Theme.Size.planNode / 2
            let center = CGPoint(x: Theme.Size.planRailInset + Theme.Size.planRail * CGFloat(line.lane), y: middle)
            let box = CGRect(x: center.x - radius, y: center.y - radius, width: radius * 2, height: radius * 2)
            if isExam {
                // 시험은 마름모다. 색만으로 가르지 않으려는 것이다.
                var diamond = Path()
                diamond.move(to: CGPoint(x: center.x, y: box.minY))
                diamond.addLine(to: CGPoint(x: box.maxX, y: center.y))
                diamond.addLine(to: CGPoint(x: center.x, y: box.maxY))
                diamond.addLine(to: CGPoint(x: box.minX, y: center.y))
                diamond.closeSubpath()
                context.fill(diamond, with: .color(Theme.Palette.danger))
                return
            }
            let circle = Path(ellipseIn: box)
            context.fill(circle, with: .color(Theme.Palette.card))
            // 마디는 한 만큼 왼쪽부터 과목 색으로 찬다.
            var inside = context
            inside.clip(to: circle)
            inside.fill(Path(CGRect(x: box.minX, y: box.minY, width: box.width * fraction, height: box.height)), with: .color(node))
            context.stroke(
                Path(ellipseIn: box.insetBy(dx: Theme.Size.line / 2, dy: Theme.Size.line / 2)), with: .color(node),
                lineWidth: Theme.Size.line)
        }
        .accessibilityHidden(true)
    }
}

// 레일의 과목 이름이다. 레일이 선 차례대로 놓이고, 이름을 끌어 다른 이름에 놓거나 메뉴로 한 칸씩 옮겨 레일의 차례를 바꾼다.
private struct PlanRailKeys: View {
    let model: PlanModel
    let graph: PlanGraph

    var body: some View {
        HStack(alignment: .center, spacing: Theme.Space.s) {
            FlowLayout(spacing: Theme.Space.m) {
                ForEach(graph.lanes, id: \.self) { course in
                    HStack(spacing: Theme.Space.xs) {
                        Circle().fill(model.accent(course).color).frame(width: Theme.Size.dot, height: Theme.Size.dot)
                        Text(model.railTitle(course)).font(Theme.Typeface.caption).foregroundStyle(Theme.Palette.textSecondary).lineLimit(1)
                    }
                    .contentShape(.rect)
                    .draggable(course.uuidString)
                    .dropDestination(for: String.self) { ids, _ in ids.first.map { model.dropRail($0, on: course, in: graph) } ?? false }
                    .contextMenu {
                        Button(.planRailLeft) { model.moveRail(course, left: true, in: graph) }
                            .disabled(!model.canMoveRail(course, left: true, in: graph))
                        Button(.planRailRight) { model.moveRail(course, left: false, in: graph) }
                            .disabled(!model.canMoveRail(course, left: false, in: graph))
                    }
                }
            }
            Spacer(minLength: Theme.Space.s)
            // 오른쪽 클릭과 끌기를 쓰지 않아도 같은 일을 한다.
            PageMenuButton {
                ForEach(graph.lanes, id: \.self) { course in
                    Button(.planRailLeftOf(model.railTitle(course))) { model.moveRail(course, left: true, in: graph) }
                        .disabled(!model.canMoveRail(course, left: true, in: graph))
                    Button(.planRailRightOf(model.railTitle(course))) { model.moveRail(course, left: false, in: graph) }
                        .disabled(!model.canMoveRail(course, left: false, in: graph))
                }
            }
            .accessibilityLabel(Text(.planRailOrder))
        }
        .padding(.leading, Theme.Inset.row.leading)
        .padding(.trailing, Theme.Space.s)
        .padding(.top, Theme.Space.s)
    }
}
