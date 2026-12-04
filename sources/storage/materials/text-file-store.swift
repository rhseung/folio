import FolioCore
import FolioDomain
import Foundation

extension CourseStore {
    public func readText(_ coursePath: String) throws -> String {
        guard let text = String(data: try CoordinatedFile.read(fileURL(coursePath)), encoding: .utf8) else {
            throw StorageError.notUTF8(coursePath)
        }
        return text
    }

    public func writeText(_ coursePath: String, text: String) throws {
        try CoordinatedFile.write(Data(text.utf8), to: fileURL(coursePath))
    }

    public func createText(_ coursePath: String, text: String) throws {
        try CoordinatedFile.create(Data(text.utf8), at: fileURL(coursePath))
    }

    public func codeProject(containing folder: String) -> String? {
        let parts = folder.split(separator: "/").map(String.init)
        for n in parts.indices {
            let path = parts[...n].joined(separator: "/")
            guard let names = try? FileManager.default.contentsOfDirectory(atPath: fileURL(path).path) else { return nil }
            if IndexRules.isCodeProject(childNames: names) { return path }
        }
        return nil
    }

    public func replaceFile(_ coursePath: String, with source: URL, keepOld: Bool = false) throws {
        let data = try Data(contentsOf: source)
        if keepOld, FileManager.default.fileExists(atPath: fileURL(coursePath).path) { try CoordinatedFile.trash(fileURL(coursePath)) }
        try CoordinatedFile.write(data, to: fileURL(coursePath))
    }

    public func hash(_ coursePath: String) throws -> String? {
        try FileHash.sha256(of: fileURL(coursePath))
    }

    // 빌드가 전에 쓴 PDF(`made`는 그때의 해시)가 아직 그대로인지 본다. iCloud가 내려 둔 파일은 해시를 읽지 못한다.
    // 읽으면 내려받을 때까지 멈추기 때문이다. 해시 대신 추적이 마지막으로 기록한 해시와 크기를 지금 크기와 견준다.
    // 내려 둔 파일도 크기는 원래 크기로 알린다. 이것이 없으면 내려 둔 PDF마다 남의 파일로 보고 `--overwrite` 없이는 다시 만들지 않는다.
    public func isBuilt(_ coursePath: String, as made: String?, in file: CourseFile) throws -> Bool {
        let url = fileURL(coursePath)
        guard FileManager.default.fileExists(atPath: url.path(percentEncoded: false)) else { return false }
        let size = try url.resourceValues(forKeys: [.fileSizeKey]).fileSize.map(Int64.init)
        return Self.isBuilt(
            made: made, hash: try hash(coursePath), size: size, tracked: file.materials.first { $0.path == coursePath })
    }

    static func isBuilt(made: String?, hash: String?, size: Int64?, tracked: Material?) -> Bool {
        guard let made else { return false }
        if let hash { return hash == made }
        guard let tracked, size != nil else { return false }
        return tracked.hash == made && tracked.size == size
    }

    // `refreshMaterials`는 크기가 바뀐 파일만 다시 해시하므로, 길이가 같은 편집은 옛 해시를 남긴다.
    public func rehash(_ material: UUID, in file: inout CourseFile, device: DeviceID, now: Date) throws {
        guard let i = file.materials.firstIndex(where: { $0.id == material }) else { return }
        let url = fileURL(file.materials[i].path)
        let size = Int64(try url.resourceValues(forKeys: [.fileSizeKey]).fileSize ?? 0)
        let hash = try FileHash.sha256(of: url)
        guard file.materials[i].size != size || file.materials[i].hash != hash else { return }
        file.materials[i].size = size
        file.materials[i].hash = hash
        file.materials[i].touch(by: device, at: now)
    }
}
