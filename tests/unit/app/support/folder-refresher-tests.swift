import FolioActions
import FolioDomain
import FolioFixtures
import FolioStorage
import Foundation
import Testing

@testable import Folio

@MainActor
struct FolderRefresherTests {
    let workspace: Workspace
    let gist: GISTStore
    let courseFile: URL

    init() throws {
        workspace = try fixtureWorkspace()
        gist = try #require(workspace.gist)
        courseFile = try #require(workspace.course(graphTheory)).store.courseFileURL
    }

    // 다른 기기나 `folio` CLI처럼 이 앱을 거치지 않고 쓴다.
    func addExamOutside(_ title: String) throws {
        try ExamAdd(course: graphTheory, title: title).run(ActionContext(gist: gist, device: UUID(), calendar: workspace.calendar))
    }

    func settle() async throws {
        while !workspace.refresher.isSettled { try await Task.sleep(for: .milliseconds(10)) }
    }

    func examTitles() -> [String] { workspace.course(graphTheory)?.file.exams.map(\.title) ?? [] }

    @Test func aRefreshShowsWhatChangedOutside() async throws {
        try addExamOutside("밖에서 넣은 시험")
        let (notes, study, data) = (workspace.notesRevision, workspace.studyRevision, workspace.dataRevision)
        #expect(!examTitles().contains("밖에서 넣은 시험"))
        workspace.refresher.refresh()
        try await settle()
        #expect(examTitles().contains("밖에서 넣은 시험"))
        #expect(workspace.notesRevision > notes && workspace.studyRevision > study && workspace.dataRevision > data)
    }

    // 앱이 앞으로 올 때마다 읽으므로, 바뀐 것이 없으면 열린 화면이 다시 읽지 않아야 한다.
    @Test func aRefreshThatFindsNothingNewLeavesTheRevisionsAlone() async throws {
        let (notes, study, data) = (workspace.notesRevision, workspace.studyRevision, workspace.dataRevision)
        workspace.refresher.resume()
        try await settle()
        #expect(workspace.notesRevision == notes && workspace.studyRevision == study && workspace.dataRevision == data)
    }

    @Test func comingForwardAfterWatchingStoppedRereadsNotesAndCards() async throws {
        let (notes, study) = (workspace.notesRevision, workspace.studyRevision)
        workspace.refresher.pause()
        workspace.refresher.resume()
        try await settle()
        #expect(workspace.notesRevision == notes + 1 && workspace.studyRevision == study + 1)
    }

    // 읽는 동안 이 앱이 쓴 것이 있으면 읽은 값은 그 쓰기보다 옛것이다.
    @Test func aRefreshThatStartedBeforeAWriteDoesNotShowTheOlderFile() async throws {
        workspace.refresher.refresh()
        workspace.run(ExamAdd(course: graphTheory, title: "읽는 동안 넣은 시험"))
        try addExamOutside("밖에서 넣은 시험")
        try await settle()
        #expect(examTitles().contains("읽는 동안 넣은 시험"))
        #expect(examTitles().contains("밖에서 넣은 시험"))
    }

    @Test func aCourseStillInICloudStaysAsItWasShown() throws {
        let before = try #require(workspace.course(graphTheory)).file
        let transcript = workspace.transcript
        let away: Set<URL> = [courseFile, gist.transcriptURL]
        let reading = gist.read { away.contains($0) }
        #expect(reading.waiting.count == 2)
        #expect(!workspace.show(reading))
        #expect(workspace.course(graphTheory)?.file == before)
        #expect(workspace.transcript == transcript)
        #expect(workspace.error == nil)
    }

    @Test func aCourseThatCannotBeReadIsReportedAndTheOthersStay() throws {
        let count = workspace.courses.count
        try Data("{".utf8).write(to: courseFile)
        #expect(workspace.show(gist.read()))
        #expect(workspace.course(graphTheory) == nil)
        #expect(workspace.courses.count == count - 1)
        #expect(workspace.error != nil)
    }

    // 앱이 앞으로 올 때마다 폴더를 다시 읽으므로, 같은 실패를 거듭 알리면 고칠 때까지 같은 창이 계속 뜬다.
    @Test func theSameFailureIsReportedOnceUntilItChanges() throws {
        try Data("{".utf8).write(to: courseFile)
        workspace.show(gist.read())
        let message = try #require(workspace.error)
        #expect(message.contains(ErrorReason.damaged.text))
        #expect(message.contains(courseFile.deletingLastPathComponent().deletingLastPathComponent().lastPathComponent))

        workspace.error = nil
        workspace.show(gist.read())
        #expect(workspace.error == nil)

        try Data("{".utf8).write(to: gist.catalogURL)
        workspace.show(gist.read())
        #expect(workspace.error?.contains(StandardLayout.catalogFile) == true)
    }

    @Test func aFailureThatWasFixedIsReportedAgainWhenItReturns() throws {
        let good = try Data(contentsOf: courseFile)
        try Data("{".utf8).write(to: courseFile)
        workspace.show(gist.read())
        try good.write(to: courseFile)
        workspace.show(gist.read())
        workspace.error = nil
        try Data("{".utf8).write(to: courseFile)
        workspace.show(gist.read())
        #expect(workspace.error != nil)
    }

    @Test func aGoneFolderKeepsEverythingShown() throws {
        let count = workspace.courses.count
        try FileManager.default.removeItem(at: gist.url)
        workspace.error = nil
        #expect(!workspace.show(gist.read()))
        #expect(workspace.courses.count == count)
        #expect(workspace.error != nil)
    }

    // 설정 화면, 사이드바 순서, 배치 저장은 설정 전체를 보낸다. 읽지 못한 설정 위에 저장하면 실제 파일이 화면의 값으로 바뀐다.
    @Test func settingsThatWereNotReadAreNotSaved() throws {
        var custom = workspace.settings
        custom.classMinutes = 50
        workspace.saveSettings(custom)
        #expect(try gist.loadSettings().model.classMinutes == 50)

        workspace.show(gist.read { $0 == gist.settingsURL })
        var edited = workspace.settings
        edited.classMinutes = 75
        workspace.saveSettings(edited)
        #expect(workspace.error != nil)
        #expect(try gist.loadSettings().model.classMinutes == 50)

        workspace.error = nil
        workspace.show(gist.read())
        workspace.saveSettings(edited)
        #expect(workspace.error == nil)
        #expect(try gist.loadSettings().model.classMinutes == 75)
    }

    // 읽지 못한 문서는 전에 보이던 값을 두는데, 그 값이 다른 폴더의 것이면 안 된다.
    @Test func anotherFolderDoesNotShowWhatThePreviousOneDid() throws {
        let other = try Fixture.standard.copyToTemp()
        try Data("{".utf8).write(to: GISTStore(url: other).transcriptURL)
        #expect(!workspace.transcript.semesters.isEmpty)
        workspace.open(other, remember: false)
        #expect(workspace.transcript == Transcript())
        #expect(workspace.courses.allSatisfy { $0.store.url.path.hasPrefix(other.path) })
        #expect(!workspace.can(TranscriptTarget(gpa: 3.5)))
    }

    // 이 앱의 쓰기도 file presenter로 돌아온다. 그것을 밖의 변경으로 읽으면 저장할 때마다 폴더를 다시 읽는다.
    @Test func thisAppsOwnWritesAreNotReadAsOutsideChanges() throws {
        let path = try #require(gist.relativePath(of: courseFile))
        workspace.run(ExamAdd(course: graphTheory, title: "중간고사"))
        workspace.refresher.changed(path, .folder)
        #expect(workspace.refresher.pending.isEmpty)

        let log = "\(path.dropLast(StandardLayout.courseFile.count))\(StandardLayout.logsFolder)/"
        workspace.refresher.changed("\(log)\(workspace.device.uuidString).\(StandardLayout.logExtension)", .folder)
        #expect(workspace.refresher.pending.isEmpty)
        workspace.refresher.changed("\(log)\(UUID().uuidString).\(StandardLayout.logExtension)", .folder)
        #expect(workspace.refresher.pending == .folder)
    }

    // 제안은 main actor 밖에서 쓰고 그 뒤에 경로를 알린다. 알림보다 먼저 온 변경도 이 앱의 쓰기로 걸러야 한다.
    @Test func anOwnWriteAnnouncedAfterItsChangeIsNotReread() async throws {
        let folder = try #require(gist.relativePath(of: courseFile.deletingLastPathComponent().deletingLastPathComponent()))
        let notes = "\(folder)/\(CourseFolder.notes.rawValue)"
        let revision = workspace.notesRevision
        workspace.refresher.changed("\(notes)/a.md", .notes)
        workspace.refresher.wrote(["\(notes)/a.md"])
        try await Task.sleep(for: FolderRefresher.batchDelay + .milliseconds(500))
        #expect(workspace.notesRevision == revision)

        workspace.refresher.changed("\(notes)/b.md", .notes)
        try await Task.sleep(for: FolderRefresher.batchDelay + .milliseconds(500))
        #expect(workspace.notesRevision > revision)
    }

    // 열린 화면은 노트를 main actor에서 읽는다. 아직 iCloud에 있는 노트를 읽게 하면 내려받을 때까지 화면이 멈춘다.
    @Test func aNoteStillInICloudIsRereadOnlyAfterItArrives() throws {
        let note = courseFile.deletingLastPathComponent().deletingLastPathComponent().appending(path: "\(CourseFolder.notes.rawValue)/a.md")
        let path = try #require(gist.relativePath(of: note))
        workspace.refresher.isAway = { $0 == note }
        workspace.refresher.changed(path, .notes, file: note)
        #expect(workspace.refresher.pending.isEmpty)
        #expect(workspace.refresher.awaited == [note: .notes])

        workspace.refresher.checkWaiting()
        #expect(workspace.refresher.pending.isEmpty)

        workspace.refresher.isAway = { _ in false }
        workspace.refresher.checkWaiting()
        #expect(workspace.refresher.pending == .notes)
        #expect(workspace.refresher.awaited.isEmpty)
    }

    // 새 기기에서는 카드 파일이 아직 iCloud에 있다. 그리는 중에 읽으면 내려받을 때까지 앱이 멈춘다.
    @Test func cardsStillInICloudAreLeftOutUntilTheyArrive() async throws {
        let unit = try #require(workspace.run(UnitAdd(course: graphTheory, title: "매칭"))?.made)
        let card = StudyCard(device: UUID(), at: .now, unitId: unit, front: "p", back: "a")
        try CardSave(course: graphTheory, cards: [card], movedFrom: nil)
            .run(ActionContext(gist: gist, device: UUID(), calendar: workspace.calendar))
        let file = try #require(workspace.course(graphTheory)).store.cardsURL(unit: unit)
        let link = AppLink(.card, card.id)

        workspace.refresher.isAway = { $0 == file }
        workspace.reread(.study)
        #expect(workspace.study(of: graphTheory)?.allCards.contains { $0.card.id == card.id } == false)
        #expect(workspace.entry(for: link) == nil)
        #expect(workspace.refresher.awaited == [file: .study])

        let revision = workspace.studyRevision
        workspace.refresher.isAway = { _ in false }
        workspace.refresher.checkWaiting()
        #expect(workspace.refresher.awaited.isEmpty)
        // 밖에서 쓴 카드 파일을 file presenter도 알리면 묶음이 다시 1초를 기다리므로, 정한 시간이 아니라 다시 읽을 때까지 기다린다.
        for _ in 0..<200 where workspace.studyRevision == revision { try await Task.sleep(for: .milliseconds(50)) }
        #expect(workspace.study(of: graphTheory)?.allCards.contains { $0.card.id == card.id } == true)
        #expect(workspace.entry(for: link)?.course == graphTheory)
    }

    @Test func aFileAwaitedForTwoReasonsRereadsBoth() {
        let file = gist.url.appending(path: "a.json")
        workspace.refresher.isAway = { $0 == file }
        #expect(workspace.refresher.readable([file, courseFile], rereading: .study) == [courseFile])
        #expect(workspace.refresher.readable([file], rereading: .notes).isEmpty)
        #expect(workspace.refresher.awaited == [file: [.notes, .study]])
    }

    @Test func outsideChangesAddUpUntilTheBatchIsShown() throws {
        let folder = try #require(gist.relativePath(of: courseFile.deletingLastPathComponent().deletingLastPathComponent()))
        workspace.refresher.changed("\(folder)/\(CourseFolder.notes.rawValue)/a.md", .notes)
        workspace.refresher.changed("\(folder)/\(StandardLayout.metadataFolder)/\(StandardLayout.cardsFolder)/a.json", .study)
        #expect(workspace.refresher.pending == [.notes, .study])
    }
}
