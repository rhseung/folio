import FolioDomain
import FolioMarkdown
import Foundation
import Testing

// FolioMarkdown과 FolioDomain은 서로를 보지 못하므로, 두 모듈이 공유하는 이름은 둘 다 보이는 여기서 검사한다.
struct AppLinkWikiTests {
    @Test func everyObjectLinkOpensAsAnAppLink() throws {
        let id = UUID()
        for kind in WikiLink.objectKinds.sorted() {
            let html = HTMLRenderer.render(markdown: "[[\(kind):\(id.uuidString)#page=2|글]]")
            let href = try #require(html.firstMatch(of: /href="([^"]+)"/)).1
            let link = try #require(AppLink(string: String(href)), "\(kind): \(href)")
            #expect(link.kind.rawValue == kind && link.id == id)
            #expect(AppLink.Kind(rawValue: kind) != nil)
        }
    }

    @Test func noteImagesAreMaterialImages() {
        #expect(NoteImages.extensions == MaterialFormat.imageExtensions)
    }

    @Test func everyKindWithAnIDIsAnObjectLink() {
        // 노트의 카드 칸과 문제집은 항목이 아니라 노트 하나에 딸린 보기라서 `[[종류:ID]]`로 쓰지 않는다.
        let leftOut: Set<AppLink.Kind> = [.noteCards, .booklet]
        let withID = Set(AppLink.Kind.allCases.filter { !$0.isPlace })
        #expect(Set(WikiLink.objectKinds) == Set(withID.subtracting(leftOut).map(\.rawValue)))
        #expect(leftOut.isSubset(of: withID))
        #expect(Set(ItemKind.allCases.compactMap(\.link).map(\.rawValue)) == WikiLink.objectKinds)
    }

    @Test func anAddressBetweenBracketsOpensAsItself() throws {
        let id = UUID()
        let links =
            AppLink.Kind.allCases.map { $0.isPlace ? AppLink.place($0) : AppLink($0, id) }
            + [
                AppLink(.material, id, anchor: .page(2)), AppLink(.note, id, anchor: .block("c1")),
                AppLink(.note, id, anchor: .heading("매칭 정리")),
                AppLink(.recording, id, anchor: .time(750)), .course(id, page: .units), .settings(.claude),
            ]
        for link in links {
            let html = HTMLRenderer.render(markdown: "[[\(link.string)]]")
            let href = try #require(html.firstMatch(of: /class="wikilink" href="([^"]+)"/)).1
            #expect(AppLink(string: String(href)) == link, "\(link.string): \(href)")
        }
    }

    @Test func aPageLinkKeepsItsPage() throws {
        let id = UUID()
        let html = HTMLRenderer.render(markdown: "[[material:\(id.uuidString)#page=12]]")
        let href = try #require(html.firstMatch(of: /href="([^"]+)"/)).1
        #expect(AppLink(string: String(href)) == AppLink(.material, id, anchor: .page(12)))
    }
}
