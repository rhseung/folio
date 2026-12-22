import FolioActions
import FolioDomain
import Foundation

extension FolioActions.SearchItems: QueryLines {
    func lines(_ hits: [Hit], _ r: Resolver) throws -> [[String]] {
        let code = try Dictionary(r.courses.map { ($0.id, $0.code) }) { a, _ in a }
        return hits.map { h in ["\(code[h.course] ?? h.course.uuidString)/\(h.id)", h.kind, h.title, h.snippet ?? ""] }
    }

    func say(_ hits: [Hit], _ r: Resolver) throws {
        let tag = try Dictionary(r.courses.map { ($0.id, $0.tag) }) { a, _ in a }
        let found = words.split(separator: " ").map(String.init)
        var t = Table(
            header: [
                String(localized: .searchHeaderCourse), String(localized: .searchHeaderKind), String(localized: .searchHeaderTitle),
                String(localized: .searchHeaderBody),
            ], shrink: [3, 2])
        for h in hits {
            t.rows.append([tag[h.course] ?? "", h.kind.styled(.cyan), h.title.highlighting(found), (h.snippet ?? "").highlighting(found)])
        }
        t.print()
        footer(hits.count)
    }
}
