import FolioAI
import FolioDomain
import FolioMarkdown
import Foundation

// 카드의 이의 제기가 Claude 패널에 넘기는 요청이다. 카드, 카드를 이은 노트의 절, 카드의 출처 쪽을 맥락에 싣고 카드가 맞는지 묻는다.
// 고친 카드는 패널이 제안으로 받고, 승인하면 적용된다.
@MainActor
struct CardDispute {
    let workspace: Workspace
    let courseId: UUID
    let card: StudyCard

    var ask: ContextAsk? {
        guard let course = workspace.course(courseId) else { return nil }
        let file = course.file
        let note = card.noteId.flatMap { id in file.notes.first { $0.id == id } }
        let material = card.materialId.flatMap { id in file.materials.first { $0.id == id } }
        var items = [
            ContextBuilder.card(card, unit: file.units.first { $0.id == card.unitId }?.title, note: note?.title, source: material?.path)
        ]
        if let note, let item = noteItem(note, in: course) { items.append(item) }
        if let material, let page = card.page, let read = course.store.contextPage(ofMaterial: material.path, page: page) {
            let name = "\((material.path as NSString).lastPathComponent) p\(page).jpg"  // strings: data, the picture's file name
            let image = read.image.map { ContextItem.Image(name: name, data: $0) }
            items.append(ContextBuilder.materialPage(id: material.id, path: material.path, page: page, text: read.text, image: image))
        }
        return ContextAsk(items: items, question: String(localized: .cardsDisputeRequest))
    }

    // 절에 이은 카드는 그 절만 싣는다. 절을 찾지 못하면(제목을 고쳤다) 노트 전체다.
    private func noteItem(_ entry: NoteEntry, in course: LoadedCourse) -> ContextItem? {
        guard let note = try? course.store.note(id: entry.id), note.format == .markdown, let text = try? course.store.read(note)
        else { return nil }
        let path = course.store.notePath(of: note.url)
        let parsed = ParsedNote(text)
        if let section = card.noteSection, let body = parsed.section(heading: section, block: nil) {
            return ContextBuilder.noteSection(id: entry.id, title: note.title, path: path, section: section, body: body)
        }
        return ContextBuilder.note(id: entry.id, title: note.title, path: path, body: Frontmatter.split(text).body, open: false)
    }
}
