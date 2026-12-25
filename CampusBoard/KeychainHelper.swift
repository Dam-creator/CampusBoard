import Foundation
import Security

struct JWGLAccount: Codable {
    let userNo: String
    var password: String?
    var token: String
    var studentName: String
}

enum KeychainHelper {
    private static var query: [String:Any] {
        [kSecClass as String:kSecClassGenericPassword,
         kSecAttrService as String:"dev.johndan.campusboard.jwgl",
         kSecAttrAccount as String:"current"]
    }

    static func read() -> JWGLAccount? {
        var q = query
        q[kSecReturnData as String] = true
        var item:CFTypeRef?
        guard SecItemCopyMatching(q as CFDictionary,&item) == errSecSuccess, let data = item as? Data else { return nil }
        return try? JSONDecoder().decode(JWGLAccount.self,from:data)
    }

    // Store one coherent record so switching accounts cannot mix credentials.
    static func save(_ account:JWGLAccount) throws {
        let attrs:[String:Any] = [kSecValueData as String:try JSONEncoder().encode(account),
                                kSecAttrAccessible as String:kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly]
        var status = SecItemUpdate(query as CFDictionary,attrs as CFDictionary)
        if status == errSecItemNotFound {
            status = SecItemAdd(query.merging(attrs) { _,new in new } as CFDictionary,nil)
        }
        guard status == errSecSuccess else { throw JWGLError.keychain }
    }

    static func delete() throws {
        let status = SecItemDelete(query as CFDictionary)
        guard status == errSecSuccess || status == errSecItemNotFound else { throw JWGLError.keychain }
    }
}
