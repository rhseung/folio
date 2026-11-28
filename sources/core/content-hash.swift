import CryptoKit
import Foundation

public enum ContentHash {
    public static func of(_ text: String) -> String {
        SHA256.hash(data: Data(text.utf8)).map { String(format: "%02x", $0) }.joined()
    }

    // 글에서 정해지는 ID다. 같은 글은 어느 기기에서나 같은 ID가 되어, 두 기기가 따로 만든 항목이 하나로 합쳐진다.
    // 판과 변형 자리는 RFC 9562의 8판(쓰는 쪽이 정한 값)으로 채워 무작위 UUID와 구분한다.
    public static func uuid(of text: String) -> UUID {
        var b = Array(SHA256.hash(data: Data(text.utf8)).prefix(16))
        b[6] = (b[6] & 0x0F) | 0x80
        b[8] = (b[8] & 0x3F) | 0x80
        return UUID(uuid: (b[0], b[1], b[2], b[3], b[4], b[5], b[6], b[7], b[8], b[9], b[10], b[11], b[12], b[13], b[14], b[15]))
    }
}
