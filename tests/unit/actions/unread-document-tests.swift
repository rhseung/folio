import FolioActions
import FolioCore
import FolioDomain
import FolioFixtures
import FolioStorage
import Foundation
import Testing

// 앱이 읽지 못한 공유 문서는 화면에 실제 값이 보이지 않았다. 화면에서 온 값으로 그 문서를 쓰면 보지 못한 값을 덮어쓴다.
struct UnreadDocumentTests {
    let gist: GISTStore
    let course: UUID

    init() throws {
        gist = GISTStore(url: try Fixture.standard.copyToTemp())
        course = try #require(try gist.courseStores().first).load().model.course.id
        try gist.save(StoredDocument(new: Settings(classMinutes: 50)))
        try gist.save(StoredDocument(new: Catalog(codes: [CourseCode(device: UUID(), at: .now, prefix: "EC")])))
    }

    func context(unread: Set<String>) -> ActionContext {
        let ctx = ActionContext(gist: gist, device: UUID())
        ctx.unread = unread
        return ctx
    }

    // 설정 화면과 사이드바 순서, 배치 저장은 설정 전체를 보낸다. 읽지 못한 동안의 화면 값은 기본값이다.
    @Test func settingsShownAsDefaultsDoNotReplaceTheFile() throws {
        #expect(throws: ActionError.self) {
            try SettingsSet(settings: Settings()).run(context(unread: [StandardLayout.settingsFile]))
        }
        #expect(try gist.loadSettings().model.classMinutes == 50)

        try SettingsSet(settings: Settings()).run(context(unread: []))
        #expect(try gist.loadSettings().model.classMinutes == Settings().classMinutes)
    }

    @Test func aTranscriptOrCatalogThatWasNotReadIsNotWritten() throws {
        let transcript = try gist.loadTranscript().model
        #expect(throws: ActionError.self) {
            try TranscriptTarget(gpa: 3.5).run(context(unread: [StandardLayout.transcriptFile]))
        }
        #expect(try gist.loadTranscript().model == transcript)

        #expect(throws: ActionError.self) {
            try CatalogSet(catalog: Catalog()).run(context(unread: [StandardLayout.catalogFile]))
        }
        #expect(try gist.loadCatalog().model.codes.map(\.prefix) == ["EC"])
    }

    @Test func otherDocumentsAreStillWritten() throws {
        let ctx = context(unread: [StandardLayout.settingsFile, StandardLayout.catalogFile])
        try TranscriptTarget(gpa: 3.5).run(ctx)
        try ExamAdd(course: course, title: "중간고사").run(ctx)
        #expect(try gist.loadTranscript().model.targetGPA == 3.5)
        #expect(try ctx.file(course).exams.contains { $0.title == "중간고사" })
    }

    @Test func anActionThatChangesNothingIsNotRefused() throws {
        let settings = try gist.loadSettings().model
        try SettingsSet(settings: settings).run(context(unread: [StandardLayout.settingsFile]))
    }
}
