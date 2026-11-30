import FolioCore
import FolioDomain
import FolioMarkdown
import FolioStorage
import Foundation

// 문제집을 만들기 전에 보는 과목 문서다(#577). 노트의 정리류 블록은 문제집을 만들 때에야 묶음으로 쓰지만, 만들기의 목록은 그 전에
// 그 문제를 보여야 한다. 앱의 목록, `booklet show`, `booklet make`가 같은 문제를 보도록 노트를 읽는 곳을 하나로 둔다.
public enum BookletDraft {
    // 노트의 정리류 블록을 증명 문제로 읽는다. 블록의 글은 마크다운이라 문제의 글과 같은 LaTeX 본문으로 옮긴다. `.tex` 노트에는
    // 콜아웃이 없다. 읽지 못한 노트(iCloud에서 아직 내려받지 않았다)는 정리가 없는 노트가 아니므로 던진다. 빈 목록을 주면
    // `syncTheorems`가 그 노트의 정리 묶음을 지워, Claude가 써 둔 풀이와 사용자가 고친 칸 크기가 함께 사라진다.
    public static func theorems(of note: NoteEntry, store: CourseStore, settings: Settings) throws -> [NoteTheorem] {
        guard NoteFormat(path: note.path) == .markdown else { return [] }
        let file = NoteFile(url: store.fileURL(note.path), meta: NoteMeta(id: note.id))
        let text = try store.read(file)
        let syntax: MathFence.Syntax = note.math == .asciimath ? .asciimath : .latex
        // 바꾸지 못한 AsciiMath 수식은 쓴 글자 그대로 둔다. 빼 버리면 문제의 뜻이 달라진다.
        // 진술은 줄 끝을 지킨다. 노트는 `(a) …`, `(b) …`를 목록 표시 없이 줄만 바꿔 쓰고 화면도 줄마다 나눠 그리는데, 이으면
        // 문제집에서 항목이 한 문단으로 붙는다.
        let tex = { (body: String) in
            MarkdownTeX.body(body, syntax: syntax, keepsLineEnds: true) {
                NoteFigureFinish.tex(asciimath: $0) ?? "\\text{\(MarkdownTeX.escaped($0))}"
            }
        }
        // 증명의 그림은 풀이집에 찍으므로 자리를 남긴다(`NoteProofFigure`). 진술은 문제로 찍는 글이라 그림을 두지 않는다.
        let proof = { (body: String) in
            MarkdownTeX.body(
                body, syntax: syntax, asciimath: { NoteFigureFinish.tex(asciimath: $0) ?? "\\text{\(MarkdownTeX.escaped($0))}" },
                figure: NoteProofFigure.mark)
        }
        return NoteTheoremBlock.all(in: text, callouts: CalloutTable(settings)).map { block in
            NoteTheorem(name: block.name, statement: tex(block.body), proof: block.proof.map(proof))
        }
    }

    // 노트의 정리 묶음을 지금의 블록에 맞춘 문서다. 쓰지는 않는다. 노트를 읽지 못하면 지금 문서의 묶음을 그대로 보인다.
    public static func file(
        _ file: CourseFile, note: UUID, store: CourseStore, settings: Settings, device: DeviceID, now: Date
    ) -> CourseFile {
        guard let entry = file.notes.first(where: { $0.id == note }),
            let theorems = try? theorems(of: entry, store: store, settings: settings)
        else { return file }
        var synced = file
        synced.syncTheorems(theorems, of: note, by: device, at: now)
        return synced
    }
}
