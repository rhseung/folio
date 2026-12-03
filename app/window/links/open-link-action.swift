import FolioDomain
import FolioMarkdown
import FolioStorage
import Observation
import PDFKit
import SwiftUI
import UniformTypeIdentifiers

struct OpenLinkAction {
    var handler: @MainActor (AppLink, LinkPlacement, UUID?) -> Void = { _, _, _ in }

    // 화면과 그 옆 칸을 함께 여는 자리다. 둘을 따로 열면 ⌘-클릭이 앞의 것만 새 탭으로 보내고 옆 칸은 지금 탭에 남긴다.
    var pairHandler: (@MainActor (AppLink, AppLink, UUID?) -> Void)?

    @MainActor func callAsFunction(_ link: AppLink, in placement: LinkPlacement = .here, course: UUID? = nil) {
        handler(link, placement, course)
    }

    @MainActor func callAsFunction(_ link: AppLink, beside: AppLink?, course: UUID? = nil) {
        guard let beside else { return handler(link, .here, course) }
        if let pairHandler { return pairHandler(link, beside, course) }
        handler(link, .here, course)
        handler(beside, .beside, course)
    }
}
