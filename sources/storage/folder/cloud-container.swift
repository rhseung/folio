import FolioDomain
import Foundation

public enum CloudContainer {
    public static let identifier = "iCloud.com.rhseung.folio"
    static let documentsFolder = "Documents"

    // iCloud 권한으로 서명한 앱은 시스템에 물어야 컨테이너가 만들어지고, iOS에서는 물어야 그 폴더에 닿을 수 있다. 권한 없이
    // 빌드한 Mac 앱과 CLI는 nil을 받으므로, 권한 있는 앱이 이미 만든 폴더를 경로로 찾는다.
    public static func documents() -> URL? {
        if let root = FileManager.default.url(forUbiquityContainerIdentifier: identifier) {
            return root.appending(path: documentsFolder, directoryHint: .isDirectory)
        }
        #if os(macOS)
        let known = knownDocuments(home: FileManager.default.homeDirectoryForCurrentUser)
        var isFolder: ObjCBool = false
        if FileManager.default.fileExists(atPath: known.path(percentEncoded: false), isDirectory: &isFolder), isFolder.boolValue {
            return known
        }
        #endif
        return nil
    }

    public static func knownDocuments(home: URL) -> URL {
        home.appending(path: "Library/Mobile Documents", directoryHint: .isDirectory)
            .appending(path: identifier.replacingOccurrences(of: ".", with: "~"), directoryHint: .isDirectory)
            .appending(path: documentsFolder, directoryHint: .isDirectory)
    }

    // 새 기기에서는 컨테이너가 먼저 생기고 파일 목록이 뒤에 내려온다. 빈 컨테이너를 GIST 폴더로 열면 설정 파일을 새로 쓰게 되고,
    // 다른 기기의 파일이 내려올 때 충돌한다.
    public static func holdsGIST(_ documents: URL) -> Bool {
        let file = documents.appending(path: StandardLayout.metadataFolder).appending(path: StandardLayout.transcriptFile)
        return FileManager.default.fileExists(atPath: file.path(percentEncoded: false)) || FolderProbe.placeholder(of: file) != nil
    }

    public static func contains(_ url: URL) -> Bool {
        url.standardizedFileURL.pathComponents.contains(identifier.replacingOccurrences(of: ".", with: "~"))
    }
}
