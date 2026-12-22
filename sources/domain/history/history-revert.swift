import FolioCore
import Foundation

// 기록한 변경을 지금 문서에서 되돌린다. 지금 값이 변경이 남긴 값과 다르면 그 뒤에 고친 것이므로 덮어쓰지 않고 멈춘다.
public enum HistoryRevert {
    public struct Conflict: Error, Equatable {
        public var edit: HistoryEdit
        // 지금 문서의 값이다. 항목이 없어졌으면 nil이다.
        public var current: JSONValue?
    }

    public static func apply(_ edits: [HistoryEdit], to value: JSONValue) throws -> JSONValue {
        try edits.reduce(value) { value, edit in try put(edit, edit.path[...], in: value) ?? value }
    }

    public static func value(at path: [String], in value: JSONValue) -> JSONValue? {
        path.reduce(Optional(value)) { node, step in
            if case .array(let values)? = node { return values.first { $0["id"] == .string(step) } }
            return node?[step]
        }
    }

    private static func put(_ edit: HistoryEdit, _ path: ArraySlice<String>, in node: JSONValue?) throws -> JSONValue? {
        guard let step = path.first else {
            if edit.reorders == true { return try reordered(edit, node) }
            guard HistoryDiff.bare(node) == HistoryDiff.bare(edit.after) else { throw Conflict(edit: edit, current: node) }
            return edit.before
        }
        let rest = path.dropFirst()
        switch node {
        case .object(var fields)?:
            fields[step] = try put(edit, rest, in: fields[step])
            return .object(fields)
        case .array(var values)?:
            guard let i = values.firstIndex(where: { $0["id"] == .string(step) }) else {
                guard rest.isEmpty, edit.after == nil, let before = edit.before else { throw Conflict(edit: edit, current: nil) }
                values.insert(before, at: min(edit.index ?? values.count, values.count))
                return .array(values)
            }
            if let new = try put(edit, rest, in: values[i]) { values[i] = new } else { values.remove(at: i) }
            return .array(values)
        case nil:
            // 마지막 항목이 지워진 배열은 파일에 없을 수 있다.
            guard rest.isEmpty, edit.after == nil, UUID(uuidString: step) != nil, let before = edit.before else {
                throw Conflict(edit: edit, current: nil)
            }
            return .array([before])
        default:
            throw Conflict(edit: edit, current: node)
        }
    }

    // 그 뒤에 더하거나 지운 항목은 두고, 순서를 바꿨던 항목들만 서로의 자리에서 되돌린다.
    private static func reordered(_ edit: HistoryEdit, _ node: JSONValue?) throws -> JSONValue? {
        guard case .array(let before)? = edit.before, case .array(let after)? = edit.after, case .array(var values)? = node else {
            throw Conflict(edit: edit, current: node)
        }
        let slots = values.enumerated().compactMap { i, value in
            value["id"].flatMap { id in after.contains(id) ? (index: i, id: id) : nil }
        }
        let ids = slots.map(\.id)
        guard ids == after.filter(ids.contains) else { throw Conflict(edit: edit, current: node) }
        let byID = Dictionary(keepingFirst: slots.map { ($0.id, values[$0.index]) })
        for (slot, id) in zip(slots, before.filter(ids.contains)) { values[slot.index] = byID[id] ?? values[slot.index] }
        return .array(values)
    }
}
