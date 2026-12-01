import FolioDomain
import SwiftUI

struct ExamPage: View {
    @Environment(\.accent) private var accent
    @Environment(\.openLink) private var openLink
    @Bindable var model: ExamsModel
    let exam: Exam

    var body: some View {
        let scope = model.scope(exam)
        Page {
            PageHeader(title: exam.title, subtitle: model.pageLine(exam))
            VStack(spacing: Theme.Space.l) {
                StatGroup(items: model.pageStats(exam, scope: scope))
                facts
            }
            scopeBlock(scope)
            materials
            PlanBlock(workspace: model.workspace, scope: .exam(course: model.course.id, exam: exam.id))
        }
        .crumb(exam.title, level: 2, symbol: "flag")
    }

    var facts: some View {
        Card {
            fact(
                "doc.text", title: String(localized: .examsSummary),
                value: model.notes[exam.id] == nil ? String(localized: .examsSummaryNone) : "", push: true
            ) {
                if let id = model.openSummary(exam) { openLink(AppLink(.note, id), course: model.course.id) }
            }
            if !exam.allowed.isEmpty {
                fact("paperclip", title: String(localized: .examsAllowed), value: exam.allowed) { model.editing = exam }
            }
            if !exam.memo.isEmpty { fact("text.alignleft", title: exam.memo, value: "") { model.editing = exam } }
            ActionRow(title: String(localized: .commonEdit), symbol: "pencil", last: true) { model.editing = exam }
        }
        .contextMenu { ExamMenu(courseId: model.course.id, examId: exam.id, host: .own, summary: .some(model.notes[exam.id])) }
    }

    func fact(_ symbol: String, title: String, value: String, push: Bool = false, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            CardRow {
                LineIcon(symbol: symbol).foregroundStyle(accent.color)
                Text(title).font(Theme.Typeface.bodyStrong).lineLimit(2)
                Spacer(minLength: Theme.Space.s)
                Text(value).font(Theme.Typeface.caption).foregroundStyle(Theme.Palette.textTertiary).lineLimit(1)
                if push { RowChevron() }
            }
            .contentShape(.rect)
        }
        .buttonStyle(.pointing(.plain))
    }

    func scopeBlock(_ scope: ExamsModel.Scope) -> some View {
        Block(title: String(localized: .examsScope), note: model.scopeLine(exam, units: scope.units.count)) {
            if scope.units.isEmpty, model.canPickScope { Button(.examsScopePick) { model.editing = exam }.buttonStyle(.ghost) }
        } content: {
            if !scope.tops.isEmpty {
                Card {
                    ForEach(scope.tops, id: \.unit.id) { top in
                        Button {
                            openLink(AppLink(.unit, top.unit.id), course: model.course.id)
                        } label: {
                            CardRow(last: top.unit.id == scope.tops.last?.unit.id) {
                                StudyText(text: top.unit.title, look: .title).lineLimit(1)
                                Spacer(minLength: Theme.Space.s)
                                if let readiness = scope.readiness[top.unit.id] { ReadinessBadge(readiness: readiness) }
                                RowChevron()
                            }
                            .contentShape(.rect)
                        }
                        .buttonStyle(.pointing(.plain))
                    }
                }
            }
        }
    }

    var materials: some View {
        let rows = model.pageMaterials(exam)
        return Block(title: String(localized: .examsFiles), note: rows.isEmpty ? nil : "\(rows.count)") {
            ToggleMenu(title: String(localized: .examsLinkMaterials), items: model.materialMenu(exam)) {
                model.toggle(material: $0, in: exam)
            }
        } content: {
            if !rows.isEmpty {
                Card {
                    ForEach(rows) { m in
                        CardRow(last: m.id == rows.last?.id) {
                            LineIcon(symbol: m.isFolder ? "folder" : "doc").foregroundStyle(accent.color)
                            FileName((m.path as NSString).lastPathComponent, isFolder: m.isFolder, help: m.path)
                            Spacer(minLength: Theme.Space.s)
                            RowChevron()
                        }
                        .opens(m.status == .missing ? nil : { openLink(AppLink(.material, m.id), course: model.course.id) })
                        .contextMenu { MaterialMenu(courseId: model.course.id, materialId: m.id, host: .exam(exam.id)) }
                    }
                }
            }
        }
    }
}
