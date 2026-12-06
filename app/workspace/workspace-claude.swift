import FolioAI
import FolioActions
import FolioCore
import FolioDomain
import FolioIndex
import FolioStorage
import Foundation

extension Workspace {
    var usesSubscription: Bool {
        #if os(macOS)
        UserDefaults.standard.object(forKey: Self.subscriptionKey) as? Bool ?? true
        #else
        false
        #endif
    }
    static let subscriptionKey = "claude.subscription"

    var claudeReady: Bool {
        _ = claudeRevision
        // 테스트 host나 미리보기는 이 Mac의 Claude에 닿으면 안 된다. 지금은 렉처를 더하면 바로 Claude에 묻는데, 그러면 테스트가
        // 실제 답을 기다리고 비용을 내고 그 답에 기대게 된다. 테스트는 가짜 프로바이더를 준다.
        guard !LocalFolders.isIsolated() else { return false }
        #if os(macOS)
        if usesSubscription { return CLIProvider.find() != nil }
        #endif
        return !(APIKeyStore.read() ?? "").isEmpty
    }

    // 과목이 없으면 과목 밖 대화다. GIST 폴더에서 돌고, 사용량은 GIST 폴더의 기록에 남긴다.
    func claude(for course: LoadedCourse?, folioTools: Bool = false) -> ClaudeClient {
        #if os(macOS)
        if usesSubscription, let executable = CLIProvider.find() {
            let tools =
                folioTools
                ? CLIProvider.findFolio().flatMap { folio in gist.map { CLIProvider.FolioTools(executable: folio, gist: $0.url) } } : nil
            // 구독으로 처리하는 호출이므로 API 사용량과 비용 기록에 넣지 않는다.
            let folder = course?.store.url ?? gist?.url ?? FileManager.default.temporaryDirectory
            return ClaudeClient(
                provider: CLIProvider(executable: executable, workingDirectory: folder, folio: tools), overrides: TaskConfig.table(settings)
            )
        }
        #endif
        let log = course?.store.log ?? gist?.log, device = device
        return ClaudeClient(
            provider: APIProvider(apiKey: { APIKeyStore.read() }), overrides: TaskConfig.table(settings), models: claudeModels
        ) { event in
            try? log?.append(event, device: device, at: .now)
        }
    }

    // 패널이 API 키로 부를 때 넘기는 도구다. Claude Code 경로는 `folio mcp --propose`를 스스로 띄우므로 넘기지 않는다.
    // 성적 잠금은 질문을 보낸 때의 상태로 정한다. 답하는 도중에 잠그거나 풀어도 그 답에는 바뀌지 않는다.
    func panelTools() -> PanelTools? {
        #if os(macOS)
        if usesSubscription, CLIProvider.find() != nil { return nil }
        #endif
        guard let gist else { return nil }
        let unlocked = gradesUnlocked
        // 검색은 답이 쌓은 제안의 사본이 아니라 이 기기의 색인으로 읽으므로, 사본의 맥락에도 실제 폴더를 넘긴다.
        return PanelTools(
            gist: gist.url, device: device, calendar: calendar, gradesUnlocked: { unlocked },
            configure: { ctx in
                ctx.drawsFigure = Self.drawsBeforeRunning
                ctx.searches = { request in
                    let index = try SearchStore.local(for: gist)
                    try index.refresh(gist)
                    return try index.search(request.words, kinds: request.kinds, courses: request.courses, limit: request.limit)
                }
            },
            finds: { request, specs, limit in
                let entries = specs.map {
                    CommandFinder.Entry(
                        path: $0.command, abstract: $0.summary, phrases: $0.phrases.joined(separator: " · "),
                        body: $0.examples.joined(separator: "\n"))
                }
                let asked = CommandFinder.request(request, synonyms: ToolCatalog.synonyms)
                return CommandFinder.rank(asked, in: entries, limit: limit).map { entries[$0.index].path }
            })
    }

    func action(_ proposal: ActionProposal) -> (any Action)? {
        guard let type = Actions.all.first(where: { $0.command == proposal.command }) else { return nil }
        return try? Self.decode(type, proposal.input)
    }

    private static func decode<A: Action>(_ type: A.Type, _ input: JSONValue) throws -> A {
        try JSONDecoder.folio.decode(A.self, from: JSONEncoder().encode(input))
    }

    // 한 기간의 사용량이다. 관리자 키가 있으면 Anthropic이 집계한 금액으로, 없거나 읽지 못하면 이 기기들의 기록에서 센 토큰으로
    // 준다. 작업별 토큰은 Anthropic이 모르므로 늘 기록에서 센다. 모든 과목의 로그를 읽으므로 main actor 밖에서 센다.
    func usage(_ period: UsageSummary.Period) async -> (summary: UsageSummary, failure: String?) {
        let (stores, gist, calendar, now) = (courses.map(\.store), gist, calendar, liveNow)
        let local = await Task.detached(priority: .userInitiated) {
            let events = stores.flatMap { store in ((try? store.log.readAll()) ?? []).events(APIUsageEvent.self) }
            let outside = ((try? gist?.log.readAll()) ?? []).events(APIUsageEvent.self)
            let (start, end) = period.range(now: now, calendar: calendar)
            return UsageSummary.local(
                events + outside, from: start, to: end, previous: period.previous(now: now, calendar: calendar), calendar: calendar)
        }.value
        // 테스트 host와 미리보기는 이 Mac의 키로 Anthropic에 닿으면 안 된다.
        guard !LocalFolders.isIsolated(), let admin = AdminKeyStore.read(), !admin.isEmpty else { return (local, nil) }
        do {
            // Anthropic은 하루를 UTC로 나눈다. 끝은 아직 오지 않은 날을 묻지 않게 내일 0시에서 자른다.
            let utc = Self.utc
            let (start, end) = period.range(now: now, calendar: utc)
            let before = period.previous(now: now, calendar: utc)
            let through = min(end, utc.date(byAdding: .day, value: 1, to: utc.startOfDay(for: now)) ?? end)
            let api = AdminAPI(key: { admin })
            let key = try await api.keyID(endingWith: String((APIKeyStore.read() ?? "").suffix(4)))
            async let daily = api.rows(.cost, from: start, to: through, daily: true, groupBy: ["model"], apiKey: key)
            async let kinds = api.rows(.cost, from: start, to: through, groupBy: ["token_type"], apiKey: key)
            async let tokens = api.rows(.usage, from: start, to: through, apiKey: key)
            async let earlier = api.rows(.cost, from: before.start, to: before.end, apiKey: key)
            let organization = key == nil ? nil : try await api.rows(.cost, from: start, to: through)
            var billed = UsageSummary.billed(
                daily: try await daily, kinds: try await kinds, usage: try await tokens, organization: organization,
                previous: try await earlier, from: start, to: end)
            billed.tasks = local.tasks
            return (billed, nil)
        } catch {
            return (local, ClaudeFailure.message(for: error))
        }
    }

    static var utc: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = .gmt
        return calendar
    }
}

extension Workspace {
    // 로고 에셋(`logo-<계열>`)이 있는 모델 계열이다. OpenRouter로 다른 계열이 들어오면 에셋과 함께 더한다.
    static let modelLogos: Set<String> = ["claude"]

    // 모델 메뉴의 항목이다. 앱에 모델 목록을 두지 않고 Models API가 준 것을 보인다. `chosen`은 작업 표에 지금 있는 모델이다.
    func modelOptions(_ chosen: [String]) -> [ModelOption] {
        ModelInfo.menu(claudeModels, chosen: chosen).map { info in
            let family = ModelName.family(info.id)
            return ModelOption(id: info.id, name: info.name, logo: Self.modelLogos.contains(family) ? "logo-\(family)" : nil)
        }
    }

    // 실행마다 한 번 읽고, 키나 연결 방식이 바뀌면 다시 읽는다. 읽지 못하면 다음에 메뉴를 가진 화면이 열릴 때 다시 해 본다.
    // Claude Code 경로는 키가 없어 읽지 않는다.
    func loadModels() async {
        guard claudeReady, !usesSubscription, claudeModelsRevision != claudeRevision else { return }
        let revision = claudeRevision
        claudeModelsRevision = revision
        do {
            let models = try await APIProvider(apiKey: { APIKeyStore.read() }).models()
            if claudeRevision == revision { claudeModels = models }
        } catch {
            if claudeModelsRevision == revision { claudeModelsRevision = nil }
        }
    }
}
