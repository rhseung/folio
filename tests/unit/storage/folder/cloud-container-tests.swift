import FolioDomain
import FolioFixtures
import FolioStorage
import Foundation
import Testing

struct CloudContainerTests {
    @Test func theKnownFolderIsTheContainersDocumentsUnderMobileDocuments() {
        let known = CloudContainer.knownDocuments(home: URL(filePath: "/Users/someone", directoryHint: .isDirectory))
        #expect(known.path(percentEncoded: false) == "/Users/someone/Library/Mobile Documents/iCloud~com~rhseung~folio/Documents/")
        #expect(CloudContainer.contains(known.appending(path: "2026-3")))
        #expect(!CloudContainer.contains(URL(filePath: "/Users/someone/Library/Mobile Documents/com~apple~CloudDocs/Me/GIST")))
    }

    @Test func anEmptyContainerDoesNotHoldAGISTFolder() throws {
        let url = FileManager.default.temporaryDirectory.appending(path: "folio-container-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        #expect(!CloudContainer.holdsGIST(url))
        // 메타 폴더만 먼저 내려온 때에 열면 빈 학기 목록을 읽는다.
        try FileManager.default.createDirectory(at: url.appending(path: StandardLayout.metadataFolder), withIntermediateDirectories: true)
        #expect(!CloudContainer.holdsGIST(url))
    }

    @Test func aContainerHoldsAGISTFolderOnceTheTranscriptIsListedEvenBeforeItDownloads() throws {
        let url = try Fixture.standard.copyToTemp()
        #expect(CloudContainer.holdsGIST(url))
        let metadata = url.appending(path: StandardLayout.metadataFolder)
        try FileManager.default.moveItem(
            at: metadata.appending(path: StandardLayout.transcriptFile),
            to: metadata.appending(path: ".\(StandardLayout.transcriptFile).icloud"))
        #expect(CloudContainer.holdsGIST(url))
    }
}
