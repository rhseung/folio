import FolioCore
import FolioDomain
import Foundation

// `folio mcp`와 앱의 Claude 패널이 같은 선언에서 같은 도구를 만든다. 도구 이름도 같아야 패널이 두 경로의 도구 호출을
// 같게 읽는다.
public enum ToolCatalog {
    public static func name(_ command: String) -> String {
        command.replacing(" --", with: "_").replacing(" ", with: "_")
    }

    public static func actions() -> [ToolSpec] {
        guard case .object(let all) = actionSchemas(), case .array(let actions)? = all["actions"], case .object(let defs)? = all["$defs"]
        else { return [] }
        return actions.compactMap { a -> ToolSpec? in
            guard case .string(let command)? = a["command"], var input = a["input"] else { return nil }
            let used = referenced(input, defs)
            if !used.isEmpty { input["$defs"] = .object(defs.filter { used.contains($0.key) }) }
            let summary = a["summary"].flatMap { if case .string(let s) = $0 { s } else { nil } } ?? command
            let panel = Actions.all.first { $0.command == command }?.spec.panel ?? false
            return ToolSpec(
                name: name(command), command: command, summary: summary, inputSchema: input, write: true, removes: a["asks"] == .bool(true),
                panel: panel)
        }
    }

    public static func queries() -> [ToolSpec] {
        let builder = SchemaBuilder()
        return Queries.all.map { type in
            let spec = type.spec
            var input = declaredInput(spec.fields, builder.inline(type))
            let used = referenced(input, builder.defs)
            if !used.isEmpty { input["$defs"] = .object(builder.defs.filter { used.contains($0.key) }) }
            return ToolSpec(
                name: name(spec.command), command: spec.command, summary: spec.summary, inputSchema: input, write: false, removes: false,
                panel: spec.panel)
        }
    }

    public static func referenced(_ schema: JSONValue, _ defs: [String: JSONValue]) -> Set<String> {
        var found: Set<String> = []
        func walk(_ v: JSONValue) {
            switch v {
            case .object(let o):
                if case .string(let ref)? = o["$ref"], ref.hasPrefix("#/$defs/") {
                    let key = String(ref.dropFirst("#/$defs/".count))
                    if found.insert(key).inserted, let d = defs[key] { walk(d) }
                }
                o.values.forEach(walk)
            case .array(let a): a.forEach(walk)
            default: break
            }
        }
        walk(schema)
        return found
    }

    // 배열의 위치가 뜻을 지키도록 배열 요소는 비어 있어도 남긴다.
    public static func pruned(_ v: JSONValue) -> JSONValue {
        switch v {
        case .object(let o):
            return .object(
                o.compactMapValues { member in
                    switch pruned(member) {
                    case .null: nil
                    case .array(let a) where a.isEmpty: nil
                    case .object(let o) where o.isEmpty: nil
                    case let p: p
                    }
                })
        case .array(let a): return .array(a.map(pruned))
        default: return v
        }
    }

    public static func string(_ v: JSONValue) -> String {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys, .withoutEscapingSlashes]
        return (try? encoder.encode(v)).flatMap { String(bytes: $0, encoding: .utf8) } ?? ""
    }
}
