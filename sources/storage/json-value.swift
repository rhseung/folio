import FolioCore
import FolioDomain
import Foundation

extension JSONValue {
    static func preservingUnknownKeys(old: JSONValue, new: JSONValue, model: Any) -> JSONValue {
        let mirror = Mirror(reflecting: unwrapped(model))
        switch (old, new, mirror.displayStyle) {
        case (_, _, .dictionary):
            // 딕셔너리 키는 필드가 아니라 데이터이므로, 빠진 키는 지운 것이다.
            return new
        case (.object(let o), .object(var n), _):
            let properties = Dictionary(
                mirror.children.compactMap { c in c.label.map { ($0, c.value) } },
                uniquingKeysWith: { a, _ in a }
            )
            for (key, oldValue) in o {
                if let newValue = n[key], let child = properties[key] {
                    n[key] = preservingUnknownKeys(old: oldValue, new: newValue, model: child)
                } else if properties[key] == nil {
                    n[key] = oldValue
                }
            }
            return .object(n)
        case (.array(let o), .array(let n), _):
            let elements = Array(mirror.children.map(\.value))
            guard elements.count == n.count else { return new }
            let oldByID = Dictionary(o.compactMap { v in v["id"].map { ($0, v) } }, uniquingKeysWith: { a, _ in a })
            return .array(
                zip(n, elements).map { newElement, model in
                    guard let id = newElement["id"], let oldElement = oldByID[id] else { return newElement }
                    return preservingUnknownKeys(old: oldElement, new: newElement, model: model)
                })
        default:
            return new
        }
    }

    // `preservingUnknownKeys`가 새 값에 더할 칸이 있을 수 있으면 true다. 원문의 객체에 새 값에 없는 키가 있을 때만 더하므로 그것만
    // 본다. 배열은 합치기처럼 길이가 같을 때 `id`로 짝지어 본다. 옵셔널을 지운 칸처럼 모르는 칸이 아닌 것도 true로 보아, 그때는
    // 합치기가 모델을 보고 가린다.
    static func mayHoldUnknownKeys(old: JSONValue, new: JSONValue) -> Bool {
        switch (old, new) {
        case (.object(let o), .object(let n)):
            return o.contains { key, oldValue in n[key].map { mayHoldUnknownKeys(old: oldValue, new: $0) } ?? true }
        case (.array(let o), .array(let n)):
            guard o.count == n.count else { return false }
            let oldByID = Dictionary(o.compactMap { v in v["id"].map { ($0, v) } }, uniquingKeysWith: { a, _ in a })
            return n.contains { element in
                element["id"].flatMap { oldByID[$0] }.map { mayHoldUnknownKeys(old: $0, new: element) } ?? false
            }
        default:
            return false
        }
    }

    private static func unwrapped(_ value: Any) -> Any {
        let mirror = Mirror(reflecting: value)
        guard mirror.displayStyle == .optional, let wrapped = mirror.children.first?.value else { return value }
        return unwrapped(wrapped)
    }
}

extension JSONDecoder {
    public static var folio: JSONDecoder { JSONFormat.decoder }
}

extension JSONEncoder {
    public static var folio: JSONEncoder { JSONFormat.encoder }
}
