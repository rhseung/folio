import FolioDomain
import Foundation

@Query(
    "search", "모든 과목의 노트, 자료와 PDF 본문, 과제, 회차, 단원, 퀴즈 카드 검색",
    discussion: "모든 낱말이 제목이나 본문에 있는 항목을 찾는다. 제목에 맞은 항목이 먼저 나온다. 색인은 이 기기의 캐시이고, 검색할 때마다 바뀐 과목만 다시 읽는다.",
    examples: ["folio search 행렬식", "folio search 매칭 --course EC4207 --kind note"],
    phrases: ["어디", "찾아", "찾기", "어디 있지", "검색", "내용 찾기"],
    cli: .manual(reason: "낱말을 여러 인자로 받고, 터미널에는 색인을 다시 읽는 진행을 보인다"), panel: true)
public struct SearchItems: LocalIndexRead {
    /// 찾을 낱말. 띄어 쓴 낱말이 모두 있는 항목을 찾는다
    @Arg public var words: String
    /// 이 과목들에서만
    public var course: [Course.ID]?
    /// 이 학기에서만
    public var semester: Semester.ID?
    /// 이 종류만
    public var kind: [SearchKind]?
    /// 최대 개수. 빼면 60
    public var limit: Int?

    public struct Hit: Encodable {
        public var kind: String
        public var course: UUID
        public var id: UUID
        public var title: String
        public var snippet: String?
    }

    public func read(_ ctx: ReadContext) throws -> [Hit] {
        guard let searches = ctx.base.searches else { throw ActionError.rule(String(localized: .errorSearchUnavailable)) }
        var courses = course.flatMap { $0.isEmpty ? nil : Set($0) }
        if let semester {
            let inSemester = try Set(ctx.courses().filter { $0.file.course.semesterId == semester }.map(\.id))
            courses = courses.map { $0.intersection(inSemester) } ?? inSemester
        }
        let kinds = kind.flatMap { $0.isEmpty ? nil : Set($0) }
        let hits = try searches(SearchRequest(words: words, kinds: kinds, courses: courses, limit: limit ?? 60))
        return hits.map {
            Hit(kind: $0.item.kind.rawValue, course: $0.item.courseId, id: $0.item.id, title: $0.item.title, snippet: $0.snippet)
        }
    }
}
