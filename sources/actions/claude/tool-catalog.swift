import FolioCore
import FolioDomain
import Foundation

// `folio mcp`와 앱의 Claude 패널이 같은 선언에서 같은 도구를 만든다. 도구 이름도 같아야 패널이 두 경로의 도구 호출을
// 같게 읽는다.
public enum ToolCatalog {
    // 요청에 든 말을 명령의 낱말로 넓힌다. 명령 이름이 영어라 한국어 요청이 이름에 맞지 않기 때문이다.
    public static let synonyms: [(String, [String])] = [
        ("할 일", ["assignment", "plan"]), ("할일", ["assignment", "plan"]), ("과제", ["assignment"]), ("숙제", ["assignment"]),
        ("마감", ["assignment", "due"]), ("제출", ["assignment", "status"]),
        ("시험", ["exam"]), ("중간", ["exam"]), ("기말", ["exam"]), ("범위", ["scope"]), ("공부 계획", ["plan"]), ("계획", ["plan"]),
        ("회차", ["session"]), ("수업", ["session"]), ("강의", ["session"]), ("휴강", ["session", "set"]), ("보강", ["session", "add"]),
        ("출석", ["attendance"]), ("결석", ["attendance"]), ("지각", ["attendance"]), ("공결", ["attendance"]),
        ("단원", ["unit"]), ("챕터", ["unit"]), ("연결", ["link"]),
        ("점수", ["score"]), ("성적 항목", ["component"]), ("비율", ["component"]), ("성적표", ["transcript"]), ("학점", ["gpa", "transcript"]),
        ("평점", ["gpa"]), ("졸업", ["requirement"]), ("잠금 해제", ["unlock"]), ("잠금 풀", ["unlock"]), ("잠그", ["lock"]),
        ("노트", ["note"]), ("메모", ["note"]), ("자료", ["material"]), ("파일", ["material"]), ("pdf", ["material"]),
        ("공부", ["study"]), ("오답", ["study"]), ("카드", ["card"]), ("문제", ["problem", "problem-set"]),
        ("학기", ["semester"]), ("과목", ["course"]), ("교수", ["catalog"]), ("설정", ["settings"]),
        ("백업", ["backup"]), ("되돌", ["undo", "restore"]), ("검색", ["search"]), ("찾", ["search"]), ("오늘", ["today"]),
        ("가져오", ["import"]), ("노션", ["import", "notion"]), ("캘린더", ["import", "calendar"]), ("점검", ["check"]), ("정리 도구", ["cleanup"]),
        ("추가", ["add"]), ("만들", ["add"]), ("생성", ["add"]), ("등록", ["add", "track"]), ("새", ["add"]), ("넣", ["add"]),
        ("바꾸", ["set"]), ("바꿔", ["set"]), ("수정", ["set"]), ("변경", ["set"]), ("고치", ["set"]), ("고쳐", ["set"]), ("이름", ["set", "rename"]),
        ("지우", ["rm"]), ("지워", ["rm"]), ("삭제", ["rm"]), ("제거", ["rm"]), ("없애", ["rm"]),
        ("보기", ["show", "list"]), ("보여", ["show", "list"]), ("확인", ["show", "list"]), ("조회", ["show", "list"]), ("목록", ["list"]),
        ("기록", ["solve", "add"]), ("풀었", ["solve"]), ("채점", ["solve", "verdict"]), ("옮기", ["move"]), ("순서", ["move"]),
    ]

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
            let spec = Actions.all.first { $0.command == command }?.spec
            return ToolSpec(
                name: name(command), command: command, summary: summary, inputSchema: input, write: true, removes: a["asks"] == .bool(true),
                panel: spec?.panel ?? false, phrases: spec?.phrases ?? [], examples: spec?.examples ?? [])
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
                panel: spec.panel, staged: !(type is any LocalIndexRead.Type), phrases: spec.phrases, examples: spec.examples)
        }
    }

    // MARK: Any action

    public static let searchTool = "action_search"
    public static let runTool = "action_run"
    public static let searchMost = 10

    // 패널에 처음부터 열지 않은 액션과 읽기를 찾아 부르는 두 도구다. 도구 목록을 줄여 답마다 붙는 맥락을 줄인다.
    public static func general() -> [ToolSpec] {
        let search: JSONValue = [
            "type": "object",
            "properties": [
                "query": ["type": "string", "description": .string(String(localized: .mcpSearchQueryHelp))],
                "limit": ["type": "integer", "minimum": .number(1), "maximum": .number(Double(searchMost))],
            ],
            "required": .array(["query"]),
        ]
        let run: JSONValue = [
            "type": "object",
            "properties": [
                "action": ["type": "string", "description": .string(String(localized: .mcpRunActionHelp))],
                "input": ["type": "object", "description": .string(String(localized: .mcpRunInputHelp))],
            ],
            "required": .array(["action"]),
        ]
        return [
            ToolSpec(
                name: searchTool, command: "", summary: String(localized: .mcpSearchDescription), inputSchema: search, write: false,
                removes: false, panel: true, title: String(localized: .mcpSearchTitle)),
            ToolSpec(
                name: runTool, command: "", summary: String(localized: .mcpRunDescription), inputSchema: run, write: true, removes: true,
                panel: true, title: String(localized: .mcpRunTitle)),
        ]
    }

    public static func searchLimit(_ input: JSONValue) -> Int {
        // `Int(1e300)`은 멈추므로 Double로 자른다.
        if case .number(let n)? = input["limit"] { Int(min(max(n, 1), Double(searchMost))) } else { 5 }
    }

    public static func searchNoQuery() -> String { String(localized: .mcpSearchNoQuery) }
    public static func noMatch(_ query: String) -> String { String(localized: .finderNoMatch(query)) }
    public static func runNoAction() -> String { String(localized: .mcpRunNoAction) }
    public static func runUnknown(_ name: String) -> String { String(localized: .mcpRunUnknown(name)) }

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
