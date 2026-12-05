import FolioDomain
import SwiftUI

// 연 화면 안의 상태를 바깥에서 정하는 요청이다. 어느 화면을 열지는 링크(`AppLink`)가, 창이 띄울 시트는 시트 요청(`ItemSheet`)이
// 말하고, 이 값은 그 화면 안에서 무엇을 펼치고 고르고 칠지를 말한다. 창이 `\.screenRequests`로 내려 주고 화면은 자기가 아는
// 요청에만 답한다. 창 스냅숏과 화면 맞춤 검사가 이 값으로 화면을 원하는 상태에 둔다.
enum ScreenRequest: Hashable, Sendable {
    case column
    case quickAdd(QuickAddRequest)
    case quickAddPopover
    case search(String)
    case claude
    // 패널은 처음 열면 새 대화다. 대화가 떠 있는 패널을 그리려면 가장 최근 대화를 열라고 따로 요청한다.
    case latestChat
    // Claude 패널을 그 상태로 둔다. 화면 확인이 글을 치거나 단추를 누르지 못하므로 상태를 직접 요청한다.
    case claudeShow(ClaudeShow)
    case strip(StripStep)
    case splitEdit(SplitEdit)
    case askPage
    case viewMode(NoteViewMode)
    case outlinePopover
    case mathPalette
    case expand(UUID)
    // 계획 화면의 기간을 고치는 행을 펼친다.
    case planPeriods
    case assets(expanded: Bool)
    // 카드 칸과 카드 넘기기 시트의 카드를 그 면으로 둔다. 화면 확인이 단추를 누르지 못하므로 상태를 직접 요청한다.
    case cards(CardsShow)

    enum CardsShow: Hashable, Sendable {
        case flipped, answered
    }

    enum ClaudeShow: Hashable, Sendable {
        case draft(String)
        case editing, context, changes, renaming, compact
        // 마지막 답에서 기다리는 첫 제안을 적용하는 중으로 보인다. 실제로는 문제집을 빌드하는 몇 초 동안만 보이는 모습이다.
        case applying
        // 답이 비용 상한에 닿아 더 쓸지 묻는 모습이다. 실제로는 도구를 많이 부르는 답에서만 보인다.
        case overCap
        // 새 대화가 설정의 기본값과 다른 모델을 쓰는 모습이다.
        case otherModel
        case selection(String)
    }

    struct QuickAddRequest: Hashable, Sendable {
        var text: String?
        var course: UUID?
        var due = false
        var repeats = false
    }

    struct SplitEdit: Hashable, Sendable {
        let section: Int
        let page: Int
    }

    enum StripStep: Hashable, Sendable {
        case page(Int)
        case edit(Int, Int)
        case range(Int, Int)
        case choose
        case save
        case remove(Int)
    }
}

extension Set<ScreenRequest> {
    var quickAdd: ScreenRequest.QuickAddRequest? {
        lazy.compactMap { if case .quickAdd(let r) = $0 { r } else { nil } }.first
    }

    var search: String? {
        lazy.compactMap { if case .search(let q) = $0 { q } else { nil } }.first
    }

    var cards: ScreenRequest.CardsShow? {
        lazy.compactMap { if case .cards(let show) = $0 { show } else { nil } }.first
    }

    var strip: ScreenRequest.StripStep? {
        lazy.compactMap { if case .strip(let s) = $0 { s } else { nil } }.first
    }

    var splitEdit: ScreenRequest.SplitEdit? {
        lazy.compactMap { if case .splitEdit(let e) = $0 { e } else { nil } }.first
    }

    var viewMode: NoteViewMode? {
        lazy.compactMap { if case .viewMode(let m) = $0 { m } else { nil } }.first
    }

    var expanded: UUID? {
        lazy.compactMap { if case .expand(let id) = $0 { id } else { nil } }.first
    }

    var assets: Bool? {
        lazy.compactMap { if case .assets(let expanded) = $0 { expanded } else { nil } }.first
    }
}

extension EnvironmentValues {
    @Entry var screenRequests: Set<ScreenRequest> = []
}
