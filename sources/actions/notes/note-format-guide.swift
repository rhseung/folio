import FolioDomain
import Foundation

@Query(
    "note format", "노트 형식 안내: 콜아웃, 링크, 도식, 그림(SVG)과 위젯을 쓰는 법",
    phrases: ["노트 형식", "노트 문법", "콜아웃 쓰는 법", "다크 모드 색"],
    cli: .manual(reason: "안내는 --json에서도 글 그대로 주고, GIST 폴더가 없어도 기본 설정으로 준다"), panel: true)
public struct NoteFormatGuide {
    public func read(_ ctx: ReadContext) throws -> String { NoteWritingGuide.text(for: try? ctx.settings()) }
}
