import FolioCore
import FolioDomain
import SwiftUI

struct CatalogEditor: View {
    @Environment(Workspace.self) private var workspace

    var body: some View {
        let device = workspace.device
        CatalogEditing { $catalog in
            ViewThatFits(in: .horizontal) {
                table($catalog.letterGrades, device: device, wide: true)
                table($catalog.letterGrades, device: device, wide: false)
            }
        }
    }

    func table(_ grades: Binding<[LetterGrade]>, device: DeviceID, wide: Bool) -> some View {
        EntityRows(
            items: grades, name: \.symbol,
            make: { LetterGrade(device: device, at: .now, symbol: "", points: nil, countsInGpa: true, countsInCredits: true) }
        ) {
            Caption(String(localized: .letterGradesSymbol)).frame(width: Self.symbolWidth)
            Caption(String(localized: .letterGradesPoints)).padding(.trailing, Theme.Space.m).frame(
                width: Self.pointsWidth, alignment: .trailing)
            if wide {
                Caption(String(localized: .letterGradesCountsIn)).padding(.leading, Theme.Space.xs).frame(
                    width: Self.flagsWidth, alignment: .leading)
            }
            Caption(String(localized: .courseEditGrading))
        } row: { $g in
            let flags = HStack(spacing: Theme.Space.tight) {
                ToggleChip("GPA", isOn: $g.countsInGpa)
                ToggleChip(String(localized: .letterGradesCredits), isOn: $g.countsInCredits)
                ToggleChip(
                    String(localized: .letterGradesGraduation),
                    isOn: Binding(get: { g.earnsCredits }, set: { g.countsTowardGraduation = $0 }))
            }
            let fields = Group {
                TextField(String(localized: .letterGradesSymbol), text: $g.symbol).pill(width: Self.symbolWidth, alignment: .center)
                TextField("—", value: $g.points, format: .number).pill(width: Self.pointsWidth)
            }
            let modes = Select(
                selection: Binding(get: { Self.canonical(g.modes) }, set: { g.modes = $0 }), options: Self.modeOptions(g.modes))
            if wide {
                fields
                flags.frame(width: Self.flagsWidth, alignment: .leading)
                modes
            } else {
                VStack(alignment: .leading, spacing: Theme.Space.s) {
                    HStack(spacing: Theme.Space.s) {
                        fields; modes
                    }
                    flags
                }
            }
        }
    }

    static let symbolWidth: CGFloat = 56
    static let pointsWidth: CGFloat = 64
    static let flagsWidth: CGFloat = 156

    // 같은 방식을 다른 순서로 적은 파일도 그 선택지와 맞도록 `GradingMode.allCases`의 순서로 바꾼다.
    static func canonical(_ modes: [GradingMode]?) -> [GradingMode]? {
        modes.map { m in GradingMode.allCases.filter(m.contains) }
    }

    static func modeOptions(_ modes: [GradingMode]?) -> [([GradingMode]?, String)] {
        let fixed: [([GradingMode]?, String)] = [
            (nil, String(localized: .letterGradesModeAuto)), ([.relative, .absolute], String(localized: .letterGradesModeGraded)),
            ([.passFail], "S/U"), (GradingMode.allCases, String(localized: .letterGradesModeAll)),
        ]
        guard let current = canonical(modes), !fixed.contains(where: { $0.0 == current }) else { return fixed }
        let names: [GradingMode: String] = [
            .relative: String(localized: .gradingModeRelative), .absolute: String(localized: .gradingModeAbsolute), .passFail: "S/U",
        ]
        return fixed + [
            (current, current.isEmpty ? String(localized: .commonNone) : current.compactMap { names[$0] }.joined(separator: ", "))
        ]
    }
}
