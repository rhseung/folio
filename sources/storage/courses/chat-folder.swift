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
