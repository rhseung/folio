import Foundation
import Security

// 사용량과 금액을 읽는 관리자 키(`sk-ant-admin…`)다. Claude를 부르는 키(`APIKeyStore`)와 따로 둔다. 관리자 키는 Claude를 부를 수
// 없고, 일반 키는 사용량을 읽을 수 없다.
public enum AdminKeyStore {
    static var query: [String: Any] {
        [
            kSecClass as String: kSecClassGenericPassword, kSecAttrService as String: APIKeyStore.service,
            kSecAttrAccount as String: "admin-key",  // strings: data, keychain account
            kSecAttrSynchronizable as String: true,
        ]
    }

    public static func read() -> String? {
        var q = query
        q[kSecReturnData as String] = true
        var item: CFTypeRef?
        guard SecItemCopyMatching(q as CFDictionary, &item) == errSecSuccess, let data = item as? Data else { return nil }
        return String(bytes: data, encoding: .utf8)
    }

    // 빈 글자를 넣으면 지운다.
    public static func save(_ key: String) throws {
        SecItemDelete(query as CFDictionary)
        guard !key.isEmpty else { return }
        var q = query
        q[kSecValueData as String] = Data(key.utf8)
        let status = SecItemAdd(q as CFDictionary, nil)
        guard status == errSecSuccess else { throw NSError(domain: NSOSStatusErrorDomain, code: Int(status)) }
    }

    // 관리자 키는 Claude를 부르지 못한다. API 키 칸에 넣은 것을 알아보는 데 쓴다.
    public static func isAdminKey(_ key: String) -> Bool { key.hasPrefix("sk-ant-admin") }  // strings: data, key prefix
}
