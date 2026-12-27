import FolioDomain
import FolioMarkdown
import SwiftUI

enum Theme {
    enum Palette {
        static let page = Color(light: 0xF2F1EE, dark: 0x1B1A19)
        static let scrim = Color.black.opacity(0.35)
        static let card = Swatch.card.color
        static let column = Color(light: 0xE9E7E2, dark: 0x21201E)
        static let window = Color(light: 0xF7F6F3, dark: 0x22211F)
        static let fill = Swatch.fill.color
        static let currentPage = Color(light: Swatch.fill.light, dark: 0x4A4743)
        static let line = Swatch.line.color
        static let lineSoft = Swatch.lineSoft.color
        static let lineStrong = Color(light: 0xBCB7AC, dark: 0x5A5752)
        static let text = Swatch.text.color
        static let textSecondary = Swatch.textSecondary.color
        static let textTertiary = Swatch.textTertiary.color

        static let onFill = Swatch.onFill.color

        static let chromeLine = Color(light: 0x2E2C28, dark: 0xE8E5E0, lightOpacity: 0.14, darkOpacity: 0.20)
        static let sidebarSelection = Color(light: 0x2E2C28, dark: 0xE8E5E0, lightOpacity: 0.08, darkOpacity: 0.10)
        static let chromeIcon = Color(light: 0x2E2C28, dark: 0xE8E5E0)
        static let chromeSelected = Color.accentColor
        static let chromeText = Color(light: 0x4A4741, dark: 0xADA9A2)
        static let frameTint = Color(light: 0xFFFFFF, dark: 0x1B1A19, lightOpacity: 0.40, darkOpacity: 0.36)
        static let frame = Color(light: 0xE6E4E0, dark: 0x111010)

        static let warning = Color(light: 0x8A4B00, dark: 0xF0B46A)
        static let warningFill = Color(light: 0xFBE9D0, dark: 0x3A2C18)
        static let warningBanner = Color(light: 0xFBE9D0, dark: 0x54401F)
        static let danger = Color(light: 0x9C3A1E, dark: 0xF08A70)
        static let dangerFill = Color(light: 0xFBE4DD, dark: 0x3A201A)
        static let dangerBanner = Color(light: 0xF8D5CA, dark: 0x5A2A1F)
        // 앱 아이콘(app/resources/AppIcon.icon)의 색이다. 종이와 고리는 icon.json의 값 그대로다. icon.json에 다크 값이 없으면
        // 시스템이 바탕을 검게 하고 흰 층을 바탕색으로 칠하는데, 그러면 고리가 종이보다 어두워 노트로 읽히지 않는다. 그래서
        // 다크의 종이는 코랄에서 옅은 살구색으로 바뀌는 그라데이션, 고리는 크림색으로 정했다. 유리 조명이 아래쪽을 어둡게 해서
        // 끝 색이 크림색이면 회색으로 보인다. 다크 바탕은 icon.json에 값이 없어 Icon Composer의 다크 렌더에서 읽었다.
        static let markFieldTop = Color(light: 0xFF8E6E, dark: 0x1F1E1E)
        static let markFieldBottom = Color(light: 0xEE5A3A, dark: 0x101111)
        static let markPageTop = Color(light: 0xFFFFFF, dark: 0xFF6A45)
        static let markPageBottom = Color(light: 0xFFFFFF, dark: 0xFFDDCC)
        static let markRingTop = Color(light: 0x3A231B, dark: 0xFFF6F1)
        static let markRingBottom = Color(light: 0x3A231B, dark: 0xFFEBE3)
        static let success = Color(light: 0x1E7D4F, dark: 0x5FCF98)
        static let info = Color(light: 0x1D4A8A, dark: 0x8DB8F2)
        static let infoFill = Color(light: 0xE3EEFB, dark: 0x1C2C42)

        static let readDue = Color(light: 0xC2DAF7, dark: 0x2F5C9E)
        static let readDueInk = Color(light: 0x1D4A8A, dark: 0xDCE9FC)
        static let readFolder = Color(light: 0xE8D5AE, dark: 0x544631)
        static let readFolderInk = Color(light: 0x5A4417, dark: 0xF0DEB8)
        // 카드 위의 스켈레톤 막대다. `fill`은 흰 카드 위에서 너무 옅어 행의 자리가 보이지 않았다.
        static let skeleton = Color(light: 0xE6E3DC, dark: 0x3A3835)
    }

    // dataviz 팔레트 검사기로 두 모드의 카드 면에 대해 검사한 값이다(CVD ΔE ≥ 21, 대비 ≥ 3:1).
    enum Series {
        static let one = Color(light: 0x3B5BDB, dark: 0x6489FE)
        static let two = Color(light: 0xE75534, dark: 0xEE5C3B)
        // 범주형 명도 범위를 일부러 벗어난다. `one`과의 CVD ΔE는 19 이상이고, 표시 종류도 둘을 구분한다.
        static let oneCompanion = Color(light: 0x2A3F9E, dark: 0xBED0FE)
    }

    enum Opacity {
        static let tint = 0.12
        static let onTint = 0.24
        static let projected = 0.28
        static let wash = 0.06
        static let hover = 0.08
        static let pressed = 0.14
        static let disabled = 0.45
        static let scrim = 0.16
        static let figureScrim = 0.6
        static let edge = 0.12
        static let innerFill = 0.24
        static let duotone = 0.14
        static let ended = 0.45
        static let secondaryInk = 0.7
        // 유리 패널 위의 내 말풍선이다. 과목색을 옅게 깔고 글자는 본문색 그대로 둔다. 짙게 채우면 유리 위에서 탁해 보였다.
        static let bubble = 0.2
        static let courseWash = 0.24
        static let voiceGlow = 0.5
        static let toneEdge = 0.25
        static let liveEdge = 0.55
        static let planned = 0.5
        static let zoneAlt = 0.18
        static let zonePicked = 0.3
        static let folded = 0.32
        static let soft = 0.5
        // 애셋 타일 위의 종류 표시와 이름 띠다. 썸네일이 비치되 글자가 읽히는 정도다.
        static let veil = 0.9
        static let faded = 0.4
        static let area = 0.2
        static let areaStrong = 0.6
        static let breathe = 0.45
    }

    struct Shadow {
        let opacity: Double
        let radius: CGFloat
        var y: CGFloat = 0

        static let floating = Shadow(opacity: 0.18, radius: 24, y: 12)
        static let lifted = Shadow(opacity: 0.18, radius: 4, y: 2)
        static let raised = Shadow(opacity: 0.18, radius: 2, y: 1)
        static let knob = Shadow(opacity: 0.28, radius: 1.5, y: 1)
        static let glow = Shadow(opacity: 0.5, radius: 4)
        static let tucked = Shadow(opacity: 0.06, radius: 3, y: -2)
    }

    // iPhone의 글자와 행은 시안의 크기(제목 15, 보조 13, 행 52)다. 첫 화면의 body가 main actor에서 가장 먼저 읽는다.
    #if os(iOS)
    static let phone = MainActor.assumeIsolated { UIDevice.current.userInterfaceIdiom == .phone }
    #else
    static let phone = false
    #endif

    enum Space {
        static let xxs: CGFloat = 2
        static let xs: CGFloat = 4
        static let tight: CGFloat = 6
        static let s: CGFloat = 8
        static let m: CGFloat = 12
        static let l: CGFloat = 16
        static let xl: CGFloat = 24
        static let section: CGFloat = 28
        static let xxl: CGFloat = 32
    }

    enum Inset {
        static let row = EdgeInsets(top: phone ? 8 : 10, leading: 16, bottom: phone ? 8 : 10, trailing: 16)
        static let listRow = EdgeInsets(top: 6, leading: 8, bottom: 6, trailing: 8)
        static let toggle = EdgeInsets(top: 6, leading: 12, bottom: 6, trailing: 12)
        static let tag = EdgeInsets(top: 4, leading: 10, bottom: 4, trailing: 10)
        static let control = EdgeInsets(top: 8, leading: 12, bottom: 8, trailing: 12)
        static let stat = EdgeInsets(top: 16, leading: 18, bottom: 16, trailing: 18)
        static let panel: CGFloat = 14
    }

    enum Radius {
        static let mark: CGFloat = 2
        static let small: CGFloat = 4
        static let tile: CGFloat = 6
        static let control: CGFloat = 8
        static let card: CGFloat = 14
        static let floating: CGFloat = 16
        static let strip: CGFloat = 12
        static let block: CGFloat = 12
    }

    enum Size {
        static let pageMaxWidth: CGFloat = 900
        static let foldingLabel: CGFloat = 120
        static let washHeight: CGFloat = 480
        static let washReach: CGFloat = 220
        static let washReachFocus: CGFloat = 400
        static let courseColumn: CGFloat = 256
        static let noteOutline: CGFloat = 224
        static let noteOutlinePopover = CGSize(width: 280, height: 400)
        #if os(iOS)
        static let chromeScale: CGFloat = 36 / 32
        #else
        static let chromeScale: CGFloat = 1
        #endif
        static func chrome(_ mac: CGFloat) -> CGFloat { (mac * chromeScale / 2).rounded() * 2 }
        static let sidebar: CGFloat = chrome(216)
        static let sidebarNarrow: CGFloat = chrome(196)
        static let sidebarRow: CGFloat = chrome(32)
        static let claudePanel: CGFloat = 380
        static let fab: CGFloat = 44
        static let panelInset: CGFloat = 4
        // iPhone의 위 막대와 그 위의 유리 단추, 탭 막대 위의 녹음 띠다.
        static let phoneBar: CGFloat = 52
        static let phoneButton: CGFloat = 36
        static let paneMin: CGFloat = 360
        #if os(iOS)
        static let paneStrip: CGFloat = 44
        #else
        static let paneStrip: CGFloat = 40
        #endif
        static let dot: CGFloat = 8
        static let appMark: CGFloat = 24
        static let appMarkLarge: CGFloat = 64
        static let firstRunColumn: CGFloat = 560
        static let firstRunNarrow: CGFloat = 640
        static let firstRunWindow = CGSize(width: 960, height: 600)
        static let optionTile: CGFloat = 40
        static let radio: CGFloat = 20
        static let pageThumbnail = CGSize(width: 152, height: 84)
        static let rowHeight: CGFloat = phone ? 52 : 44
        static let touchTarget: CGFloat = 44
        static let tile: CGFloat = phone ? 24 : 22
        static let toolbarButton: CGFloat = chrome(32)
        #if os(iOS)
        static let toolbarRow: CGFloat = toolbarButton + Space.xs * 2
        #else
        static let toolbarRow: CGFloat = 48
        #endif
        #if os(iOS)
        static let searchField: CGFloat = 160
        #else
        static let searchField: CGFloat = 120
        #endif
        // 탭의 폭은 하나로 정해 둔다. 탭 줄을 탭 수로 나누면 탭을 열고 닫거나 오늘 탭을 고를 때마다 모든 탭의 폭이 바뀌었다.
        // 들어가지 않는 탭은 더 보기 메뉴로 간다(`TabFit`).
        static let tab: CGFloat = chrome(200)
        // 칸이 여럿인 탭에서 칸 하나가 아이콘 옆에 이름 몇 글자를 둘 수 있는 폭이다. 이보다 좁으면 칸 아이콘만 둔다.
        static let paneName: CGFloat = chrome(72)
        // `windowMin`의 폭은 창 줄이 정한다. 창 버튼, 사이드바와 기록 버튼, 고른 탭 하나, 새 탭 버튼, 아이콘으로 줄인 검색,
        // 녹음 시각, 도구 묶음이 겹치지 않는 가장 좁은 폭이고, 다른 앱과 나란히 두려면 화면 절반(13인치에서 720pt)보다 좁아야 한다.
        // 고정된 기본 크기가 노트북 화면보다 넓으면 macOS가 창을 화면 끝까지 늘였으므로, 새 창은 화면에서 보이는 영역의
        // `windowShare`만큼 차지하고 큰 화면에서는 `windowIdeal`까지만 커진다(`WindowSize`).
        static let windowMin = CGSize(width: 600, height: 640)
        // 이보다 좁은 창은 사이드바를 본문 옆에 두지 않고 본문 위에 띄우며, 검색 칸을 아이콘으로 줄인다. 사이드바를 옆에
        // 두면 본문이 칸 하나의 폭(`ColumnSplit.pageRoom`과 그 목록 열)보다 좁아지는 폭이다.
        static let windowNarrow: CGFloat = 800
        static let windowIdeal = CGSize(width: 1440, height: 900)
        static let windowShare = 0.9

        static let sheetWindowMin = CGSize(width: 720, height: 560)
        static let sheetWindow = CGSize(width: 960, height: 760)
        static let reviewWindowMin = CGSize(width: 860, height: 640)
        static let reviewWindowWide: CGFloat = 1280
        static let emptyWindow = CGSize(width: 480, height: 320)
        static let profileSheet: CGFloat = 520
        static let popover: CGFloat = 320
        static let popoverWide: CGFloat = 440
        static let popoverList: CGFloat = 240
        static let hoverCard: CGFloat = 280
        static let tooltip: CGFloat = 200
        static let chartLegend: CGFloat = 200
        static let palette: CGFloat = 680
        static let paletteResults: CGFloat = 440
        static let paletteDetail: CGFloat = 160
        static let pageSearch: CGFloat = 320
        static let readingColumn: CGFloat = 720
        static let cardMin: CGFloat = 320
        // 노트 페이지의 카드다. 본문 900에서 넷, 720 칸에서 셋, iPhone에서 작은 카드 둘이 들어가는 폭이다.
        static let noteCard: CGFloat = 200
        static let noteCardCompact: CGFloat = 152
        static let noteCardHeight: CGFloat = 152
        static let noteCardHeightCompact: CGFloat = 128

        static let countField: CGFloat = 56
        static let numberField: CGFloat = 72
        static let prefixField: CGFloat = 64
        static let codeField: CGFloat = 100
        static let shortTextField: CGFloat = 112
        static let textField: CGFloat = 180
        static let loginField: CGFloat = 220
        static let linkField: CGFloat = 288

        static let indexColumn: CGFloat = 20
        static let dayColumn: CGFloat = 40
        static let percentColumn: CGFloat = 40
        static let numberColumn: CGFloat = 56
        static let ddayColumn: CGFloat = 64
        static let pagesColumn: CGFloat = 72
        static let readinessColumn: CGFloat = 80
        static let seenPages = CGSize(width: 180, height: 8)
        // 쪽 머리의 제목과 부제가 단추와 나란히 설 때 가져야 하는 폭이다. 이보다 좁으면 단추를 아래 줄로 내린다.
        static let pageHeaderRoom: CGFloat = 280
        static let examMeter: CGFloat = 180
        static let solveCell: CGFloat = 44
        static let bigButton: CGFloat = 52
        // 카드에 답하는 캡슐의 보이는 높이다. 누르는 자리는 `touchTarget`까지 넓힌다.
        static let answerCapsule: CGFloat = 28
        static let flipCardMin: CGFloat = 280
        // 계획 화면의 타임라인이다. 줄 이름의 폭, 하루 한 칸의 폭과 높이, 날짜 머리의 높이, 이름을 칸 옆에 두기 시작하는 폭이다.
        // 이름은 스크롤 밖에 따로 서므로 머리와 줄의 높이를 고정해야 이름과 칸의 줄이 맞는다.
        static let planLane: CGFloat = 200
        static let planDay: CGFloat = 40
        static let planCell: CGFloat = 28
        static let planHeader: CGFloat = 52
        static let planTimelineWide: CGFloat = 600
        // 계획의 레일 그래프다. 첫 레일까지의 들여쓰기, 레일 사이의 간격, 마디의 지름, 과목마다 레일을 따로 세우기 시작하는 폭이다.
        // 이보다 좁으면 레일을 한 줄로 접는다.
        static let planRailInset: CGFloat = 22
        static let planRail: CGFloat = 20
        static let planNode: CGFloat = 12
        static let planGraphWide: CGFloat = 560
        static let solveSetup: CGFloat = 520
        // 뽑은 문제 검토 시트에서 문제 글이 단원 칸 옆에 남겨야 하는 폭이다. 이보다 좁으면 단원 칸을 글 아래로 내린다.
        static let draftProblemText: CGFloat = 240
        // 뽑은 문제 검토 시트의 폭이다. 문제 글과 그림이 읽히고 단원 칸이 옆에 서는 폭이고, 창이 더 좁으면 창 폭을 따른다.
        static let problemDraft: CGFloat = 880
        // 문제 그림을 키워 보이는 크기다. 작은 그림은 너비나 높이가 `figureReadable`이 될 때까지 키우고, 누르면 `figureZoom`으로 본다.
        static let figureReadable: CGFloat = 280
        static let figureZoom: CGFloat = 720
        // 필기와 모의시험의 문제집 페이지 폭이다. 행 하나에 문제 이름, 판정, 단추 셋이 들어가는 폭이다.
        static let solveSheet: CGFloat = 720
        static let solveStep = CGSize(width: 16, height: 6)
        static let dateColumn: CGFloat = 84
        static let courseLabel: CGFloat = 88
        static let dateTimeColumn: CGFloat = 96
        static let materialColumn: CGFloat = 136
        static let transcriptTime: CGFloat = 52
        static let playerTime: CGFloat = 56

        static let line: CGFloat = 2
        static let smallDot: CGFloat = 6
        static let stripe: CGFloat = 4
        static let track: CGFloat = 6
        static let swatch: CGFloat = 10
        static let chevron: CGFloat = 14
        static let knob: CGFloat = 14
        static let smallIcon: CGFloat = 16
        // 모델 칩의 로고다. 글자 높이에 맞춰 `smallIcon`보다 작게 둔다.
        static let logo: CGFloat = 14
        // 이보다 좁으면 `FileName`이 확장자를 따로 둔다. 여러 줄의 가운데 줄임이 13pt 글자에서 확장자의 점을 지키는 가장 좁은 폭이다.
        static let fileNameRoom: CGFloat = 64
        static let inlineButton: CGFloat = 24
        static let dayMark: CGFloat = 20
        static let chipRow: CGFloat = 24
        static let scrubTrack: CGFloat = 20
        static let legendLine = CGSize(width: 16, height: 2)
        static let legendBar = CGSize(width: 14, height: 6)
        static let trackMark = CGSize(width: 4, height: 12)
        static let meter: CGFloat = 96
        static let choiceButton: CGFloat = 96
        static let layoutGlyph = CGSize(width: 40, height: 28)

        // 회차 표의 주차 여백이다. 넓으면 "10주차"와 "시험 주간", 좁으면 "10주차"만 들어간다.
        static let weekGutter: CGFloat = 72
        static let weekGutterCompact: CGFloat = 48
        // 표가 "시험 주간"과 열 머리의 시각, 강의실을 보이는 폭과, 열을 버리고 날짜 목록이 되는 폭이다.
        static let sessionTableWide: CGFloat = 800
        static let sessionTableList: CGFloat = 500
        static let sessionListBlock: CGFloat = 56
        static let agendaToday: CGFloat = 32
        static let problemCell: CGFloat = 40
        static let assetTile = CGSize(width: 112, height: 84)
        // 위 여백 16, 묶음 이름 14, 간격 8, 타일 84, 아래 여백 16이다. 띠는 가운데에 두므로 남는 높이는 위아래로 나뉜다.
        static let assetTray: CGFloat = 140
        static let assetTrayGrid: CGFloat = 440
        static let assetViewerHead: CGFloat = 40
        static let assetBadge: CGFloat = 20
        static let assetName: CGFloat = 22
        static let assetPreview = CGSize(width: 336, height: 252)
        static let assetSearch: CGFloat = 200
        static let assetViewer = CGSize(width: 720, height: 540)
        static let grabber = CGSize(width: 36, height: 4)
        static let chart: CGFloat = 220
        static let chartCompact: CGFloat = 200
        static let standingCurve: CGFloat = 104
        static let standingLabel: CGFloat = 14
        static let scoreBar: CGFloat = 12
        static let scoreTarget: CGFloat = 20
        static let weightBar: CGFloat = 10
        static let dailyBars: CGFloat = 110
        static let timetableBlockMin: CGFloat = 20
        static let classPreview: CGFloat = 112
        static let courseIcons: CGFloat = 340
        static let materialLinks: CGFloat = 520
        static let cardDrafts: CGFloat = 420
        static let requirementsWide: CGFloat = 720
        static let feed = CGSize(width: claudePanel, height: 320)
    }

    enum Motion {
        static let quick = Animation.snappy(duration: 0.2)
        static let standard = Animation.snappy(duration: 0.25)
        static let settle = Animation.snappy(duration: 0.35)
        static let scroll = Animation.smooth(duration: 0.6)
        // `PaneGlide`는 칸 폭을 이 곡선으로 움직이고, `PaneRow`가 나머지를 애니메이션한다. 두 곳이 다른 타이밍을 쓰면
        // 칸의 가장자리가 이웃이 멈추기 전에 도착하므로 같은 값을 쓴다.
        static let paneSpring = Spring.smooth(duration: 0.34)
        static let pane = Animation.spring(paneSpring)
        static let nudge = Animation.easeOut(duration: 0.08)
        // 끄는 탭에 자리를 내주는 이웃 탭의 움직임이다. 살짝 넘쳤다 돌아와야 탭이 밀려나는 것으로 읽힌다(SlidingTabs의 값이다).
        static let slide = Animation.spring(response: 0.35, dampingFraction: 0.78)
        // 끌려고 집어 든 것이 이웃 위에 떠 보이는 배율이다.
        static let liftScale = 1.04
        static let pop = Animation.spring(duration: 0.32, bounce: 0.35)
        static let pulse = Animation.easeInOut(duration: 0.5)
        static let fade = Animation.easeOut(duration: 0.8)
        // 카드가 반 바퀴 뒤집힌다. 돌던 판이 끝에서 되튀면 글이 흔들려 보이므로 튕기지 않는 곡선이다.
        static let flip = Animation.smooth(duration: 0.4)
        // 틀린 답의 단추가 좌우로 흔들린다. 흔들림의 모양은 `AnswerFeedback`이 정하므로 시간만 고르게 흐르게 한다.
        static let shake = Animation.linear(duration: 0.32)
        // 읽기가 이 안에 끝나면 로딩 모습을 그리지 않는다. 스켈레톤이 잠깐 떴다 사라지면 기다린 것보다 더 깜빡여 보인다.
        static let loadingDelay = Duration.milliseconds(240)
        // 스켈레톤이 숨쉬는 주기다. 반짝이는 띠가 지나가는 움직임은 종이 위에서 눈을 끌어 천천히 옅어졌다 짙어지게만 한다.
        static let breathe = Animation.easeInOut(duration: 1.1).repeatForever(autoreverses: true)
        // 오래 걸리는 일의 단추가 스피너를 보이기까지 기다리는 초다. 이보다 빨리 끝나는 일에서 스피너가 깜빡이지 않는다(`JobStage`).
        static let spinnerDelay: TimeInterval = 0.3
    }

    enum Typeface {
        static let pageTitle = Font.system(size: 28, weight: .bold)
        static let columnTitle = Font.system(size: 19, weight: .bold)
        static let sectionTitle = Font.system(size: phone ? 15 : 13, weight: .semibold)
        static let figure = Font.system(size: 26, weight: .bold).monospacedDigit()
        static let figureCompact = Font.system(size: 22, weight: .bold).monospacedDigit()
        static let figureMedium = Font.system(size: 17, weight: .bold)
        static let figureSmall = Font.system(size: 16, weight: .semibold).monospacedDigit()
        static let dayFigure = Font.system(size: 18, weight: .semibold).monospacedDigit()
        static let bodyLarge = Font.system(size: bodyLargeSize)
        static let bodyLargeSize = CGFloat(15)
        static let body = Font.system(size: bodySize)
        static let bodySize = CGFloat(phone ? 15 : 13)
        static let bodyStrong = Font.system(size: bodySize, weight: .semibold)
        static let sidebar = Font.system(size: (bodySize * Size.chromeScale).rounded())
        static let caption = Font.system(size: phone ? 13 : 12)
        // 문제, 보기, 풀이의 글이다. Computer Modern은 같은 점 크기에서 SF보다 작아 보여 한 단계 키운다.
        static let study = StudyFont.font(size: studySize)
        static let studySize = CGFloat(15)
        static let mono = Font.system(size: 12, design: .monospaced)
        static let label = Font.system(size: phone ? 12 : 11, weight: .semibold)
    }

    enum Glyph {
        static let tiny = Font.system(size: 8, weight: .bold)
        static let small = Font.system(size: 10, weight: .bold)
        static let regular = Font.system(size: 11, weight: .semibold)
        static let check = Font.system(size: 16)
        static let toolbar = Font.system(size: toolbarSize)
        static let toolbarSize: CGFloat = 15  // design: one-off. A type size, which the grid leaves out.
        static let line = Font.system(size: lineSize)
        static let lineSize: CGFloat = 16
        // 글 칸 안에 놓이는 단추의 아이콘이다. 13pt 글 옆에서 `line`은 커 보인다.
        static let field = Font.system(size: 14)
        static let lineTitle = Font.system(size: 20)
        static let fab = Font.system(size: 18, weight: .semibold)
        static let large = Font.system(size: 22)
    }
}

extension EnvironmentValues {
    @Entry var accent: CourseAccent = .gray
    // 노트를 그리는 보기(미리보기, Claude 패널)가 읽는 콜아웃 종류 표다. 창이 설정에서 만들어 넣는다.
    @Entry var noteCallouts: CalloutTable = .standard
}

extension View {
    // 과목 색이 뷰에 닿는 길은 이것 하나다. 과목을 읽는 것(점, 채움, 주 버튼)은 `\.accent`를, ghost 버튼은 `.tint`를
    // 읽는다. 둘을 따로 주면 accent만 받은 시트가 주 버튼은 과목 색으로, ghost 버튼은 시스템 색으로 그렸다. 과목이 없는
    // `.gray`는 tint를 시스템에 맡긴다.
    func courseAccent(_ accent: CourseAccent) -> some View {
        environment(\.accent, accent).tint(accent == .gray ? nil : accent.ink)
    }
}

extension View {
    func shadow(_ shadow: Theme.Shadow, color: Color = .black, shown: Bool = true) -> some View {
        self.shadow(color: color.opacity(shown ? shadow.opacity : 0), radius: shadow.radius, y: shadow.y)
    }

    func frame(_ size: CGSize, alignment: Alignment = .center) -> some View {
        frame(width: size.width, height: size.height, alignment: alignment)
    }
}

extension Color {
    init(light: UInt32, dark: UInt32, lightOpacity: CGFloat = 1, darkOpacity: CGFloat = 1) {
        #if os(macOS)
        self.init(
            nsColor: NSColor(name: nil) { appearance in
                appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
                    ? NSColor(hex: dark, alpha: darkOpacity) : NSColor(hex: light, alpha: lightOpacity)
            })
        #else
        self.init(
            uiColor: UIColor { traits in
                traits.userInterfaceStyle == .dark ? UIColor(hex: dark, alpha: darkOpacity) : UIColor(hex: light, alpha: lightOpacity)
            })
        #endif
    }
}

#if os(macOS)
private extension NSColor {
    convenience init(hex: UInt32, alpha: CGFloat = 1) {
        self.init(
            srgbRed: CGFloat(hex >> 16 & 0xFF) / 255, green: CGFloat(hex >> 8 & 0xFF) / 255, blue: CGFloat(hex & 0xFF) / 255, alpha: alpha)
    }
}
#else
private extension UIColor {
    convenience init(hex: UInt32, alpha: CGFloat = 1) {
        self.init(
            red: CGFloat(hex >> 16 & 0xFF) / 255, green: CGFloat(hex >> 8 & 0xFF) / 255, blue: CGFloat(hex & 0xFF) / 255, alpha: alpha)
    }
}
#endif

extension Workspace {
    func accent(_ id: UUID, token: String? = nil) -> CourseAccent {
        guard let course = course(id) else { return .gray }
        let siblings = semester(of: course.file.course).map { courses(in: $0).map(\.id) } ?? []
        return CourseAccent.resolve(token: token ?? course.file.course.color, position: siblings.firstIndex(of: id) ?? 0)
    }
}
