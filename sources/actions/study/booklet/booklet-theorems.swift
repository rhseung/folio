import FolioCore
import FolioDomain
import FolioStorage
import Foundation

@Action(
    "booklet theorems", "정리 노트의 정리류 블록을 증명 문제 묶음으로 맞추기",
    discussion:
        "노트의 정리, 명제, 따름정리, 보조정리 블록이 문제이고 그 뒤의 증명 블록이 그 풀이다. 정리와 증명 사이에 그림이나 설명이 있어도 잇고, 다른 콜아웃이나 제목이 먼저 나오면 잇지 않는다. 묶음은 노트마다 하나이고 노트를 고친 뒤 다시 부르면 블록을 따라간다. booklet make가 증명 문제집을 만들 때 함께 맞추므로, 문제집을 만들기 전에 정리 문제의 풀이나 영어 글(problem english)을 넣거나 그림을 그릴 때만 따로 부른다. 묶음의 이름은 노트의 제목이고, 문제집에는 노트의 영어 제목(booklet title)으로 찍힌다.",
    done: "노트 '{note}'의 정리를 증명 문제로 맞췄습니다",
    examples: [#"folio booklet theorems "EC4207/매칭 정리""#], phrases: ["정리를 문제로", "증명 문제 만들기", "정리 블록 문제"], panel: true)
public struct BookletTheorems {
    @Arg var course: Course.ID
    /// 정리 노트
    @Arg var note: Note.ID

    public func run(_ ctx: ActionContext) throws {
        let file = try ctx.file(course)
        let entry = file.notes[try index(note, in: file.notes, .valueNote)]
        let theorems = try BookletDraft.theorems(of: entry, store: try ctx.store(course), settings: try ctx.settings())
        try ctx.edit(course) { f in f.syncTheorems(theorems, of: note, by: ctx.device, at: ctx.now) }
        if let set = try ctx.file(course).theoremSet(of: note) { ctx.made(set.id) }
    }
}
