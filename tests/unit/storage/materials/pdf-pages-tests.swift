import FolioDomain
import FolioFixtures
import Foundation
import ImageIO
import PDFKit
import Testing
import UniformTypeIdentifiers

@testable import FolioStorage

struct PDFPagesTests {
    func deck() throws -> URL {
        let url = FileManager.default.temporaryDirectory.appending(path: "deck-\(UUID().uuidString).pdf")
        try SampleLecture.write(to: url)
        return url
    }

    @Test func eachPageReadsItsTitleAndText() throws {
        let pdf = try #require(PDFPages.open(try deck()))
        #expect(pdf.pageCount == SampleLecture.titles.count)
        let divider = PDFPages.text(of: try #require(pdf.page(at: 0)), number: 1)
        #expect(divider.title == "Matchings" && divider.words == 0 && divider.page == 1)
        let slide = PDFPages.text(of: try #require(pdf.page(at: 1)), number: 2)
        #expect(slide.title == "Definitions")
        #expect(slide.text.contains("Slide 2, point 1"))

        #expect(slide.words > 20)
        #expect(!slide.text.contains(PageText.figure) && !slide.text.contains("\n\n"))
    }

    @Test func aPagePictureIsAJPEGAtTheReadingEdge() throws {
        let pdf = try #require(PDFPages.open(try deck()))
        let page = try #require(pdf.page(at: 3))
        let jpeg = try #require(PDFPages.jpeg(page))
        let source = try #require(CGImageSourceCreateWithData(jpeg as CFData, nil))
        let props = try #require(CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any])
        #expect(CGImageSourceGetType(source) as String? == UTType.jpeg.identifier)
        let w = try #require(props[kCGImagePropertyPixelWidth] as? Int), h = try #require(props[kCGImagePropertyPixelHeight] as? Int)
        #expect(max(w, h) == ReadingLimit.imageEdge && w > h)
    }

    @Test func notAPDFOpensNothing() throws {
        let url = FileManager.default.temporaryDirectory.appending(path: "not-\(UUID().uuidString).pdf")
        try Data("placeholder".utf8).write(to: url)
        #expect(PDFPages.open(url) == nil)
    }

    // 조정된 읽기가 iCloud의 파일을 받지 못하면 시스템 오류는 원인을 말하지 않는다. 읽기 도구가 그 이유를 Claude에게 돌려준다.
    @Test func aFailedReadOfAFileStillInICloudSaysSo() throws {
        let folder = FileManager.default.temporaryDirectory.appending(path: "away-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        #expect(throws: StorageError.away(folder.lastPathComponent)) { try CoordinatedFile.read(folder) { _ in false } }
        #expect(ErrorReason(StorageError.away("a.pdf")) == .inCloud)
        let missing = folder.appending(path: "none.pdf")
        #expect { try CoordinatedFile.read(missing) { _ in false } } throws: { !($0 is StorageError) }
        #expect(throws: (any Error).self) { try PDFPages.read(missing) }
    }

    @Test func noteImagesAreFoundInsideTheCourseOnly() throws {
        let gist = GISTStore(url: try Fixture.standard.copyToTemp())
        let store = try #require(try gist.courseStores().first { $0.url.lastPathComponent == "EC4207 그래프 이론" })
        let written = try store.addNoteAsset(named: "board.png", data: Data("png".utf8))
        let url = store.newNoteURL(title: "그림", format: .markdown)
        try store.createNote(at: url, text: "")
        let note = NoteFile(url: url, meta: NoteMeta())
        let found = store.noteImageFiles(of: note, body: "![a](\(written)) ![[board.png]] ![x](../../secret.png) ![y](assets/none.png)")
        #expect(found.map(\.written) == [written, "board.png", "../../secret.png", "assets/none.png"])
        #expect(found.map(\.path) == ["Notes/assets/board.png", "Notes/assets/board.png", nil, nil])

        #expect(store.pictureJPEG("Notes/assets/board.png") == nil)
        #expect(store.pictureJPEG("../secret.png") == nil)
    }
}
