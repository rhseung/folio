import FolioDomain
import SwiftUI

// 앱을 껐다 켜도 탭이 남도록 창의 탭을 이 기기에 적어 둔다. 탭은 기기마다 다른 창의 상태라 GIST 폴더에 두지 않는다.
struct SavedTabs: Codable, Equatable {
    struct Tab: Codable, Equatable {
        var panes: [LinkHistory<Navigator.Entry>]
        var shares: [Double]
        var focus: Int
        var columns: [[String]]
    }

    var tabs: [Tab]
    var selected: Int
}

extension SavedTabs {
    static let key = "folio.windowTabs"

    // 테스트와 픽스처 실행(`FOLIO_GIST`)은 설치한 앱과 UserDefaults를 함께 쓴다. 거기에 적으면 실제 앱이 픽스처의 탭을
    // 열므로 읽지도 적지도 않는다.
    static var defaults: UserDefaults? {
        if Workspace.remembersFolders { return .standard }
        #if DEBUG
        if let suite = ProcessInfo.processInfo.environment["FOLIO_TABS_SUITE"] { return UserDefaults(suiteName: suite) }
        #endif
        return nil
    }

    // 실행하고 처음 뜨는 창 하나만 받는다. 그 뒤에 여는 새 창은 오늘에서 시작한다. 뷰의 `init`은 창이 뜨기 전에 여러 번
    // 불리므로 읽은 값을 `init`에서 지우지 않고, 창이 뜬 뒤에 `claimed`로 막는다.
    @MainActor static let atLaunch = load(from: defaults)
    @MainActor static var claimed = false

    static func load(from defaults: UserDefaults?) -> SavedTabs? {
        guard let data = defaults?.data(forKey: key) else { return nil }
        return try? JSONDecoder().decode(SavedTabs.self, from: data)
    }

    func save(to defaults: UserDefaults?) {
        guard let defaults, let data = try? JSONEncoder().encode(self) else { return }
        defaults.set(data, forKey: Self.key)
    }
}

extension View {
    func keepsTabs(_ tabs: WindowTabs) -> some View { modifier(TabsKeeper(tabs: tabs)) }
}

// 창의 본문과 따로 둔다. 본문에서 읽으면 어느 칸이든 화면을 옮길 때마다 창 전체가 다시 그려진다.
private struct TabsKeeper: ViewModifier {
    let tabs: WindowTabs

    func body(content: Content) -> some View {
        content
            // folio:not-an-action this device's open tabs in UserDefaults, outside the GIST folder
            .onChange(of: tabs.saved) { _, saved in saved.save(to: SavedTabs.defaults) }
            .onAppear { SavedTabs.claimed = true }
    }
}
