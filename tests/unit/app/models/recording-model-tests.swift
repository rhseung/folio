import FolioActions
import FolioDomain
import FolioStorage
import Foundation
import Testing

@testable import Folio

@MainActor
private struct CourseFixture {
    let workspace: Workspace
    let course: LoadedCourse
    var courseId: UUID { course.id }

    init() throws {
        workspace = try fixtureWorkspace()
        course = try #require(workspace.courses.first)
    }
}

@MainActor
struct RecordingPlayerModelTests {
    let linearAlgebra = UUID(uuidString: "C0000000-0000-4000-8000-000000000001")!

    func recorded(_ workspace: Workspace, bookmarks: [TimeInterval] = [], lines: [LectureTranscript.Line] = []) async throws
        -> RecordingPlayerModel
    {
        let ctx = ActionContext(gist: try #require(workspace.gist), device: workspace.device, now: workspace.now)
        let store = try ctx.store(linearAlgebra)
        let recording = Recording(
            device: workspace.device, at: .now, sessionId: nil, file: "Recordings/a.m4a", duration: 60, bookmarks: bookmarks)
        try FileManager.default.createDirectory(at: store.recordingsURL, withIntermediateDirectories: true)
        try Data("audio".utf8).write(to: store.fileURL(recording.file))
        try store.saveTranscript(LectureTranscript(locale: "ko-KR", lines: lines), of: recording)
        try ctx.edit(linearAlgebra) { $0.recordings = [recording] }
        workspace.reload()
        let model = RecordingPlayerModel(workspace: workspace, courseId: linearAlgebra, store: store, recording: recording)
        await model.readTranscript()
        return model
    }

    @Test func searchKeepsTranscriptIndicesAndMarksBookmarks() throws {
        let f = try CourseFixture()
        let recording = Recording(device: f.workspace.device, at: .now, sessionId: nil, file: "Recordings/a.m4a", bookmarks: [10])
        let model = RecordingPlayerModel(workspace: f.workspace, courseId: f.courseId, store: f.course.store, recording: recording)
        model.transcript = LectureTranscript(
            locale: "ko-KR",
            lines: [
                .init(start: 0, end: 5, text: "그래프 정의"),
                .init(start: 5, end: 11, text: "트리"),
                .init(start: 11, end: 20, text: "그래프 탐색"),
            ])
        #expect(model.shownLines.map(\.bookmarked) == [false, true, false])
        model.query = "그래프"
        #expect(model.shownLines.map(\.index) == [0, 2])
        #expect(model.hasLines)
    }

    @Test func theAddressFollowsThePlayer() async throws {
        let model = try await recorded(
            try fixtureWorkspace(), lines: [.init(start: 0, end: 20, text: "가"), .init(start: 20, end: 60, text: "나")])
        let link = AppLink(.recording, model.recording.id)
        model.follow(link.with(.time(30)))
        #expect(model.player.time == 30 && model.player.duration == 60)
        #expect(model.viewedLink == link.with(.time(30)))
        #expect(model.seekedTo == 30 && model.seekedTo.flatMap(model.lineIndex) == 1)

        model.player.seek(42)
        model.follow(link.with(.time(30)))
        #expect(model.player.time == 30)
        model.player.seek(42)
        model.follow(model.viewedLink)
        #expect(model.player.time == 42)

        model.follow(AppLink(.recording, UUID(), anchor: .time(5)))
        #expect(model.player.time == 42)
    }

    func picking(_ texts: [String]) throws -> RecordingPlayerModel {
        let f = try CourseFixture()
        let recording = Recording(device: f.workspace.device, at: .now, sessionId: nil, file: "Recordings/a.m4a")
        let model = RecordingPlayerModel(workspace: f.workspace, courseId: f.courseId, store: f.course.store, recording: recording)
        model.transcript = LectureTranscript(
            locale: "ko-KR",
            lines: texts.enumerated().map { i, text in
                LectureTranscript.Line(start: Double(i * 5), end: Double(i * 5 + 5), text: text)
            })
        return model
    }

    @Test func copyingNeedsAPick() throws {
        let model = try picking(["행렬", "고윳값"])
        #expect(!model.canCopy)
        #expect(model.copiedText == "")
        model.select(1, extending: false)
        #expect(model.canCopy)
        #expect(model.copiedText == "고윳값")
    }

    @Test func aPlainPickStartsOver() throws {
        let model = try picking(["a", "b", "c", "d"])
        model.select(0, extending: false)
        model.select(2, extending: true)
        model.select(3, extending: false)
        #expect(model.selected == [3])
    }

    @Test func shiftExtendsFromTheAnchor() throws {
        let model = try picking(["a", "b", "c", "d", "e"])
        model.select(3, extending: true)
        #expect(model.selected == [3], "with nothing picked yet, Shift-click picks just that line")
        model.select(1, extending: true)
        #expect(model.selected == [1, 2, 3])
        model.select(4, extending: true)
        #expect(model.selected == [3, 4])
    }

    @Test func aRangeSkipsLinesASearchHides() throws {
        let model = try picking(["그래프 정의", "트리", "그래프 탐색", "그래프 색칠"])
        model.query = "그래프"
        model.select(0, extending: false)
        model.select(3, extending: true)
        #expect(model.selected == [0, 2, 3])
    }

    @Test func selectAllTakesTheShownLines() throws {
        let model = try picking(["그래프 정의", "트리", "그래프 탐색"])
        model.selectAll()
        #expect(model.selected == [0, 1, 2])
        model.query = "그래프"
        model.select(1, extending: false)
        model.selectAll()
        #expect(model.selected == [0, 2])
    }

    @Test func aHoldStartsATouchRange() async throws {
        let model = try picking(["a", "b", "c", "d", "e"])
        model.select(4, extending: false)
        model.hold(1)
        #expect(model.ranging)
        #expect(model.selected == [1])
        model.select(3, extending: true)
        #expect(model.selected == [1, 2, 3])
        #expect(!model.allSelected)
        model.selectAll()
        #expect(model.allSelected)
        model.endRange()
        #expect(!model.ranging)
        model.hold(0)
        await model.reloadTranscript()
        #expect(!model.ranging, "a new transcript drops the range with the pick")
    }

    @Test func copiedTextKeepsTranscriptOrder() throws {
        let model = try picking(["행렬", "고윳값", "대각화"])
        model.select(2, extending: false)
        model.select(0, extending: true)
        #expect(model.copiedText == "행렬\n고윳값\n대각화")
        model.selectAll()
        #expect(model.copiedText == model.transcript?.text)
        #expect(model.copyLabel == String(localized: .recordingCopyLines(3)))
    }

    @Test func aNewTranscriptDropsThePick() async throws {
        let model = try picking(["행렬", "고윳값"])
        model.selectAll()
        await model.reloadTranscript()
        #expect(!model.canCopy)
        #expect(model.copyLabel == String(localized: .recordingCopy))
    }

    // 페이지의 배치는 줄이 있는지에 따라 정해지므로, 줄을 읽기 전에 줄 자리를 잡아야 한다.
    @Test func keepsRoomForTheTranscriptBeforeReadingIt() async throws {
        let f = try CourseFixture()
        let heard = Recording(device: f.workspace.device, at: .now, sessionId: nil, file: "Recordings/a.m4a")
        try f.course.store.saveTranscript(LectureTranscript(locale: "ko-KR", lines: [.init(start: 0, end: 5, text: "그래프 정의")]), of: heard)
        let model = RecordingPlayerModel(workspace: f.workspace, courseId: f.courseId, store: f.course.store, recording: heard)
        #expect(model.showsLines && model.readingTranscript && !model.hasLines)
        await model.readTranscript()
        #expect(model.showsLines && !model.readingTranscript && model.hasLines)

        let silent = Recording(device: f.workspace.device, at: .now, sessionId: nil, file: "Recordings/b.m4a")
        let quiet = RecordingPlayerModel(workspace: f.workspace, courseId: f.courseId, store: f.course.store, recording: silent)
        #expect(!quiet.showsLines && !quiet.readingTranscript)
    }

    @Test func aMarkInAPauseGoesOnTheLineBefore() async throws {
        let model = try await recorded(
            try fixtureWorkspace(), bookmarks: [12, 3],
            lines: [
                .init(start: 0, end: 5, text: "행렬"), .init(start: 20, end: 25, text: "고윳값"),
            ])
        #expect(model.shownLines.map(\.bookmarked) == [true, false])
        #expect(model.bookmarks == [3, 12])
    }

    @Test func aStoppedRecordingCanBeDeleted() async throws {
        let workspace = try fixtureWorkspace()
        let model = try await recorded(workspace)
        #expect(model.removalRefusal == nil && model.canTranscribe)
        model.remove()
        #expect(workspace.course(linearAlgebra)?.file.recordings.isEmpty == true)
        #expect(!FileManager.default.fileExists(atPath: model.store.fileURL(model.recording.file).path))
        #expect(!FileManager.default.fileExists(atPath: model.store.fileURL(model.recording.transcriptFile).path))
    }

    @Test func aRecordingStillMovingIntoTheCourseIsKept() async throws {
        let workspace = try fixtureWorkspace()
        let model = try await recorded(workspace)
        workspace.finishingRecordings.insert(model.recording.id)
        #expect(model.removalRefusal != nil && !model.canTranscribe)
        model.remove()
        #expect(workspace.course(linearAlgebra)?.file.recordings.count == 1)
    }

    @Test func aLeftoverRecordingIsTriedOncePerLaunch() async throws {
        let workspace = try fixtureWorkspace()
        let recording = Recording(device: workspace.device, at: .now, sessionId: nil, file: "Recordings/a.m4a")
        try workspace.pendingRecordings.save(PendingRecording(courseId: linearAlgebra, recording: recording))
        try Data("not audio".utf8).write(to: workspace.pendingRecordings.audioURL(of: recording.id))

        workspace.recoverRecordings()
        try await waitFor { workspace.error != nil }
        workspace.error = nil
        workspace.reload()
        // 건너뛰었다면 기다릴 것이 없고, 다시 시도했다면 300ms는 첫 시도처럼 실패하기에 충분한 시간이다.
        try await Task.sleep(for: .milliseconds(300))
        #expect(workspace.error == nil)
        #expect(workspace.pendingRecordings.all().map(\.recording.id) == [recording.id])
    }

    @Test func aLeftoverOfAnotherFolderIsLeftAlone() async throws {
        let workspace = try fixtureWorkspace()
        let recording = Recording(device: workspace.device, at: .now, sessionId: nil, file: "Recordings/a.m4a")
        try workspace.pendingRecordings.save(PendingRecording(courseId: UUID(), recording: recording))
        try Data("not audio".utf8).write(to: workspace.pendingRecordings.audioURL(of: recording.id))
        workspace.recoverRecordings()
        #expect(workspace.recoveryTried.isEmpty)
    }

    private func waitFor(_ condition: () -> Bool) async throws {
        for _ in 0..<250 where !condition() { try await Task.sleep(for: .milliseconds(20)) }
        #expect(condition())
    }

    // 말소리가 든 파일과 이 Mac의 음성 모델이 필요하므로, `TEST_RUNNER_FOLIO_TRANSCRIBE_AUDIO=<한국어 음성 m4a>`를 줄 때만 실행한다.
    @Test(.enabled(if: ProcessInfo.processInfo.environment["FOLIO_TRANSCRIBE_AUDIO"] != nil))
    func aRecordingWithoutCaptionsIsTranscribedFromItsAudio() async throws {
        let workspace = try fixtureWorkspace()
        let model = try await recorded(workspace)
        let audio = URL(filePath: try #require(ProcessInfo.processInfo.environment["FOLIO_TRANSCRIBE_AUDIO"]))
        try FileManager.default.removeItem(at: model.store.fileURL(model.recording.file))
        try FileManager.default.copyItem(at: audio, to: model.store.fileURL(model.recording.file))
        #expect(!model.hasLines)
        workspace.transcribe(model.recording, course: linearAlgebra, engine: .apple)
        #expect(model.phase != nil)
        while model.phase != nil { try await Task.sleep(for: .milliseconds(200)) }
        #expect(workspace.error == nil)
        await model.reloadTranscript()
        #expect(model.transcript?.text.contains("컴파일러") == true)
    }

    @Test func whispersFillersAreDroppedButSpeechIsKept() {
        #expect(WhisperTranscriber.isFiller("감사합니다."))
        #expect(WhisperTranscriber.isFiller(" 시청해 주셔서 감사합니다!"))
        #expect(WhisperTranscriber.isFiller("Thank you."))
        #expect(!WhisperTranscriber.isFiller("들어 주셔서 감사합니다. 다음 시간에는 LR 파서를 봅니다."))
    }
}

@MainActor
struct RecordingBarModelTests {
    @Test func theSessionOpensItsNoteElseTheSessionsList() throws {
        let workspace = try fixtureWorkspace()
        let session = try #require(workspace.run(SessionAdd(course: graphTheory, date: .now))?.made)
        let recording = Recording(device: workspace.device, at: .now, sessionId: session, file: "Recordings/a.m4a")
        workspace.recorder.stage(recording, course: graphTheory, title: "그래프 이론")
        let model = RecordingBarModel(workspace: workspace)
        #expect(model.sessionLink == .course(graphTheory, page: .sessions))

        let review = try #require(workspace.run(SessionNote(course: graphTheory, session: session, kind: .review))?.made)
        #expect(model.sessionLink == AppLink(.note, review))
        let rough = try #require(workspace.run(SessionNote(course: graphTheory, session: session, kind: .rough))?.made)
        #expect(model.sessionLink == AppLink(.note, rough))
    }
}

@MainActor
struct TranscriptionContextModelTests {
    let workspace: Workspace
    let session: UUID
    let slides: FolioDomain.Material

    init() throws {
        workspace = try fixtureWorkspace()
        workspace.run(MaterialTrack(course: graphTheory))
        session = try #require(workspace.run(SessionAdd(course: graphTheory, date: .now))?.made)
        slides = try #require(workspace.course(graphTheory)?.file.materials.first { $0.path == "Lectures/05_Matchings.pdf" })
    }

    var file: CourseFile { workspace.course(graphTheory)!.file }
    var store: CourseStore { workspace.course(graphTheory)!.store }

    func player(context: TranscriptionContext?, lines: Bool = true, pages: [PageVisit] = []) async throws -> RecordingPlayerModel {
        let recording = Recording(
            device: workspace.device, at: .now, sessionId: session, file: "Recordings/a.m4a", duration: 300, pages: pages)
        try FileManager.default.createDirectory(at: store.recordingsURL, withIntermediateDirectories: true)
        try Data("audio".utf8).write(to: store.fileURL(recording.file))
        try store.saveTranscript(
            LectureTranscript(locale: "ko-KR", lines: lines ? [.init(start: 0, end: 5, text: "매칭")] : [], context: context), of: recording)
        let ctx = ActionContext(gist: try #require(workspace.gist), device: workspace.device, now: workspace.now)
        try ctx.edit(graphTheory) { $0.recordings = [recording] }
        workspace.reload()
        let model = RecordingPlayerModel(workspace: workspace, courseId: graphTheory, store: store, recording: recording)
        await model.readTranscript()
        return model
    }

    func current() throws -> TranscriptionContext {
        file.transcriptionContext(for: try #require(file.sessions.first { $0.id == session }))
    }

    @Test func showsWhatTheTranscriptWasToldAndNoticesLinksSince() async throws {
        workspace.run(MaterialLinkSession(course: graphTheory, material: slides.id, session: session, firstPage: 3, lastPage: 12))
        let model = try await player(context: try current().reading("matching matching augmenting path augmenting path"))
        #expect(model.showsContext && model.contextNote == nil && model.contextTermsRead)
        #expect(model.shownContext?.slides.map(\.path) == ["Lectures/05_Matchings.pdf"])
        #expect(model.contextSummary.hasPrefix("05_Matchings.pdf 3–12쪽"))
        #expect(!model.contextChanged)

        workspace.run(MaterialLinkSession(course: graphTheory, material: slides.id, session: session, firstPage: 3, lastPage: 20))
        #expect(model.contextChanged)
        #expect(model.shownContext?.slides.first?.last == 12)
    }

    @Test func noSlidesSaysWhatWasUsedInsteadWithoutAWarning() async throws {
        let bare = try await player(context: try current())
        #expect(bare.contextSummary == String(localized: .recordingContextNothing))

        let unit = try #require(workspace.run(UnitAdd(course: graphTheory, title: "매칭"))?.made)
        workspace.run(UnitLink(course: graphTheory, unit: unit, sessions: [session]))
        let withUnit = try await player(context: try current())
        #expect(withUnit.contextSummary == String(localized: .recordingContextNoSlides))
        #expect(withUnit.shownContext?.topics == ["매칭"])
        #expect(withUnit.materialsLink == .course(graphTheory, page: .materials))
    }

    @Test func anOldTranscriptSaysItKeptNoContext() async throws {
        let model = try await player(context: nil)
        #expect(model.contextNote == String(localized: .recordingContextUnrecorded))
        #expect(!model.contextChanged)
        await model.loadContext()
        #expect(model.contextTermsRead)
        let upcoming = try await player(context: nil, lines: false)
        #expect(upcoming.contextNote == String(localized: .recordingContextUpcoming))
    }

    @Test func pagesKeptWhileRecordingAreTheContext() async throws {
        let model = try await player(
            context: nil, pages: [PageVisit(at: 0, materialId: slides.id, page: 4), PageVisit(at: 60, materialId: slides.id, page: 6)])
        #expect(model.shownContext?.source == .recording)
        #expect(model.shownContext?.slides.map { [$0.first, $0.last] } == [[4, 6]])
    }

    @Test func lecturePagesTurnedWhileRecordingAreKept() throws {
        let recording = Recording(device: workspace.device, at: .now, sessionId: session, file: "Recordings/a.m4a")
        workspace.recorder.stage(recording, course: graphTheory, title: "그래프 이론")
        workspace.showing(page: 3, of: slides, course: graphTheory)
        workspace.showing(page: 3, of: slides, course: graphTheory)
        workspace.showing(page: 4, of: slides, course: graphTheory)

        workspace.showing(page: 1, of: slides, course: linearAlgebraID)
        var syllabus = slides
        syllabus.role = .syllabus
        workspace.showing(page: 1, of: syllabus, course: graphTheory)
        workspace.showing(page: nil, of: slides, course: graphTheory)
        #expect(workspace.recorder.snapshot?.pages.map(\.page) == [3, 4, nil])
        #expect(workspace.recorder.snapshot?.pages.allSatisfy { $0.materialId == slides.id } == true)
        #expect(workspace.recorder.snapshot?.duration == workspace.recorder.elapsed)
    }

    @Test func theCardSaysItIsStillReadingUntilTheCaptionsAreTold() throws {
        let recording = Recording(device: workspace.device, at: .now, sessionId: session, file: "Recordings/a.m4a")
        workspace.recorder.stage(recording, course: graphTheory, title: "그래프 이론")
        let model = RecordingBarModel(workspace: workspace)
        #expect(model.contextSummary == String(localized: .recordingContextReading))
        #expect(model.materialsLink == .course(graphTheory, page: .materials))
    }

    let linearAlgebraID = UUID(uuidString: "C0000000-0000-4000-8000-000000000001")!
}

private actor Overlap {
    private var running = 0
    private(set) var most = 0
    private(set) var runs = 0
    func enter() { running += 1; runs += 1; most = max(most, running) }
    func leave() { running -= 1 }
}

@MainActor
struct TranscriptionQueueTests {
    @Test func aCancelledJobIsNotOverlappedByTheOneAskedForAgain() async throws {
        let queue = TranscriptionQueue()
        let overlap = Overlap()
        let id = UUID()
        let work: @Sendable (@escaping @Sendable (TranscriptionPhase) -> Void) async throws -> Void = { _ in
            await overlap.enter()
            let until = ContinuousClock.now + .milliseconds(200)
            while ContinuousClock.now < until { await Task.yield() }
            await overlap.leave()
        }

        queue.run(id, failed: { _ in }, work)
        try await Task.sleep(for: .milliseconds(50))
        queue.cancel(id)
        #expect(queue.phase(of: id) == nil)

        queue.run(id, failed: { _ in }, work)
        #expect(queue.phase(of: id) == .waiting)
        let deadline = ContinuousClock.now + .seconds(5)
        while queue.phase(of: id) != nil, ContinuousClock.now < deadline { try await Task.sleep(for: .milliseconds(20)) }
        #expect(queue.phase(of: id) == nil)
        #expect(await overlap.runs == 2)
        #expect(await overlap.most == 1)
    }

    @Test func askingAgainForAQueuedRecordingDoesNothing() async throws {
        let queue = TranscriptionQueue()
        let overlap = Overlap()
        let id = UUID()
        let work: @Sendable (@escaping @Sendable (TranscriptionPhase) -> Void) async throws -> Void = { _ in
            await overlap.enter()
            try? await Task.sleep(for: .milliseconds(100))
            await overlap.leave()
        }
        queue.run(id, failed: { _ in }, work)
        queue.run(id, failed: { _ in }, work)
        let deadline = ContinuousClock.now + .seconds(5)
        while queue.phase(of: id) != nil, ContinuousClock.now < deadline { try await Task.sleep(for: .milliseconds(20)) }
        #expect(await overlap.runs == 1)
    }
}

struct LectureLoudnessTests {
    @Test func aClassFillsTheScale() {
        #expect(LectureLoudness.level(-80) == 0)
        #expect(LectureLoudness.level(-57) == 0)
        #expect(LectureLoudness.level(-49.5) == 0.5)
        #expect(LectureLoudness.level(-42) == 1)
        #expect(LectureLoudness.level(-10) == 1)
    }
}

struct MicrophoneTapTests {
    private let mac = MicrophoneTap.Stream(sampleRate: 48_000, channels: 1)
    private let airPods = MicrophoneTap.Stream(sampleRate: 24_000, channels: 1)

    @Test func tapsWhenTheNodeRunsAtTheHardwareRate() {
        #expect(MicrophoneTap.plan(hardware: mac, node: mac) == .tap)
        #expect(MicrophoneTap.plan(hardware: mac, node: .init(sampleRate: 48_000, channels: 2)) == .tap)
    }

    // 2026-11-11에 앱이 충돌한 원인이다. 하드웨어는 48kHz로 돌아왔는데 엔진은 여전히 AirPods의 24kHz로 읽었다.
    @Test func rebuildsWhenTheNodeHoldsAnotherDevicesRate() {
        #expect(MicrophoneTap.plan(hardware: mac, node: airPods) == .rebuild)
        #expect(MicrophoneTap.plan(hardware: airPods, node: mac) == .rebuild)
        #expect(MicrophoneTap.plan(hardware: mac, node: .init(sampleRate: 0, channels: 0)) == .rebuild)
        #expect(MicrophoneTap.plan(hardware: mac, node: .init(sampleRate: 48_000, channels: 0)) == .rebuild)
    }

    @Test func noInputWithoutAMicrophone() {
        #expect(MicrophoneTap.plan(hardware: .init(sampleRate: 0, channels: 0), node: .init(sampleRate: 0, channels: 0)) == .noInput)
        #expect(MicrophoneTap.plan(hardware: .init(sampleRate: 48_000, channels: 0), node: mac) == .noInput)
    }

    @Test func restartsAStoppedOrSilentEngineOnceItHadTimeToStart() {
        #expect(!MicrophoneTap.restartDue(running: true, sinceHeard: 0.1, sinceRestart: 30))
        #expect(MicrophoneTap.restartDue(running: false, sinceHeard: 0.1, sinceRestart: 30))
        // tap이 버퍼를 전혀 주지 않는 상태("config change pending")로 실행 중이다.
        #expect(MicrophoneTap.restartDue(running: true, sinceHeard: 2.5, sinceRestart: 2.5))
        #expect(!MicrophoneTap.restartDue(running: true, sinceHeard: 1.9, sinceRestart: 1.9))
        // 새 엔진에는 시작할 시간 1초를 준다.
        #expect(!MicrophoneTap.restartDue(running: false, sinceHeard: 0.5, sinceRestart: 0.5))
    }
}
