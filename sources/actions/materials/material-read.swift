import FolioDomain
import FolioStorage
import Foundation
import PDFKit

@Query(
    "material read",
    "PDF 자료 읽기: 쪽마다 제목과 글, 요청하면 쪽 그림. 먼저 titles로 쪽 제목과 목차를 훑고, 글만으로 모자란 쪽만 images로 본다",
    discussion:
        "한 번에 글은 \(ReadingLimit.pages)쪽(\(ReadingLimit.pageText)자), 제목은 \(ReadingLimit.titles)쪽, 그림은 \(ReadingLimit.images)쪽까지 준다. "
        + "넘으면 잘라서 다음에 읽을 쪽(next)을 알려 준다.",
    examples: [
        "folio material read EC4207/05_Matchings.pdf --titles",
        "folio material read EC4207/05_Matchings.pdf --pages 9-12 --images --out ~/Desktop/p",
    ],
    phrases: ["자료 읽기", "pdf 읽기", "슬라이드 읽기", "렉처 읽기", "몇 쪽 내용", "쪽 그림", "교재 읽기"],
    cli: .manual(reason: "쪽 그림을 --out 폴더의 파일로 쓰고, 다음에 읽을 명령을 알린다"), panel: true)
public struct MaterialRead {
    @Arg public var course: Course.ID
    /// 경로 또는 파일 이름
    @Arg public var material: Material.ID
    /// 읽을 쪽: 9, 9-12, 9-(끝까지). 빼면 처음부터
    public var pages: String?
    /// 글 대신 쪽마다 제목과 낱말 수만, PDF 목차와 함께
    public var titles: Bool?
    /// 쪽 그림도 준다
    public var images: Bool?

    public struct Page: Encodable {
        public var page: Int
        public var title: String?
        public var text: String?
        public var words: Int
        public var figures: Int
        public var image: String?
    }

    public struct Bookmark: Encodable {
        public var title: String
        public var page: Int
        public var depth: Int
    }

    public struct Reading: PictureReading {
        public var path: String
        public var pageCount: Int
        public var first: Int
        public var last: Int
        public var outline: [Bookmark]?
        public var pages: [Page]
        public var next: String?

        public mutating func place(_ placed: [String: String]) {
            for i in pages.indices { pages[i].image = pages[i].image.flatMap { placed[$0] } }
        }
    }

    public func read(_ ctx: ReadContext) throws -> Reading {
        let titles = titles ?? false, images = images ?? false
        guard let m = try ctx.file(course).materials.first(where: { $0.id == material }) else {
            throw ActionError.notFound(String(localized: .errorNotFoundItem(ItemKind.material.noun)))
        }
        guard MaterialFormat(path: m.path) == .pdf else { throw ActionError.input(String(localized: .materialReadNotPdf(m.path))) }
        // 읽지 못한 이유는 패널과 터미널이 같은 문장으로 받도록 여기서 바꾼다. 시스템 오류의 설명에는 파일 경로가 들어 있다.
        let url = try ctx.store(course).fileURL(m.path)
        let opened: PDFDocument?
        do { opened = try PDFPages.read(url) } catch { throw ActionError.notFound(ErrorReason(error).text) }
        guard let pdf = opened else {
            throw ActionError.notFound(String(localized: .materialReadUnreadable(m.path)))
        }

        let count = pdf.pageCount
        guard let asked = ReadingLimit.clamp(try pages.map(Self.range), count: count) else {
            throw ActionError.input(String(localized: .materialReadOutside(m.path, count)))
        }
        let most = images ? ReadingLimit.images : titles ? ReadingLimit.titles : ReadingLimit.pages
        let reach = ReadingLimit.served(asked, most: most)
        let read = reach.map { n in
            pdf.page(at: n - 1).map { PDFPages.text(of: $0, number: n) } ?? PDFPageText(page: n, text: "", words: 0, figures: 0)
        }
        let served = titles ? reach : ReadingLimit.served(asked, most: most, lengths: read.map(\.text.count), budget: ReadingLimit.pageText)
        let kept = read.prefix(served.count)

        let file = (m.path as NSString).lastPathComponent
        let pictures: [ReadPicture] =
            images
            ? kept.compactMap { p in
                pdf.page(at: p.page - 1).flatMap { PDFPages.jpeg($0) }.map {
                    ReadPicture(label: "\(file) p.\(p.page)", file: "\(file) p\(p.page).jpg", data: $0)
                }
            } : []
        pictures.forEach(ctx.attach)
        let labels = Set(pictures.map(\.label))
        return Reading(
            path: m.path, pageCount: count, first: served.lowerBound, last: served.upperBound,
            outline: titles ? PDFPages.outline(pdf).map { Bookmark(title: $0.title, page: $0.page, depth: $0.depth) } : nil,
            pages: kept.map { p in
                let label = "\(file) p.\(p.page)"
                return Page(
                    page: p.page, title: p.title, text: titles ? nil : p.text, words: p.words, figures: p.figures,
                    image: labels.contains(label) ? label : nil)
            },
            next: ReadingLimit.next(after: served, asked: asked, most: most).map(Self.written))
    }

    public static func range(_ written: String) throws -> ClosedRange<Int> {
        guard let m = written.trimmingCharacters(in: .whitespaces).wholeMatch(of: /(\d{1,6})(?:(-)(\d{1,6})?)?/), let first = Int(m.1)
        else {
            throw ActionError.input(String(localized: .materialReadPagesFormat(written)))
        }
        let last = m.3.flatMap { Int($0) } ?? (m.2 == nil ? first : Int.max)
        guard first >= 1, first <= last else { throw ActionError.input(String(localized: .materialReadPagesFormat(written))) }
        return first...last
    }

    public static func written(_ range: ClosedRange<Int>) -> String {
        range.count == 1 ? "\(range.lowerBound)" : "\(range.lowerBound)-\(range.upperBound)"
    }
}
