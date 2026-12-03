import FolioDomain
import Foundation

// 대화 파일이 든 폴더다. 과목의 `.folio/chats`와 GIST 폴더의 `.folio/chats`(과목 밖 대화)가 같은 꼴이다.
public struct ChatFolder: Sendable {
    public let url: URL

    public func chats() throws -> [StoredDocument<Chat>] {
        guard FileManager.default.fileExists(atPath: url.path) else { return [] }
        return try FileManager.default.contentsOfDirectory(at: url, includingPropertiesForKeys: nil)
            .filter { $0.pathExtension == "json" }
            .map { try StoredDocument<Chat>.read(from: $0) }
            .sorted { $0.model.updatedAt > $1.model.updatedAt }
    }

    // 패널이 쓰는 읽기다. 조정된 읽기는 iCloud 자리표시자를 다 내려받을 때까지 돌아오지 않아서, 파일 하나에 1초쯤 걸렸다.
    // 그래서 이 기기에 있는 대화만 읽고, 없는 대화는 내려받기만 청한 뒤 그 수를 돌려준다. 읽지 못하는 파일 하나가 나머지
    // 대화를 가리지 않도록 파일마다 따로 읽는다.
    public func available() -> (chats: [StoredDocument<Chat>], away: Int) {
        let files = files()
        let here = files.filter { !FolderProbe.isAway($0) }
        let chats = here.compactMap { try? StoredDocument<Chat>.read(from: $0) }.sorted { $0.model.updatedAt > $1.model.updatedAt }
        return (chats, files.count - here.count)
    }

    public func away() -> Int { files().count { !FolderProbe.isDownloaded($0) } }

    private func files() -> [URL] {
        ((try? FileManager.default.contentsOfDirectory(at: url, includingPropertiesForKeys: nil)) ?? []).filter {
            $0.pathExtension == "json"
        }
    }

    public func save(_ chat: StoredDocument<Chat>) throws {
        try chat.write(to: file(of: chat))
    }

    // 지운 대화는 휴지통으로 간다.
    public func remove(_ chat: StoredDocument<Chat>) throws {
        let file = file(of: chat)
        guard FileManager.default.fileExists(atPath: file.path) else { return }
        try CoordinatedFile.trash(file)
    }

    private func file(of chat: StoredDocument<Chat>) -> URL { url.appending(path: "\(chat.model.id.uuidString).json") }
}

extension GISTStore {
    public var chatFolder: ChatFolder { ChatFolder(url: metadataURL.appending(path: StandardLayout.chatsFolder)) }
}
