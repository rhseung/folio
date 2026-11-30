import ArgumentParser
import FolioActions
import FolioCore
import FolioDomain
import FolioStorage
import Foundation

enum CLI {
    @TaskLocal static var overrides: Overrides?
    @TaskLocal static var staging: Staging?

    static let appDefaults = "com.rhseung.folio"
    static let appBookmarkKey = "folio.gistBookmark"
    static let appPathKey = "folio.gistPath"

    static func gist(_ options: GlobalOptions) throws -> GISTStore {
        try gist(path: options.gist)
    }

    static func gist(path given: String?) throws -> GISTStore {
        if let s = staging { return GISTStore(url: s.folder.url) }
        if let o = overrides { return GISTStore(url: o.gist) }
        if let path = given ?? ProcessInfo.processInfo.environment["FOLIO_GIST"] {
            return GISTStore(url: URL(filePath: (path as NSString).expandingTildeInPath, directoryHint: .isDirectory))
        }
        let app = UserDefaults(suiteName: appDefaults)
        if let path = app?.string(forKey: appPathKey), FileManager.default.fileExists(atPath: path) {
            return GISTStore(url: URL(filePath: path, directoryHint: .isDirectory))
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
        // 문제집에 넣는 그림은 액션이 이것으로 그린다. 명령마다 따로 그려 넘기면 `folio run`과 MCP 도구처럼 그 일을 하지 않는
        // 길이 생긴다. 제안 단계(`folio mcp --propose`)에는 넣지 않는다. 제안은 승인한 뒤 앱이 실행하고 앱은 액션 안에서 그림을
        // 그리지 못한다. 여기서 그려 통과시키면 Claude는 만들 수 있다고 알고, 사용자는 승인할 때에야 막힌 것을 본다.
        #if os(macOS)
        if staging == nil { ctx.drawsFigure = PageRender.figurePDF }
        #endif
        return ctx
    }
}
