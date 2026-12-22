import Foundation

// 사용자가 고른 폴더를 다음 실행에서도 열기 위한 북마크다. 샌드박스 Mac 앱은 보안 범위 북마크(`.withSecurityScope`)여야
// 다시 실행한 뒤 그 폴더에 접근할 수 있다. iPadOS와 iPhone은 이 옵션이 없고 보통 북마크가 범위를 담는다.
enum FolderBookmark {
    static func make(_ url: URL) -> Data? {
        #if os(macOS)
        try? url.bookmarkData(options: .withSecurityScope)
        #else
        try? url.bookmarkData()
        #endif
    }

    // 샌드박스 전 버전이 만든 보통 북마크도 경로는 읽는다. 그 경로에 접근할 수 없으면 여는 쪽이 다시 고르게 한다.
    static func resolve(_ data: Data) -> (url: URL, stale: Bool)? {
        var stale = false
        #if os(macOS)
        if let url = try? URL(resolvingBookmarkData: data, options: .withSecurityScope, bookmarkDataIsStale: &stale) {
            return (url, stale)
        }
        #endif
        guard let url = try? URL(resolvingBookmarkData: data, bookmarkDataIsStale: &stale) else { return nil }
        #if os(macOS)
        // 보안 범위가 없는 옛 북마크이므로, 열리면 범위를 담은 북마크로 다시 쓰게 한다.
        return (url, true)
        #else
        return (url, stale)
        #endif
    }
}
