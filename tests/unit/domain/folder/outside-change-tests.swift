import FolioDomain
import Foundation
import Testing

struct OutsideChangeTests {
    static let course = "2026-3/EC4207 그래프 이론"
    static let credited = "_Credited/영재고 AP/MM1001 미적분학"

    @Test(arguments: [
        ".folio/transcript.json", ".folio/catalog.json", ".folio/settings.json", ".folio",
        ".folio/logs/8E1D8A0C-0000-4000-8000-000000000001.jsonl",
        "\(course)/.folio/course.json", "\(course)/.folio/logs/8E1D8A0C-0000-4000-8000-000000000001.jsonl", "\(course)/.folio",
        "\(credited)/.folio/course.json",
    ])
    func documentsAndStudyRecordsRereadTheFolder(path: String) {
        #expect(OutsideChange(path: path) == .folder)
    }

    // 과목 폴더가 생기거나 없어지거나 이름이 바뀌면 그 위 폴더가 바뀐 것으로 온다.
    @Test(arguments: ["", "2026-3", "_Credited", "_Credited/영재고 AP", course, credited])
    func aChangedFolderAboveTheCoursesRereadsTheFolder(path: String) {
        #expect(OutsideChange(path: path) == .folder)
    }

    @Test(arguments: [
        "\(course)/Notes/05 Matchings.md", "\(course)/Notes/정리/Hall.tex", "\(course)/Notes/assets/figure.png", "\(course)/Notes",
        "\(course)/.folio/widgets/8E1D8A0C-0000-4000-8000-000000000001.html", "\(credited)/Notes/적분.md",
    ])
    func notesAndTheirWidgetsRereadNotes(path: String) {
        #expect(OutsideChange(path: path) == .notes)
    }

    @Test(arguments: [
        "\(course)/.folio/cards/8E1D8A0C-0000-4000-8000-000000000001.json", "\(course)/.folio/cards",
        "\(course)/.folio/drafts/8E1D8A0C-0000-4000-8000-000000000001.json",
    ])
    func cardsAndDraftsRereadStudy(path: String) {
        #expect(OutsideChange(path: path) == .study)
    }

    // 열린 텍스트 편집기가 디스크와 비교하는 형식만 알린다.
    @Test func aTextMaterialRereadsNotesAndOtherMaterialsNothing() {
        #expect(OutsideChange(path: "\(Self.course)/Study/EC4207-Summary.tex") == .notes)
        #expect(OutsideChange(path: "\(Self.course)/Assignments/HW03/solve.py") == .notes)
        #expect(OutsideChange(path: "\(Self.course)/Lectures/05_Matchings.pdf") == [])
        #expect(OutsideChange(path: "\(Self.course)/Study/EC4207-Summary.pdf") == [])
        #expect(OutsideChange(path: "\(Self.course)/Lectures") == [])
    }

    @Test(arguments: [
        ".DS_Store", "\(course)/Notes/.DS_Store", "\(course)/Notes/05 Matchings.md.sb-0080a2ab-KbBWR7",
        "\(course)/.folio/course.json.sb-0080a2ab-cofJ65", "\(course)/.folio/.8E1D8A0C-0000-4000-8000-000000000001.tmp",
        "\(course)/Notes/.05 Matchings.md.icloud", "\(course)/Notes/05 Matchings.md~", "\(course)/Notes/.05 Matchings.md.swp",
        "\(course)/Study/~$Summary.docx", "\(course)/Assignments/HW03/.git/index", "\(course)/Assignments/HW03/node_modules/a/index.js",
        "\(course)/Assignments/HW03/build/main.c",
    ])
    func systemAndTemporaryFilesRereadNothing(path: String) {
        #expect(OutsideChange(path: path) == [])
    }

    // 이 기기가 쓰는 녹음과 받아쓰기, 대화, 이동 기록은 열린 화면이 revision으로 읽지 않는다.
    @Test(arguments: [
        "\(course)/Recordings/11-03.m4a", "\(course)/Recordings/11-03.transcript.json", "\(course)/Ink/05.drawing",
        "\(course)/.folio/chats/8E1D8A0C-0000-4000-8000-000000000001.json", "\(course)/.folio/moves.jsonl",
        "\(course)/.folio/problem-figures/a.svg", ".folio/chats/8E1D8A0C-0000-4000-8000-000000000001.json",
        "2026-3/_Admin/시간표.pdf", "동아리/회의록.md", "README.md",
    ])
    func filesNoOpenScreenRereadsRereadNothing(path: String) {
        #expect(OutsideChange(path: path) == [])
    }

    @Test func aBatchAddsUpWhatItsFilesReread() {
        let batch = ["\(Self.course)/Notes/05 Matchings.md", "\(Self.course)/.folio/cards/a.json", "\(Self.course)/Lectures/05.pdf"]
        #expect(batch.reduce(into: OutsideChange()) { $0.formUnion(OutsideChange(path: $1)) } == [.notes, .study])
    }
}
