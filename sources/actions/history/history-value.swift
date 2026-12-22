import FolioCore
import FolioDomain
import Foundation

// 기록한 변경 하나에서 사용자가 읽을 수 있는 값이다. 상세 화면이 이전 값, 이후 값, 지금 값으로 보인다.
public struct HistoryValue: Hashable, Sendable {
    public var label: String
    public var before: String?
    public var after: String?
    // 그 뒤에 바뀐 지금 값이다. 바뀌지 않았으면 nil이다.
    public var now: String?
    // 성적이라 성적을 숨긴 동안 가린다.
    public var isGrade: Bool
}

extension HistoryEntry {
    // 뜻을 모르는 칸(내부 상태, ID)은 뺀다. 항목이 통째로 생기거나 없어졌으면 그 항목의 칸을 하나씩 보인다.
    public func values(_ ctx: ReadContext) -> [HistoryValue] {
        var documents: [HistoryDocument: JSONValue?] = [:]
        var out: [HistoryValue] = []
        for edit in event.edits where edit.reorders != true {
            let document = documents[edit.document] ?? ctx.json(edit.document)
            documents[edit.document] = document
            let current = document.flatMap { HistoryRevert.value(at: edit.path, in: $0) }
            let changed = undoneAt == nil && HistoryDiff.bare(current) != HistoryDiff.bare(edit.after)
            func add(_ field: String, _ before: JSONValue?, _ after: JSONValue?, _ current: JSONValue?) {
                guard let label = HistoryLabel.known(field, command: event.command) else { return }
                let (old, new, now) = (text(before, ctx), text(after, ctx), changed ? text(current, ctx) : nil)
                guard old != new || now != nil else { return }
                out.append(
                    HistoryValue(label: label, before: old, after: new, now: now == new ? nil : now, isGrade: Self.isGrade(edit, field)))
            }
            if let field = edit.field {
                add(field, edit.before, edit.after, current)
            } else if case .object(let fields)? = edit.after ?? edit.before {
                for field in Self.ordered(fields.keys, command: event.command) {
                    add(field, edit.before?[field], edit.after?[field], current?[field])
                }
            }
        }
        var seen = Set<HistoryValue>()
        return out.filter { seen.insert($0).inserted }
    }

    // 액션의 필드가 놓인 차례다. JSON의 키에는 차례가 없다.
    private static func ordered(_ fields: some Collection<String>, command: String) -> [String] {
        let order = Actions.all.first { $0.command == command }?.spec.fields ?? []
        return fields.sorted { a, b in
            let (i, j) = (
                order.firstIndex { HistoryLabel.names(a, $0) } ?? order.count, order.firstIndex { HistoryLabel.names(b, $0) } ?? order.count
            )
            return i == j ? a < b : i < j
        }
    }

    static func isGrade(_ edit: HistoryEdit, _ field: String) -> Bool {
        let grades: Set = ["finalGrade", "expectedGrade", "targetGrade", "absoluteScore"]  // strings: data, course.json keys
        return edit.path.first == "scores" || grades.contains(field)  // strings: data, course.json key
    }

    private func text(_ value: JSONValue?, _ ctx: ReadContext) -> String? {
        switch value {
        case nil, .null?, .object?: return nil
        case .bool(let b)?: return String(localized: b ? .historyValueYes : .historyValueNo)
        case .number(let n)?: return n.formatted(.number.precision(.fractionLength(0...2)).grouping(.never))
        case .array(let items)?:
            let texts = items.compactMap { text($0, ctx) }
            return texts.isEmpty ? nil : texts.joined(separator: ", ")
        case .string(let s)?:
            if s.isEmpty { return nil }
            if let id = UUID(uuidString: s) { return ctx.name(of: id) }
            if let date = try? JSONDecoder.folio.decode(Date.self, from: JSONEncoder().encode(s)) {
                return DateTimeText.date(date, calendar: ctx.calendar)
            }
            return s
        }
    }
}
