import FolioAI
import FolioCore
import FolioDomain
import FolioStorage
import Foundation

// 앱의 Claude 패널이 부르는 도구다. `folio mcp --propose`와 같은 선언에서 같은 도구를 만들고, 명령줄을 거치지 않고 액션과
// 읽기 선언을 바로 돌린다. iPad와 iPhone은 하위 프로세스를 띄울 수 없어서다.
//
// 읽기는 바로 하고, 쓰기는 폴더를 바꾸지 않고 제안으로 쌓는다. 쓰기는 답의 사본(`ProposalStage`)에서 미리 실행으로 한 번,
// 그다음 실제로 한 번 돈다. 그래야 같은 답의 다음 쓰기와 읽기가 앞 제안이 적용된 뒤의 폴더를 본다.
public final class PanelTools: ToolBox, @unchecked Sendable {
    public let tools: [ToolDefinition]
    let specs: [String: ToolSpec]
    let gist: URL
    let device: DeviceID
    let calendar: Calendar
    let now: @Sendable () -> Date
    let gradesUnlocked: @Sendable () -> Bool
    let configure: @Sendable (ActionContext) -> Void
    // 하고 싶은 일을 적은 말로 명령을 순위대로 찾는다. 순위는 검색 색인 모듈(FolioIndex)이 매겨서 이 모듈에 없고, 앱이 넣는다.
    let finds: @Sendable (_ request: String, _ specs: [ToolSpec], _ limit: Int) -> [String]
    let all: [String: ToolSpec]
    let stage = ProposalStage()
    // 답의 도구 반복은 도구를 하나씩 부르지만, 답을 멈춘 뒤에 남은 호출이 겹칠 수 있다.
    private let lock = NSLock()
    private var collected: [ActionProposal] = []

    public init(
        gist: URL, device: DeviceID, calendar: Calendar = .current, now: @escaping @Sendable () -> Date = { .now },
        gradesUnlocked: @escaping @Sendable () -> Bool, configure: @escaping @Sendable (ActionContext) -> Void = { _ in },
        finds: @escaping @Sendable (_ request: String, _ specs: [ToolSpec], _ limit: Int) -> [String] = { _, _, _ in [] }
    ) {
        self.gist = gist
        self.device = device
        self.calendar = calendar
        self.now = now
        self.gradesUnlocked = gradesUnlocked
        self.configure = configure
        self.finds = finds
        let every = ToolCatalog.actions() + ToolCatalog.queries()
        all = Dictionary(every.map { ($0.command, $0) }, uniquingKeysWith: { a, _ in a })
        let specs = every.filter(\.panel) + ToolCatalog.general()
        self.specs = Dictionary(specs.map { ($0.name, $0) }, uniquingKeysWith: { a, _ in a })
        tools = specs.map { ToolDefinition(name: $0.name, description: Self.description(of: $0), inputSchema: $0.inputSchema) }
    }

    static func description(of spec: ToolSpec) -> String {
        let removes = spec.removes ? " " + String(localized: .claudeToolsRemovesNote) : ""
        return spec.summary + removes
    }

    public func proposals() -> [ActionProposal] { lock.withLock { collected } }

    public func call(_ name: String, input: JSONValue) -> ToolOutput {
        lock.withLock { run(name, input) }
    }

    func run(_ name: String, _ input: JSONValue) -> ToolOutput {
        switch name {
        case ToolCatalog.searchTool: return search(input)
        case ToolCatalog.runTool: return runAny(input)
        default: break
        }
        guard let spec = specs[name] else { return .failure(String(localized: .claudeToolsUnknown(name))) }
        return run(spec, input)
    }

    func run(_ spec: ToolSpec, _ input: JSONValue) -> ToolOutput {
        let name = spec.name
        do {
            if spec.write {
                guard let type = Actions.all.first(where: { $0.command == spec.command }) else {
                    return .failure(String(localized: .claudeToolsUnknown(name)))
                }
                return try propose(type, input)
            }
            guard let type = Queries.all.first(where: { $0.spec.command == spec.command }) else {
                return .failure(String(localized: .claudeToolsUnknown(name)))
            }
            return try read(type, input)
        } catch {
            return .failure(Self.message(error))
        }
    }

    // MARK: Any action

    func search(_ input: JSONValue) -> ToolOutput {
        guard case .string(let query)? = input["query"], !query.trimmingCharacters(in: .whitespaces).isEmpty else {
            return .failure(ToolCatalog.searchNoQuery())
        }
        let found = finds(query, Array(all.values).sorted { $0.command < $1.command }, ToolCatalog.searchMost * 2)
            .compactMap { all[$0] }.prefix(ToolCatalog.searchLimit(input))
            .map { t -> JSONValue in
                var one: JSONValue = [
                    "command": .string(t.command), "summary": .string(Self.description(of: t)), "write": .bool(t.write),
                    "inputSchema": t.inputSchema, "examples": .array(t.examples.map(JSONValue.string)),
                ]
                if specs[t.name] != nil { one["tool"] = .string(t.name) }
                return one
            }
        guard !found.isEmpty else { return .failure(ToolCatalog.noMatch(query)) }
        return ToolOutput([.text(ToolCatalog.string(ToolCatalog.pruned(.array(Array(found)))))])
    }

    func runAny(_ input: JSONValue) -> ToolOutput {
        guard case .string(let given)? = input["action"] else { return .failure(ToolCatalog.runNoAction()) }
        let name = given.trimmingCharacters(in: .whitespaces).replacing(/^folio\s+/, with: "")
        guard let spec = all[name] ?? all.values.first(where: { $0.name == name }) else {
            return .failure(ToolCatalog.runUnknown(name))
        }
        let object = input["input"] ?? [:]
        guard case .object = object else { return .failure(String(localized: .resolveNotObject)) }
        return run(spec, object)
    }

    // MARK: Reads

    func read<Q: Query>(_ type: Q.Type, _ input: JSONValue) throws -> ToolOutput {
        if Q.spec.grades, !gradesUnlocked() { return .failure(String(localized: .claudeToolsGradesLocked)) }
        // 이 기기의 색인은 사본에 없으므로 실제 폴더로 읽는다.
        let folder = Q.self is any LocalIndexRead.Type ? nil : stage.folder
        let ctx = context(folder?.url ?? gist, dryRun: true)
        let reading = ReadContext(ctx)
        let result = try inside(folder) {
            let query = try Self.decode(Q.self, try Resolver(ctx).resolved(input, Q.spec.fields))
            return try query.read(reading)
        }
        let pictures = reading.pictures
        var blocks: [ContentBlock] = []
        if let text = result as? String {
            blocks.append(.text(text))
        } else {
            let value = try JSONValue(Self.placed(result, pictures))
            if folder != nil, stage.staged > 0 {
                blocks.append(.text(String(localized: .claudeToolsStagedRead(stage.staged))))
                blocks.append(.text(ToolCatalog.string(ToolCatalog.pruned(stage.marked(value)))))
            } else {
                blocks.append(.text(ToolCatalog.string(ToolCatalog.pruned(value))))
            }
        }
        for p in pictures { blocks += [.text(p.label), .image(p.data, mediaType: p.mimeType)] }
        return ToolOutput(blocks)
    }

    // 그림은 이미지 블록 앞에 이름표를 두므로, 결과에는 그 이름표를 그대로 둔다.
    static func placed<R: Encodable>(_ result: R, _ pictures: [ReadPicture]) -> any Encodable {
        guard var reading = result as? any PictureReading else { return result }
        reading.place(Dictionary(pictures.map { ($0.label, $0.label) }, uniquingKeysWith: { a, _ in a }))
        return reading
    }

    // MARK: Writes

    func propose<A: Action>(_ type: A.Type, _ input: JSONValue) throws -> ToolOutput {
        let folder = stage.copy(of: gist)
        let root = folder?.url ?? gist

        let preview = context(root, dryRun: true)
        let action = try inside(folder) { try Self.action(A.self, input, preview) }
        // 문제집을 만드는 액션은 사본에서 실제로 돌리지 않는다. Tectonic 빌드가 몇 초 걸리고, 그림은 앱의 main actor에서만
        // 그릴 수 있다. 그래서 만든 문제집에 기대는 뒤의 제안은 문제집을 먼저 적용해야 통과한다(`Workspace.stagedRefusal`).
        let stages = folder != nil && ActionProposal.stages(A.command) && !(action is any CollectionMaking)
        // 승인한 앱도 제안 ID를 씨앗으로 돌리므로(`NewID`) 액션이 안에서 만드는 항목의 ID가 미리 실행과 같다.
        let id = UUID()
        try NewID.seeded(by: id) { try inside(folder) { try action.run(preview) } }
        var ran = preview
        if stages {
            ran = context(root, dryRun: false)
            try NewID.seeded(by: id) { try inside(folder) { try action.run(ran) } }
        }

        let encoded = try JSONValue(action)
        let after = stage.staged > 0 && !runs(action, on: gist) ? stage.earlier(encoded) : []
        stage.record(stages ? Self.made(ran) : ProposalStage.Made(items: [:], paths: []))
        let proposal = ActionProposal(id: id, command: A.command, input: encoded, after: after.isEmpty ? nil : after)
        collected.append(proposal)

        let result: JSONValue = [
            "action": .string(A.command), "dryRun": true, "made": preview.made.map { .string($0.uuidString) } ?? .null,
            "changes": try JSONValue(preview.changes.coalesced()), "notes": .array(preview.notes.map(JSONValue.string)),
        ]
        return ToolOutput([.text(String(localized: .claudeToolsPropose)), .text(ToolCatalog.string(ToolCatalog.pruned(result)))])
    }

    // 앞 제안에 기대는 쓰기(방금 제안한 단원의 쪽)는 실제 폴더에서는 막힌다. 그 쓰기만 앞 제안 뒤에 승인하게 한다.
    func runs<A: Action>(_ action: A, on gist: URL) -> Bool {
        let ctx = context(gist, dryRun: true)
        return (try? action.run(ctx)) != nil
    }

    static func action<A: Action>(_ type: A.Type, _ input: JSONValue, _ ctx: ActionContext) throws -> A {
        var o = try Resolver(ctx).resolved(input, A.spec.fields)
        if let (key, current) = try A.currentFile(ctx), let given = o[key] { o[key] = current.overlaid(with: given) }
        return try decode(A.self, o)
    }

    static func made(_ ctx: ActionContext) -> ProposalStage.Made {
        var result: JSONValue = ["changes": (try? JSONValue(ctx.changes)) ?? []]
        if let made = ctx.made { result["made"] = .string(made.uuidString) }
        return ProposalStage.made(from: ToolCatalog.string(result))
    }

    // MARK: Helpers

    func context(_ root: URL, dryRun: Bool) -> ActionContext {
        let ctx = ActionContext(gist: GISTStore(url: root), device: device, now: now(), calendar: calendar, dryRun: dryRun)
        configure(ctx)
        return ctx
    }

    func inside<T>(_ folder: StagedFolder?, _ body: () throws -> T) rethrows -> T {
        guard let folder else { return try body() }
        return try folder.run(body)
    }

    static func decode<T: Decodable>(_ type: T.Type, _ object: [String: JSONValue]) throws -> T {
        do {
            return try JSONDecoder.folio.decode(T.self, from: JSONEncoder().encode(JSONValue.object(object)))
        } catch let error as DecodingError {
            throw ActionError.input(String(localized: .claudeToolsBadInput(error.summary)))
        }
    }

    static func message(_ error: any Error) -> String {
        switch error {
        case let e as ResolveError: e.text
        case let e as ActionError: e.description
        default: String(describing: error)
        }
    }
}
