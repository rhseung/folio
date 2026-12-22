import FolioCore
import Foundation

// 두 JSON 사이에서 바뀐 자리를 되돌릴 수 있는 꼴로 뽑는다. 항목의 배열은 ID로 짝지어 바뀐 칸까지 내려가므로, 그 뒤에 같은
// 항목의 다른 칸을 고쳤어도 이 변경만 되돌릴 수 있다.
public enum HistoryDiff {
    // 저장할 때마다 바뀌는 칸과 적용한 제안의 목록은 사용자가 바꾼 값이 아니다. 제안의 목록을 되돌리면 같은 제안이 다시 적용된다.
    static let ignored: Set<String> = ["updatedAt", "updatedBy", "appliedProposals", "schemaVersion"]

    public static func edits(from before: JSONValue, to after: JSONValue, in document: HistoryDocument) -> [HistoryEdit] {
        var out: [HistoryEdit] = []
        walk(before, after, [], document, &out)
        return out
    }

    private static func walk(
        _ before: JSONValue?, _ after: JSONValue?, _ path: [String], _ document: HistoryDocument, _ out: inout [HistoryEdit]
    ) {
        guard bare(before) != bare(after) else { return }
        if case .object(let a)? = before, case .object(let b)? = after {
            for key in Set(a.keys).union(b.keys).subtracting(ignored).sorted() { walk(a[key], b[key], path + [key], document, &out) }
            return
        }
        // 비면 파일에 쓰지 않는 배열이 있어, 한쪽이 없으면 빈 배열로 본다.
        let (a, b) = (items(before), items(after))
        guard let old = a ?? (before == nil ? [] : nil), let new = b ?? (after == nil ? [] : nil), a != nil || b != nil else {
            out.append(HistoryEdit(document: document, path: path, before: before, after: after))
            return
        }
        let (oldIDs, newIDs) = (old.map(\.id), new.map(\.id))
        let (oldSet, newSet) = (Set(oldIDs), Set(newIDs))
        for item in new where !oldSet.contains(item.id) {
            out.append(HistoryEdit(document: document, path: path + [item.id], before: nil, after: item.value))
        }
        let (keptOld, keptNew) = (oldIDs.filter(newSet.contains), newIDs.filter(oldSet.contains))
        if keptOld != keptNew {
            out.append(
                HistoryEdit(
                    document: document, path: path, before: .array(keptOld.map(JSONValue.string)),
                    after: .array(keptNew.map(JSONValue.string)), reorders: true))
        }
        for (i, item) in old.enumerated() where !newSet.contains(item.id) {
            out.append(HistoryEdit(document: document, path: path + [item.id], before: item.value, after: nil, index: i))
        }
        let values = Dictionary(keepingFirst: new.map { ($0.id, $0.value) })
        for item in old { if let now = values[item.id] { walk(item.value, now, path + [item.id], document, &out) } }
    }

    // 모든 원소가 서로 다른 ID를 가진 배열이면 그 항목들이다.
    static func items(_ value: JSONValue?) -> [(id: String, value: JSONValue)]? {
        guard case .array(let values)? = value else { return nil }
        var seen = Set<String>()
        var out: [(id: String, value: JSONValue)] = []
        for v in values {
            guard case .string(let id)? = v["id"], seen.insert(id).inserted else { return nil }
            out.append((id, v))
        }
        return out
    }

    // 비교할 값이다. 옵셔널 칸은 로그를 거치면 null과 없음이 구분되지 않으므로 같은 것으로 본다.
    public static func bare(_ value: JSONValue?) -> JSONValue? {
        switch value {
        case nil, .null?: nil
        case .object(let o)?: .object(o.filter { !ignored.contains($0.key) }.compactMapValues { bare($0) })
        case .array(let a)?: .array(a.map { bare($0) ?? .null })
        default: value
        }
    }
}
