import FolioDomain
import SwiftUI

@MainActor @Observable final class CrumbTrail {
    private var levels: [Int: (owner: UUID, crumb: Crumb)] = [:]
    var crumbs: [Crumb] { levels.keys.sorted().compactMap { levels[$0]?.crumb } }

    func set(_ crumb: Crumb, level: Int, owner: UUID) { levels[level] = (owner, crumb) }
    // 페이지를 바꾸면 새 페이지가 옛 페이지가 사라지기 전에 나타나므로, 자기가 둔 단계만 지운다.
    func clear(level: Int, owner: UUID) { if levels[level]?.owner == owner { levels[level] = nil } }

    private(set) var column: ColumnCommand?
    @ObservationIgnored private var columnOwner: UUID?

    func setColumn(_ command: ColumnCommand, owner: UUID) {
        columnOwner = owner
        column = command
    }

    func clearColumn(owner: UUID) {
        guard columnOwner == owner else { return }
        columnOwner = nil
        column = nil
    }

    // 페이지 첫 줄의 큰 제목이 보이는 동안 iPhone의 위 막대는 제목을 비운다. 큰 제목이 없는 화면은 늘 막대에 제목을 둔다.
    private(set) var headerVisible = false
    @ObservationIgnored private var headerOwner: UUID?

    func setHeader(visible: Bool, owner: UUID) {
        headerOwner = owner
        if headerVisible != visible { headerVisible = visible }
    }

    func clearHeader(owner: UUID) {
        guard headerOwner == owner else { return }
        headerOwner = nil
        headerVisible = false
    }

    private(set) var outline: OutlineCommand?
    @ObservationIgnored private var outlineOwner: UUID?

    func setOutline(_ command: OutlineCommand, owner: UUID) {
        outlineOwner = owner
        outline = command
    }

    func clearOutline(owner: UUID) {
        guard outlineOwner == owner else { return }
        outlineOwner = nil
        outline = nil
    }
}
