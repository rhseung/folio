import Foundation

// 읽기가 돌려주는 그림 하나다. 명령줄은 --out 폴더에 쓰고, MCP와 패널은 이미지 블록으로 준다.
public struct ReadPicture: Sendable {
    public var label: String
    public var file: String
    public var data: Data
    public var mimeType: String

    public init(label: String, file: String, data: Data, mimeType: String = "image/jpeg") {
        (self.label, self.file, self.data, self.mimeType) = (label, file, data, mimeType)
    }
}
