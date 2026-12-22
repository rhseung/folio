#if os(macOS)
import Foundation

// 백업 폴더는 GIST 폴더 밖이라, 샌드박스 앱은 사용자가 고른 폴더의 보안 범위 북마크가 있어야 다시 실행한 뒤에도 쓸 수 있다.
// 북마크가 없으면 `~`가 컨테이너 안을 가리켜서, 백업은 되지만 사용자가 아는 `~/Backups`가 아니라 컨테이너 안에 쌓인다.
// 액션(`BackupCreate`)은 설정의 경로로 쓰므로, 같은 프로세스가 그 전에 접근을 열어 둔다.
@MainActor enum BackupFolderAccess {
    static let bookmarkKey = "folio.backupBookmark"
    private static var opened: String?

    static func remember(_ url: URL) {
        guard Workspace.remembersFolders, let data = FolderBookmark.make(url) else { return }
        UserDefaults.standard.set(data, forKey: bookmarkKey)
        opened = nil
        _ = open(url.path(percentEncoded: false))
    }

    // 설정의 폴더와 같은 곳을 가리키는 북마크가 있으면 접근을 열고 true다. 샌드박스가 아니면 늘 접근할 수 있다.
    static func open(_ path: String) -> Bool {
        guard LocalFolders.isSandboxed else { return true }
        let wanted = URL(filePath: path, directoryHint: .isDirectory).standardizedFileURL.path
        if opened == wanted { return true }
        guard let data = UserDefaults.standard.data(forKey: bookmarkKey), let (url, _) = FolderBookmark.resolve(data),
            url.standardizedFileURL.path == wanted, url.startAccessingSecurityScopedResource()
        else { return false }
        opened = wanted
        return true
    }
}
#endif
