#if os(macOS)
import Foundation

// 앱은 CLI를 직접 깔지 않는다. 앱이 띄운 프로세스도 샌드박스 안에서 돌아 `~/.local`에 쓰지 못하고, 샌드박스 앱이 쓴 파일에는
// 격리 표시가 붙어 CLI가 실행하자마자 죽기 때문이다(`install-cli.sh`의 머리 주석). 그래서 Terminal에게 번들의 스크립트를 열게
// 해 샌드박스 밖의 셸이 깔게 하고, 같은 명령을 붙여 넣을 수 있게도 보인다. Terminal에 파일을 열게 하는 것은 Apple Events가
// 아니라 Launch Services라 권한과 허락 창이 필요 없다. 샌드박스 앱은 `~/.local`도 읽지 못하므로, 설치 상태는 스크립트가
// 앱의 Application Scripts 폴더(샌드박스 앱이 읽을 수 있는 자리)에 남긴 버전으로 안다.
struct CLIInstall: Equatable {
    enum State: Equatable {
        case unavailable
        case missing
        case current(String)
        case behind(installed: String, app: String)
    }

    let state: State
    let script: URL?

    var command: String? { script.map(Self.command) }

    static let scriptName = "install-cli.sh"  // strings: data, file name in the app bundle
    static let zipName = "folio-cli.zip"  // strings: data, file name in the app bundle
    static let markerName = "cli-version"  // strings: data, file the install script writes
    static let terminal = "com.apple.Terminal"  // strings: data, bundle identifier

    static func here(bundle: Bundle = .main) -> CLIInstall {
        guard let script = bundle.url(forResource: scriptName, withExtension: nil),
            bundle.url(forResource: zipName, withExtension: nil) != nil
        else { return CLIInstall(state: .unavailable, script: nil) }
        let app = bundle.infoDictionary?["CFBundleShortVersionString"] as? String ?? ""
        return CLIInstall(state: state(installed: installedVersion(), app: app), script: script)
    }

    static func state(installed: String?, app: String) -> State {
        guard let installed else { return .missing }
        return installed == app ? .current(installed) : .behind(installed: installed, app: app)
    }

    // 경로에 공백이 없어도 따옴표로 감싼다. 사용자가 앱을 이름이 다른 폴더에 둘 수 있다.
    static func command(_ script: URL) -> String {
        "/bin/bash '\(script.path(percentEncoded: false).replacingOccurrences(of: "'", with: "'\\''"))'"  // strings: data, shell command
    }

    // 테스트와 미리보기, 렌더는 이 Mac의 설치 상태에 따라 그림이 바뀌지 않게 읽지 않는다.
    private static func installedVersion() -> String? {
        guard !LocalFolders.isIsolated(),
            let scripts = try? FileManager.default.url(
                for: .applicationScriptsDirectory, in: .userDomainMask, appropriateFor: nil, create: false),
            let text = try? String(contentsOf: scripts.appending(path: markerName), encoding: .utf8)
        else { return nil }
        let version = text.trimmingCharacters(in: .whitespacesAndNewlines)
        return version.isEmpty ? nil : version
    }
}
#endif
