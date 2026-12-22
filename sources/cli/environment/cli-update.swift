import FolioDomain
import Foundation

// Mac 앱은 TestFlight가 바꾸고, CLI는 그 앱 번들에 든 압축본(`folio-cli.zip`)을 사용자의 셸이 풀어 쓴다. 그래서 CLI가
// 실행될 때마다 `/Applications/Folio.app`의 버전과 자기 버전을 비교해, 다르면 번들의 `install-cli.sh`로 다시 풀고 새 CLI로
// 다시 실행한다. 앱이 직접 풀지 않는 이유는 `install-cli.sh`의 머리 주석에 있다(샌드박스 앱이 쓴 CLI는 격리되어 죽는다).
enum CLIUpdate {
    static let app = URL(filePath: "/Applications/Folio.app", directoryHint: .isDirectory)
    // 다시 실행한 CLI와 스크립트가 부른 CLI가 또 바꾸지 않도록 표시한다. 사용자가 켜 두면 갱신을 끈다.
    static let doneKey = "FOLIO_CLI_UPDATED"

    struct Situation: Equatable {
        var executable: URL
        var home: URL
        var mine: String
        var appVersion: String?
        var appHasCLI: Bool
        var environment: [String: String]
    }

    // `install-cli`로 깐 개발 빌드(자리표시 버전)나 `swift run`처럼 `~/.local/lib/folio` 밖에서 도는 CLI는 바꾸지 않는다.
    // 그러지 않으면 브랜치에서 깐 CLI가 다음 실행에서 앱의 CLI로 되돌아간다.
    static func needsUpdate(_ s: Situation) -> Bool {
        guard s.environment[doneKey] == nil, s.mine != "0.0.0", s.appHasCLI, let appVersion = s.appVersion, appVersion != s.mine
        else { return false }
        let installed = s.home.appending(path: ".local/lib/folio/folio").standardizedFileURL.path
        return s.executable.standardizedFileURL.path == installed
    }

    static func current(environment: [String: String]) -> Situation {
        let resources = app.appending(path: "Contents/Resources")
        let info = NSDictionary(contentsOf: app.appending(path: "Contents/Info.plist"))
        return Situation(
            executable: (Bundle.main.executableURL ?? URL(filePath: CommandLine.arguments[0])).resolvingSymlinksInPath(),
            home: FileManager.default.homeDirectoryForCurrentUser,
            mine: FolioVersion.marketing,
            appVersion: info?["CFBundleShortVersionString"] as? String,
            appHasCLI: FileManager.default.fileExists(atPath: resources.appending(path: "folio-cli.zip").path),
            environment: environment)
    }

    // 실패하면 알리고 지금 CLI로 계속한다. 명령 하나가 갱신 때문에 막히면 안 된다.
    static func runIfNeeded(environment: [String: String]) {
        let s = current(environment: environment)
        guard needsUpdate(s), let appVersion = s.appVersion else { return }
        let script = Process()
        script.executableURL = URL(filePath: "/bin/bash")
        script.arguments = [app.appending(path: "Contents/Resources/install-cli.sh").path, "--quiet"]
        // 표준 출력이 MCP처럼 프로토콜인 명령이 있으므로 스크립트의 출력은 모두 표준 오류로 보낸다.
        script.standardOutput = FileHandle.standardError
        script.standardError = FileHandle.standardError
        do {
            try script.run()
            script.waitUntilExit()
        } catch {
            warn(String(localized: .cliUpdateFailed(appVersion)))
            return
        }
        guard script.terminationStatus == 0 else {
            warn(String(localized: .cliUpdateFailed(appVersion)))
            return
        }
        warn(String(localized: .cliUpdated(s.mine, appVersion)).styled(.dim))
        setenv(doneKey, "1", 1)
        let path = s.home.appending(path: ".local/lib/folio/folio").path
        let argv = [path] + CommandLine.arguments.dropFirst()
        var cArgs = argv.map { strdup($0) } + [nil]
        execv(path, &cArgs)
        // execv가 돌아왔으면 새 CLI를 띄우지 못한 것이다. 풀린 파일은 다음 실행이 쓴다.
        warn(String(localized: .cliUpdateFailed(appVersion)))
    }
}
