import CryptoKit
import Foundation

// 테스트, 미리보기, `mise run render`가 시스템에 폴더를 물으면 이 Mac의 실제 폴더를 받는다. 그러면 픽스처로 돌린
// 실행이 사용자의 끝나지 않은 강의 녹음을 복구하거나 옮기거나 지울 수 있다. 그래서 이런 실행에서 폴더를 물으면 폴더
// 이름과 함께 process를 멈춘다. 그래야 빠뜨린 override가 실제 파일을 건드리기 전에 바로 드러난다.
enum LocalFolders {
    struct RealFolderInIsolatedRun: Error, CustomStringConvertible {
        let name: String
        var description: String {
            "Application Support/Folio/\(name) is this Mac's real folder; tests, previews and renders must give their own"
        }
    }

    static func isIsolated(_ environment: [String: String] = ProcessInfo.processInfo.environment) -> Bool {
        environment["XCTestConfigurationFilePath"] != nil || environment["XCODE_RUNNING_FOR_PREVIEWS"] == "1"
    }

    // 테스트 호스트, 창 스냅숏 실행, 크기 측정 실행은 설치된 앱과 bundle ID가 같아서 UserDefaults도 사용자의 것을 쓴다. 그러면
    // 사용자가 숨긴 열과 접은 구획이 그림과 측정을 바꾸고, 실행이 바꾼 값은 사용자의 앱에 남는다. 그런 실행은 화면 상태를 기억하지 않는다.
    static func isolatesDefaults(_ environment: [String: String] = ProcessInfo.processInfo.environment) -> Bool {
        isIsolated(environment) || environment["FOLIO_SNAPSHOT_DIR"] != nil || environment["FOLIO_RESIZE_PROBE"] != nil
    }

    // 픽스처의 과목 ID는 고정되어 있다. 그래서 실제 폴더를 쓰면 픽스처 실행이 남긴 파일이 그곳에 계속 남고, 다음 픽스처
    // 실행이 실제 강의 녹음을 임시 폴더로 복구한 뒤 여기서 지운다. 따라서 픽스처로 돌린 앱(`FOLIO_GIST`, 창 스냅숏 포함)은
    // `perGIST` 폴더를 자기 임시 폴더에 둔다.
    static func url(_ name: String, perGIST: Bool = false, environment: [String: String] = ProcessInfo.processInfo.environment) throws
        -> URL
    {
        guard !isIsolated(environment) else { throw RealFolderInIsolatedRun(name: name) }
        if perGIST, let gist = environment[Workspace.environmentKey] {
            let digest = SHA256.hash(data: Data(gist.utf8)).prefix(8).map { String(format: "%02x", $0) }.joined()
            return URL.temporaryDirectory.appending(path: "Folio-\(digest)/\(name)", directoryHint: .isDirectory)
        }
        return URL.applicationSupportDirectory.appending(path: "Folio/\(name)", directoryHint: .isDirectory)
    }

    static func applicationSupport(_ name: String, perGIST: Bool = false) -> URL {
        do { return try url(name, perGIST: perGIST) } catch { fatalError("\(error)") }
    }

    // MARK: App Sandbox

    // Mac의 Release 빌드는 App Sandbox로 돈다(`folio-mac.entitlements`). 샌드박스 앱의 `Application Support`와
    // `UserDefaults`는 `~/Library/Containers/<bundle ID>` 안에 따로 있어서, 그 전 버전이 쓴 녹음 복구, Whisper 모델, 진단 보고,
    // 기기 ID, 기억한 폴더가 보이지 않는다. macOS가 컨테이너를 처음 만들 때 `container-migration.plist`대로 옛 파일을 옮긴다.
    static var isSandboxed: Bool { ProcessInfo.processInfo.environment["APP_SANDBOX_CONTAINER_ID"] != nil }

    // `container-migration.plist`는 옛 설정 파일을 컨테이너의 `Library/Preferences` 제자리로 옮긴다. 이름을 바꿔 옮기는 두 칸
    // 배열(0.10.4 빌드 672)은 원래 자리의 파일만 없애고 앱이 찾는 곳에 두지 않았다. 제자리로 옮긴 파일도 cfprefsd가 그 도메인을
    // 먼저 기억하고 있으면 보이지 않는다고 알려져 있다. 그래서 처음 한 번은 그 파일을 경로로 직접 읽어 없는 키만 넣는다.
    static let importedDefaultsKey = "folio.unsandboxedDefaultsImported"  // strings: data, UserDefaults key

    // 첫 `UserDefaults` 읽기(기기 ID, 기억한 폴더, Whisper 모델)보다 먼저 불러야 한다. 이미 있는 키는 덮지 않는다.
    static func importUnsandboxedDefaults(into defaults: UserDefaults = .standard) {
        guard isSandboxed, !isIsolated(), !defaults.bool(forKey: importedDefaultsKey),
            let bundle = Bundle.main.bundleIdentifier
        else { return }
        let file = URL.libraryDirectory.appending(path: "Preferences/\(bundle).plist")  // strings: data, preferences file path
        if let data = try? Data(contentsOf: file),
            let old = try? PropertyListSerialization.propertyList(from: data, format: nil) as? [String: Any]
        {
            for (key, value) in old where defaults.object(forKey: key) == nil { defaults.set(value, forKey: key) }
        }
        defaults.set(true, forKey: importedDefaultsKey)
    }
}
