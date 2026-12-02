import FolioCore
import FolioDomain
import FolioStorage
import Foundation

@Query(
    "booklet show", "정리 노트의 문제집에 넣을 수 있는 문제와 재료, 이미 만든 문제집의 채점 진행",
    discussion:
        "목록은 그 노트 범위(노트에 이은 단원과 그 하위 단원)의 문제 가운데 그 종류의 문제다. 종류를 적지 않은 문제는 글에 증명하라는 말이 있는 서술형만 증명으로 보고, problem kind로 옮긴다. 증명 문제집의 맨 앞은 노트의 정리류 블록이고, 문제집에는 영어로 옮긴 이름과 글로 찍힌다. 아직 옮기지 않은 정리는 표시하고(--json의 needsEnglish), problem english로 옮긴 글을 넣는다. 문제집에 찍는 노트의 영어 제목도 보인다(--json의 englishTitle). 없으면 booklet title로 넣는다. 목록의 노트 제목과 정리 이름은 노트에 쓴 그대로다. 진행은 문제집의 문제 가운데 이 문제집으로 채점받은 문제 수이고, 시험의 공부 기간이 시작한 뒤의 채점만 센다.",
    examples: [#"folio booklet show "EC4207/매칭 정리" proof"#, #"folio booklet show "EC4207/매칭 정리" solve --json"#],
    phrases: ["문제집 보기", "문제집에 들어갈 문제", "문제집 진행", "증명 문제 목록"], panel: true)
public struct BookletShow {
    @Arg public var course: Course.ID
    /// 정리 노트
    @Arg public var note: Note.ID
    /// 종류: proof(증명), solve(문제풀이)
    @Arg public var kind: ProblemKind

    public struct Source: Encodable {
        public var source: String
        public var sets: [String]
        public var count: Int
        public var isDefault: Bool
    }

    public struct Row: Encodable {
        public var id: UUID
        public var source: String
        public var set: String
        public var number: String
        // 재료를 고르지 않고 만들면 들어가는 문제다.
        public var isDefault: Bool
        // 이미 만든 문제집에 든 문제다.
        public var inBooklet: Bool
        // 아직 영어로 옮기지 않은 노트의 정리다. 이 문제를 넣은 문제집은 만들지 않는다.
        public var needsEnglish: Bool
    }

    public struct Made: Encodable {
        public var id: UUID
        public var problems: Int
        public var graded: Int
        public var file: String?
        public var solutions: String?
    }

    public struct Summary: Encodable {
        public var note: String
        // 문제집 PDF에 노트의 제목 대신 찍는 영어 제목이다. 아직 옮기지 않았으면 없다.
        public var englishTitle: String?
        public var kind: String
        public var sources: [Source]
        public var problems: [Row]
        public var booklet: Made?
    }

    public func read(_ ctx: ReadContext) throws -> Summary {
        let study = try ctx.study(course)
        let entry = study.file.notes[try index(note, in: study.file.notes, .valueNote)]
        let synced = BookletDraft.file(
            study.file, note: note, store: try ctx.store(course), settings: try ctx.settings(), device: entry.updatedBy, now: ctx.now)
        // 채점 기록은 문제의 ID로 이어지므로, 정리 묶음을 맞춘 문서로 다시 세어도 기록은 그대로다.
        let drafted = try ctx.study(course, file: synced)
        let pick = BookletPick(note: note, kind: kind)
        let made = study.file.booklet(note: note, kind: kind).flatMap { $0.isMade ? $0 : nil }
        let kept = Set(made?.problems ?? [])
        let path = { (id: UUID?) in id.flatMap { id in study.file.materials.first { $0.id == id }?.path } }
        return Summary(
            note: entry.title, englishTitle: entry.currentEnglishTitle, kind: kind.rawValue,
            sources: pick.sourceRows(in: drafted).map {
                Source(source: $0.source.rawValue, sets: $0.sets, count: $0.count, isDefault: $0.source.isDefault)
            },
            problems: pick.candidates(in: drafted).map {
                Row(
                    id: $0.id, source: $0.source.rawValue, set: $0.set, number: $0.path.joined(separator: " › "), isDefault: $0.picked,
                    inBooklet: kept.contains($0.id), needsEnglish: $0.needsEnglish)
            },
            booklet: made.map { b in
                let progress = study.progress(of: b, since: study.gradeStart(of: b))
                return Made(
                    id: b.id, problems: progress.total, graded: progress.done, file: path(b.materialId),
                    solutions: path(b.solutionMaterialId))
            })
    }
}
