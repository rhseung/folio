import FolioActions
import FolioDomain
import FolioFixtures
import SwiftUI
import Testing

@testable import Folio

@MainActor @Suite(.serialized)
struct ScreenFitTests {
    static let widths: [CGFloat] = [390, 720, 1440]

    @Test func everyKindOfLinkHasAScreen() throws {
        let workspace = try Workspace.scenario(.busyDay)
        let course = try #require(workspace.currentCourses.first)
        if course.file.materials.isEmpty { workspace.run(MaterialTrack(course: course.id)) }
        let unit = try #require(course.file.units.first?.id ?? workspace.run(UnitAdd(course: course.id, title: "매칭"))?.made)
        let card = StudyCard(device: workspace.device, at: .now, unitId: unit, front: "p", back: "a")
        workspace.run(CardSave(course: course.id, cards: [card], movedFrom: nil))
        workspace.run(ProblemSetAdd(course: course.id, title: "Exercise 1", numbers: ["1"]))
        if course.file.recordings.isEmpty {
            let recording = Recording(
                device: workspace.device, at: .now, sessionId: course.file.sessions.first?.id, file: "Recordings/a.m4a")
            try ActionContext(gist: try #require(workspace.gist), device: workspace.device).edit(course.id) {
                $0.recordings.append(recording)
            }
            workspace.reload()
        }

        let file = try #require(workspace.course(course.id)?.file)
        func first(_ kind: AppLink.Kind, _ ids: [UUID]) throws -> AppLink { AppLink(kind, try #require(ids.first, "no \(kind) to link")) }
        for kind in AppLink.Kind.allCases {
            let link: AppLink
            switch kind {
            case .today, .plan, .grades, .requirements, .people, .codes, .settings, .whatsNew, .history, .lms, .more: link = .place(kind)
            case .semester: link = AppLink(.semester, try #require(workspace.currentSemester).id)
            case .course: link = .course(course.id)
            case .session: link = try first(.session, file.sessions.map(\.id))
            case .unit: link = try first(.unit, file.units.map(\.id))
            case .note: link = try first(.note, file.notes.map(\.id))
            case .noteCards: link = try first(.noteCards, file.notes.map(\.id))
            case .booklet: link = .booklet(try #require(file.notes.first { $0.kind == .unit } ?? file.notes.first, "no note").id, .proof)
            case .material: link = try first(.material, file.materials.map(\.id))
            case .assignment: link = try first(.assignment, file.assignments.map(\.id))
            case .exam: link = try first(.exam, file.exams.map(\.id))
            case .problemSet: link = try first(.problemSet, file.problemSets.map(\.id))
            case .card: link = AppLink(.card, card.id)
            case .person: link = AppLink(.person, try #require(workspace.catalog.people.first).id)
            case .recording: link = try first(.recording, file.recordings.map(\.id))
            }
            let entry = try #require(workspace.entry(for: link), "\(kind): \(link) is found nowhere")
            let inCourse = kind.home == .course || kind.home == .study
            #expect(entry.course == (inCourse ? course.id : nil), "\(kind)")
            #expect(Screen(entry) != .missing, "\(kind) has no screen")
            #expect(Screen(entry).link != nil)
        }
        #expect(Screen(Navigator.Entry(link: AppLink(.exam, UUID()))) == .missing)
    }

    @Test func everyScreenFitsTheWidthItIsGiven() async throws {
        let workspace = try Workspace.scenario(.busyDay)
        var screens = ScreenCatalog.entries(workspace)
        let person = try #require(workspace.catalog.people.first)
        screens.append(("person", Navigator.Entry(link: AppLink(.person, person.id))))
        for (name, width, drawn) in try await measure(screens, workspace) {
            #expect(drawn <= width + 0.5, "\(name) at \(Int(width)) is \(drawn) wide")
        }
    }

    func measure(_ screens: [(name: String, entry: Navigator.Entry)], _ workspace: Workspace) async throws -> [(String, CGFloat, CGFloat)] {
        // 390에서는 iPad의 좁은 칸과 iPhone의 배치를 모두 본다.
        let frames = Self.widths.map { (width: $0, phone: false) } + [(width: 390, phone: true)]
        let jobs = screens.flatMap { name, entry in
            frames.map { width, phone in
                // 열 옆의 페이지는 들어가지 않는 부분을 잘라 창을 밀어내지 않는다. 여기서는 그 제한을 풀어서, 넘치는 페이지가 측정하는 창을 키우게 한다.
                let screen = ScreenView(workspace: workspace, entry: entry).environment(workspace).environment(\.revealsOverflow, true)
                    .environment(\.phoneShell, phone)
                    .environment(\.pageGutter, phone ? Theme.Space.l : Theme.Space.xxl)
                return RenderJob(name: phone ? "\(name), phone" : name, view: AnyView(screen), width: width, height: nil, scheme: .light)
            }
        }
        let drawn = try await measureOffscreen(jobs)
        return zip(jobs, drawn).map { job, drawn in (job.name, job.width ?? 0, drawn) }
    }
}

extension ScreenFitTests {
    func draw(
        _ entry: Navigator.Entry, _ workspace: Workspace, width: CGFloat, collapsed: Set<ColumnKind> = [],
        requests: Set<ScreenRequest> = []
    ) async throws -> (
        width: CGFloat, labels: [String]
    ) {
        let seen = LabelBox()
        let screen = ScreenView(workspace: workspace, entry: entry)
            .environment(workspace)
            .environment(\.revealsOverflow, true)
            .environment(\.columnPrefs, ColumnPrefs(collapsed: collapsed))
            .environment(\.screenRequests, requests)
            .onPreferenceChange(ColumnButtonLabels.self) { labels in MainActor.assumeIsolated { seen.labels = labels } }
        let drawn = try #require(
            try await measureOffscreen([RenderJob(name: "column", view: AnyView(screen), width: width, height: nil, scheme: .light)]).first)
        return (drawn, seen.labels)
    }

    @Test func aFoldedColumnLeavesItsButtonAndTheOverlayFits() async throws {
        let workspace = try Workspace.scenario(.busyDay)
        let course = try #require(workspace.currentCourses.first)
        let person = try #require(workspace.catalog.people.first)
        let sections = (show: String(localized: .designColumnShowSections), hide: String(localized: .designColumnHideSections))
        let list = (show: String(localized: .designColumnShowList), hide: String(localized: .designColumnHideList))
        let screens: [(Navigator.Entry, (show: String, hide: String))] = [
            (Navigator.Entry(link: .course(course.id), course: course.id), sections),
            (Navigator.Entry(link: .settings(AppLink.SettingsPage.general)), sections),
            (Navigator.Entry(link: AppLink(.person, person.id)), list),
        ]
        for (entry, label) in screens {
            for open in [false, true] {
                let drawn = try await draw(entry, workspace, width: 390, requests: open ? [.column] : [])
                #expect(drawn.width <= 390.5, "\(entry.link) at 390, open \(open), is \(drawn.width) wide")
                #expect(drawn.labels.contains(open ? label.hide : label.show), "\(entry.link) at 390, open \(open): \(drawn.labels)")
            }
        }

        for (entry, label) in screens {
            let docked = try await draw(entry, workspace, width: 1440)
            #expect(docked.labels.contains(label.hide), "\(entry.link) docked: \(docked.labels)")
            let hidden = try await draw(entry, workspace, width: 1440, collapsed: Set(ColumnKind.allCases))
            #expect(hidden.labels.contains(label.show), "\(entry.link) hidden by hand: \(hidden.labels)")
            #expect(hidden.width <= 1440.5)
        }
    }

    // 계획 화면은 "고치기"로 기간 행을 펼친 모습도 받은 폭에 들어가야 한다. 타임라인의 날짜 칸은 가로로 스크롤되어 폭을 밀어내지 않는다.
    @Test func thePlanScreenFitsWithItsPeriodsOpen() async throws {
        let workspace = try Workspace.scenario(.busyDay)
        for width in Self.widths {
            let drawn = try await draw(Navigator.Entry(link: .place(.plan)), workspace, width: width, requests: [.planPeriods])
            #expect(drawn.width <= width + 0.5, "plan with periods open at \(Int(width)) is \(drawn.width) wide")
        }
    }

    // 애셋 서랍은 화면이 아니라 노트 편집기 안의 띠지만, 펼친 격자의 검색과 머리 줄이 좁은 폭에서 넘치지 않는지 본다.
    @Test func theAssetTrayFitsInStripAndGrid() async throws {
        let workspace = try Workspace.scenario(.busyDay)
        let course = try #require(workspace.currentCourses.first)
        let id = try #require(workspace.run(NoteAdd(course: course.id, title: "서랍", kind: .free))?.made)
        let svg = #"<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 10 10"><rect class="ink" width="10" height="10"/></svg>"#
        for name in ["hall", "konig", "tutte"] { workspace.run(NoteFigureAdd(course: course.id, name: name, svg: svg)) }
        workspace.run(NoteWidgetAdd(course: course.id, id: UUID(), html: "<title>증가 경로</title><p>x</p>"))
        let loaded = try #require(workspace.course(course.id))
        let note = try #require(try loaded.store.note(id: id))
        let editor = NoteEditorModel(workspace: workspace, course: loaded, note: note)
        editor.load()
        editor.body = "![[hall.svg]]"
        var jobs: [RenderJob] = []
        for expanded in [false, true] {
            for width in Self.widths {
                let tray = AssetTrayModel(editor: editor)
                tray.reload()
                tray.expanded = expanded
                jobs.append(
                    RenderJob(
                        name: expanded ? "grid" : "strip", view: AnyView(AssetTray(model: tray).environment(workspace)), width: width,
                        height: nil, scheme: .light))
            }
        }
        for (job, drawn) in zip(jobs, try await measureOffscreen(jobs)) {
            #expect(drawn <= (job.width ?? 0) + 0.5, "asset tray \(job.name) at \(Int(job.width ?? 0)) is \(drawn) wide")
        }
    }

    @Test func aFoldedListWithNothingBesideIsThePageWithNoButton() async throws {
        let workspace = try Workspace.scenario(.busyDay)
        let drawn = try await draw(Navigator.Entry(link: .place(.people)), workspace, width: 390)
        #expect(drawn.width <= 390.5)
        #expect(!drawn.labels.contains(String(localized: .designColumnShowList)))
    }
}

@MainActor private final class LabelBox {
    var labels: [String] = []
}
