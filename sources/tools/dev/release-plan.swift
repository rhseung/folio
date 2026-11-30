import FolioDomain

// 다음 릴리스들을 정하는 규칙이다. 지난 태그 뒤에 머지된 PR을 머지 순서로 보고, 패치 노트가 있는 PR마다 그 머지 커밋에서
// 버전을 하나씩 낸다. 노트 없는 PR은 다음 노트 있는 PR의 버전에 담긴다. 앞선 실행이 취소되어 건너뛴 PR도 지난 태그 뒤에
// 남아 있으므로 다음 실행에서 따로 나온다.
//
// patch와 minor는 PR마다 라벨로 정한다. `feat` 노트가 있는 PR은 `minorLabel`과 `patchLabel` 중 하나가 있어야 하고, 정하지
// 않은 PR에서 계획이 멈춘다. 라벨이 없을 때 patch로 넘기면 아무도 정하지 않은 채 patch만 쌓인다(0.5.1부터 0.5.56까지 그랬다).
// 노트 없는 PR에 붙인 `minorLabel`은 다음 노트 있는 PR로 넘어간다.
enum ReleasePlan {
    static let minorLabel = "release/minor"
    static let patchLabel = "release/patch"

    enum Level: Hashable { case patch, minor }

    struct PR: Hashable {
        var merged: PatchNotes.Merged
        var labels: [String] = []
        var commit = ""

        var hasNotes: Bool { !PatchNotes.items(in: merged.body).isEmpty }
        var hasFeature: Bool { PatchNotes.items(in: merged.body).contains { $0.kind == .feat } }
        var level: Level? { ReleasePlan.level(feature: hasFeature, labels: labels) }
    }

    struct Step: Hashable {
        var version: PatchNotes.Version
        var commit: String
        // 이 버전에 담기는 PR이다. 앞 버전 뒤의 노트 없는 PR과 이 버전을 낸 PR이다.
        var prs: [Int] = []
    }

    struct Plan: Hashable {
        var steps: [Step] = []
        // 버전을 정하지 않은 PR이다. 첫 PR부터는 번호를 매길 수 없으므로 `steps`는 그 앞에서 끝난다.
        var undecided: [Int] = []
    }

    // PR의 검사(.mise/tasks/patch-notes-check)가 같은 판단을 셸로 한다. 한쪽을 고치면 다른 쪽도 고친다.
    static func level(feature: Bool, labels: [String]) -> Level? {
        switch (labels.contains(minorLabel), labels.contains(patchLabel)) {
        case (true, true): nil
        case (true, false): .minor
        case (false, true): .patch
        case (false, false): feature ? nil : .patch
        }
    }

    static func bump(_ latest: PatchNotes.Version?, minor: Bool) -> PatchNotes.Version {
        guard let latest else { return PatchNotes.Version(0, 1, 0) }
        return minor
            ? PatchNotes.Version(latest.major, latest.minor + 1, 0) : PatchNotes.Version(latest.major, latest.minor, latest.patch + 1)
    }

    static func plan(after latest: PatchNotes.Version?, prs: [PR]) -> Plan {
        var result = Plan(undecided: prs.filter { $0.level == nil }.map(\.merged.number))
        var last = latest
        var minor = false
        var included: [Int] = []
        for pr in prs {
            guard let level = pr.level else { break }
            included.append(pr.merged.number)
            if level == .minor { minor = true }
            guard pr.hasNotes else { continue }
            let version = bump(last, minor: minor)
            result.steps.append(Step(version: version, commit: pr.commit, prs: included))
            last = version
            minor = false
            included = []
        }
        return result
    }

    // release 실행 요약에 적는다. 계획이 멈춘 PR과 푸는 법을 바로 보게 한다.
    static func hold(_ undecided: [Int]) -> String {
        guard !undecided.isEmpty else { return "" }
        let rows = undecided.map { "- #\($0)" }.joined(separator: "\n")
        return "## 버전을 정하지 않은 PR\n`feat` 노트가 있는데 `\(minorLabel)`과 `\(patchLabel)` 중 하나가 없거나 둘 다 있습니다. "
            + "라벨을 하나로 정한 뒤 이 실행을 다시 돌립니다. 그때까지 이 PR부터는 릴리스하지 않습니다.\n\(rows)\n"
    }

    // 태그는 게시 바로 앞에 달지만, 사람이 단 태그의 실행이 대기 중에 취소되거나 태그와 게시 사이에서 실행이 멈추면
    // 게시되지 않은 태그가 남는다. 그런 태그를 먼저 게시한다.
    static func pending(tags: [PatchNotes.Version], published: Set<PatchNotes.Version>) -> [PatchNotes.Version] {
        tags.filter { !published.contains($0) }.sorted()
    }

    // 한 커밋에 태그가 둘일 수 있으므로(같은 커밋의 patch와 minor) 커밋이 아니라 버전으로 앞선 태그를 고른다.
    static func previous(before version: PatchNotes.Version, among tags: [PatchNotes.Version]) -> PatchNotes.Version? {
        tags.filter { $0 < version }.max()
    }
}
