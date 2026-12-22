import ArgumentParser
import FolioActions
import FolioCore
import FolioDomain
import FolioIndex
import FolioStorage
import Foundation

enum CLI {
    @TaskLocal static var overrides: Overrides?
    @TaskLocal static var staging: Staging?
    // 변경 기록에 남길, 명령을 시킨 곳이다. `folio mcp`가 도구를 돌리는 동안 `.mcp`로 바꾼다.
    @TaskLocal static var source = HistorySource.cli

    static let appDefaults = "com.rhseung.folio"
    static let appBookmarkKey = "folio.gistBookmark"
    static let appPathKey = "folio.gistPath"
    // TestFlight의 샌드박스 앱은 자기 설정을 컨테이너에 두므로 연 폴더를 이 도메인에도 남긴다(`Workspace.sharedDefaults`).
    // `appDefaults`는 샌드박스 전의 앱과 개발 빌드가 남긴 것이다.
    static let sharedDefaults = "com.rhseung.folio.shared"

    // 앱 번들의 CLI로 바꿔야 하면 바꾸고 새 CLI로 다시 실행한다(`CLIUpdate`). 명령을 해석하기 전에 부른다.
    static func updateFromApp() { CLIUpdate.runIfNeeded(environment: ProcessInfo.processInfo.environment) }

    static func gist(_ options: GlobalOptions) throws -> GISTStore {
        try gist(path: options.gist)
    }

    static func gist(path given: String?) throws -> GISTStore {
        if let s = staging { return GISTStore(url: s.folder.url) }
        if let o = overrides { return GISTStore(url: o.gist) }
        if let path = given ?? ProcessInfo.processInfo.environment["FOLIO_GIST"] {
            return GISTStore(url: URL(filePath: (path as NSString).expandingTildeInPath, directoryHint: .isDirectory))
        }
        // 앱과 같은 순서다(`Workspace.openAtLaunch`). 앱이 기억한 경로와 북마크는 옮기고 남긴 옛 폴더를 가리킬 수 있어서,
        // 컨테이너에 GIST 폴더가 있으면 그것을 먼저 쓴다. 그러지 않으면 새 앱을 아직 띄우지 않은 Mac에서 옛 사본에 쓴다.
        if let container = CloudContainer.documents(), CloudContainer.holdsGIST(container) {
            return GISTStore(url: container)
        }
        let app = UserDefaults(suiteName: appDefaults)
        for defaults in [UserDefaults(suiteName: sharedDefaults), app] {
            if let path = defaults?.string(forKey: appPathKey), FileManager.default.fileExists(atPath: path) {
                return GISTStore(url: URL(filePath: path, directoryHint: .isDirectory))
            }
        }
        var stale = false
        if let data = app?.data(forKey: appBookmarkKey),
            let url = try? URL(resolvingBookmarkData: data, options: .withoutUI, bookmarkDataIsStale: &stale)
        {
            return GISTStore(url: url)
        }
        throw CLIError(
            exit: .usage, message: String(localized: .gistUnknown),
            hints: [String(localized: .gistUnknownHintOption), String(localized: .gistUnknownHintEnv)])
    }

    // Mac 앱과 같은 로그 파일에 줄을 더하지 않도록 자기 ID를 따로 둔다.
    static var device: DeviceID {
        overrides?.device ?? LocalDevice.id(in: UserDefaults(suiteName: "com.rhseung.folio.cli") ?? .standard)
    }

    static var now: Date { overrides?.now ?? .now }

    static func context(_ options: GlobalOptions) throws -> ActionContext {
        Picker.enable(options)
        let ctx = ActionContext(gist: try gist(options), device: device, now: now, dryRun: options.dryRun && staging?.writes != true)
        // 제안을 미리 돌리는 사본에는 기록하지 않는다. 승인한 뒤 실제 폴더에서 돌 때 앱이 기록한다.
        if staging == nil { (ctx.source, ctx.machine) = (source, "Mac") }  // strings: data, a device name
        // 문제집에 넣는 그림은 액션이 이것으로 그린다. 명령마다 따로 그려 넘기면 `folio run`과 MCP 도구처럼 그 일을 하지 않는
        // 길이 생긴다.
        #if os(macOS)
        ctx.drawsFigure = PageRender.figurePDF
        #endif
        let gist = ctx.gist
        let progress = isatty(STDERR_FILENO) == 1 && !options.json
        ctx.searches = { request in
            let index = try overrides == nil ? SearchStore.local(for: gist) : SearchStore(url: nil)
            try index.refresh(gist) { done, total in
                guard progress else { return }
                FileHandle.standardError.write(
                    Data((done < total ? "\r" + String(localized: .searchIndexing(done, total)) : "\r\u{1B}[2K").utf8))
            }
            return try index.search(request.words, kinds: request.kinds, courses: request.courses, limit: request.limit)
        }
        return ctx
    }
}
