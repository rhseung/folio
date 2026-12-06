import FolioCore
import FolioDomain
import Foundation

public struct ClaudeClient: Sendable {
    let provider: any ClaudeProvider
    var configs: [ClaudeTask: TaskConfig]
    let onUsage: @Sendable (APIUsageEvent) -> Void
    // Models API에서 읽은 모델이다. 고른 effort를 그 모델이 받지 않으면 요청을 만들 때 가까운 단계로 바꾼다. 대화마다 모델만
    // 바꿀 수 있어서, 작업의 effort가 그 모델에 없을 수 있다.
    var models: [String: ModelInfo]

    public init(
        provider: any ClaudeProvider, overrides: [ClaudeTask: TaskConfig] = [:], models: [ModelInfo] = [],
        onUsage: @escaping @Sendable (APIUsageEvent) -> Void = { _ in }
    ) {
        self.provider = provider
        self.configs = overrides
        self.models = Dictionary(models.map { ($0.id, $0) }) { first, _ in first }
        self.onUsage = onUsage
    }

    // 한 작업의 모델만 바꾼 사본이다. effort와 출력 길이는 그 작업의 값을 그대로 쓴다.
    public func choosing(_ model: String?, for task: ClaudeTask) -> ClaudeClient {
        guard let model else { return self }
        var client = self
        client.configs[task] = TaskConfig(model: model, effort: config(task).effort, maxTokens: config(task).maxTokens)
        return client
    }

    func config(_ task: ClaudeTask) -> TaskConfig {
        configs[task] ?? TaskConfig.defaults(for: task)
    }

    func request(_ task: ClaudeTask, system: [ContentBlock], messages: [Message], schema: JSONValue? = nil) throws -> MessagesRequest {
        let c = config(task)
        guard !c.model.isEmpty || provider.picksModel else { throw ClaudeError.noModel }
        return MessagesRequest(
            model: c.model, max_tokens: c.maxTokens, system: system.isEmpty ? nil : system, messages: messages,
            output_config: OutputConfig(
                effort: models[c.model]?.effort(nearest: c.effort) ?? c.effort, format: schema.map { OutputConfig.Format(schema: $0) }),
            fallbacks: c.supportsFallback ? "default" : nil
        )
    }

    public func text(
        _ task: ClaudeTask, system: [ContentBlock], messages: [Message], tools: (any ToolBox)? = nil, budget: AnswerBudget? = nil,
        onEvent: (@Sendable (StreamEvent) -> Void)? = nil
    ) async throws -> MessagesResponse {
        var req = try request(task, system: system, messages: messages)
        var spent = 0
        func sent(_ response: MessagesResponse) {
            guard budget != nil else { return }
            spent += response.usage.freshTokens
            onEvent?(.spent(spent))
        }
        guard let tools, !tools.tools.isEmpty else {
            let response = try await send(task, req, onEvent: onEvent)
            sent(response)
            return response
        }
        var definitions = tools.tools
        // 도구 정의는 요청마다 같은 앞부분이므로 끝에 캐시 지점을 찍는다. 도구를 돌 때마다 이 앞부분을 다시 보내기 때문이다.
        definitions[definitions.count - 1].cacheControl = CacheControl()
        req.tools = definitions
        var usage = Usage(input_tokens: 0, output_tokens: 0)
        var cap = budget?.cap ?? .max
        while true {
            // 도구를 돌 때마다 앞의 대화를 모두 다시 보내므로, 이번 요청의 끝에 캐시 지점을 둔다. 다음 요청은 그 지점까지를 캐시에서
            // 읽는다. 지점은 이번 요청에만 찍고 `req`에는 남기지 않는다. 남기면 지점이 요청마다 하나씩 늘어 한도인 네 개를 넘는다.
            var marked = req
            if req.cachePoints < MessagesRequest.cacheLimit { marked.messages = req.messages.cachedToEnd }
            var response = try await send(task, marked, onEvent: onEvent)
            usage += response.usage
            sent(response)
            let uses = response.content.compactMap(\.toolUse)
            var ends = response.stop_reason != "tool_use" || uses.isEmpty
            // 상한은 다음 요청을 보내기 전에만 본다. 이미 쓴 요청은 되돌릴 수 없고, 도구를 돌려 놓고 그 결과를 보내지 않으면 버리는 일이다.
            if !ends, let budget, spent >= cap {
                if await budget.extend(spent) { cap += budget.cap } else { response.capped = true; ends = true }
            }
            guard !ends else {
                response.usage = usage
                let proposals = await tools.proposals()
                response.proposals = proposals.isEmpty ? nil : proposals
                return response
            }
            req.messages.append(Message(role: .assistant, content: response.content))
            var results: [ContentBlock] = []
            for use in uses {
                try Task.checkCancellation()
                if let onEvent, !provider.streams {
                    onEvent(.tool(use.name))
                    if let data = try? JSONEncoder().encode(use.input), let input = String(bytes: data, encoding: .utf8) {
                        onEvent(.toolInput(input))
                    }
                }
                let output = await tools.call(use.name, input: use.input)
                results.append(.toolResult(id: use.id, content: output.content, isError: output.isError))
            }
            req.messages.append(Message(role: .user, content: results))
            if !provider.streams { onEvent?(.turn) }
        }
    }

    public func structured<T: Decodable & Sendable>(
        _ task: ClaudeTask, as _: T.Type, schema: JSONValue,
        system: [ContentBlock], messages: [Message]
    ) async throws -> T {
        let req = try request(task, system: system, messages: messages, schema: schema)
        var lastError = ""
        for _ in 0..<2 {
            let response = try await send(task, req)
            do {
                return try JSONDecoder().decode(T.self, from: Data(response.text.utf8))
            } catch {
                lastError = String(describing: error)
            }
        }
        throw ClaudeError.invalidOutput(lastError)
    }

    func send(_ task: ClaudeTask, _ request: MessagesRequest, onEvent: (@Sendable (StreamEvent) -> Void)? = nil) async throws
        -> MessagesResponse
    {
        let response = if let onEvent { try await provider.send(request, onEvent: onEvent) } else { try await provider.send(request) }
        onUsage(APIUsageEvent(task: task, model: response.model, usage: response.usage))
        switch response.stop_reason {
        case "refusal": throw ClaudeError.refused
        case "max_tokens": throw ClaudeError.truncated
        default: return response
        }
    }
}
