import FolioDomain
import FolioStorage
import Foundation

@Query(
    "note images", "노트의 그림과 손필기 사진 읽기: 노트가 넣은 그림, 또는 Notes/assets의 파일",
    discussion:
        "그림은 긴 쪽 \(ReadingLimit.imageEdge)px JPEG로 줄여서 한 번에 \(ReadingLimit.images)장까지 준다. 넘으면 다음에 읽을 from을 알려 준다. "
        + "노트를 빼면 Notes/assets의 그림 목록만 준다.",
    examples: ["folio note images EC4207/09-08 --out ~/Desktop/p", "folio note images EC4207"],
    phrases: ["노트 그림", "손필기 사진", "노트 사진", "필기 사진 보기"],
    cli: .manual(reason: "과목이나 <과목>/<노트> 하나를 받고, 그림을 --out 폴더의 파일로 쓴다"), panel: true)
public struct NoteImages {
    @Arg public var course: Course.ID
    /// 노트 제목 또는 경로. 빼면 Notes/assets의 그림 목록
    public var note: Note.Path?
    /// 이 그림 파일만(노트 옆, Notes/assets, Notes, 과목 폴더 순으로 찾는다)
    public var file: [String]?
    /// 노트의 그림 중 몇 번째부터(1부터)
    public var from: Int?

    public struct Item: Encodable {
        public var index: Int
        public var written: String
        public var path: String?
        public var image: String?
        // 그림을 읽지 못한 이유다(iCloud에서 받지 못함).
        public var problem: String?
    }

    public struct Shown: PictureReading {
        public var note: String?
        public var pictures: [Item]
        public var next: Int?

        public mutating func place(_ placed: [String: String]) {
            for i in pictures.indices { pictures[i].image = pictures[i].image.flatMap { placed[$0] } }
        }
    }

    public func read(_ ctx: ReadContext) throws -> Shown {
        let store = try ctx.store(course)
        let found = try note.map { try ctx.note(course, path: $0) }
        let listed: [NoteImageFile]
        if let file, !file.isEmpty {
            listed = try file.map { try Self.locate($0, in: store, near: found) }
        } else if let found {
            listed = store.noteImageFiles(of: found, body: try store.read(found))
        } else {
            let assets = store.noteAssets().compactMap(store.coursePath(of:)).filter { MaterialFormat(path: $0) == .image }.sorted()
            return Shown(
                note: nil, pictures: assets.enumerated().map { Item(index: $0 + 1, written: $1, path: $1) }, next: nil)
        }

        let start = max(from ?? 1, 1)
        let window = Array(listed.enumerated().dropFirst(start - 1).prefix(ReadingLimit.images))
        var problems: [String: String] = [:]
        let pictures = window.compactMap { i, f -> ReadPicture? in
            guard let path = f.path else { return nil }
            let jpeg: Data?
            do { jpeg = try store.picture(path) } catch {
                problems[path] = ErrorReason(error).text
                return nil
            }
            guard let jpeg else { return nil }
            let name = (path as NSString).lastPathComponent
            return ReadPicture(label: path, file: "\(i + 1) \((name as NSString).deletingPathExtension).jpg", data: jpeg)
        }
        pictures.forEach(ctx.attach)
        let labels = Set(pictures.map(\.label))
        let last = start - 1 + window.count
        return Shown(
            note: note,
            pictures: window.map { i, f in
                Item(
                    index: i + 1, written: f.written, path: f.path, image: f.path.flatMap { labels.contains($0) ? $0 : nil },
                    problem: f.path.flatMap { problems[$0] })
            },
            next: last < listed.count ? last + 1 : nil)
    }

    static func locate(_ written: String, in store: CourseStore, near note: NoteFile?) throws -> NoteImageFile {
        guard MaterialFormat(path: written) == .image else { throw ActionError.input(String(localized: .noteImagesNotImage(written))) }
        let notes = CourseFolder.notes.rawValue
        let candidates =
            (note.flatMap { store.coursePath(of: $0.url.deletingLastPathComponent().appending(path: written)) }.map { [$0] } ?? [])
            + ["\(notes)/\(StandardLayout.noteAssetsFolder)/\(written)", "\(notes)/\(written)", written]
        guard let path = candidates.first(where: { store.contains($0) && FileManager.default.fileExists(atPath: store.fileURL($0).path) })
        else {
            throw ActionError.notFound(String(localized: .noteImagesNotFound(written)))
        }
        return NoteImageFile(written: written, path: path)
    }
}
