import Foundation
import Security

public enum UDaKeychainError: LocalizedError {
    case status(OSStatus)
    case invalidData

    public var errorDescription: String? {
        switch self {
        case .status(let status):
            return "钥匙串操作失败（OSStatus \(status)）"
        case .invalidData:
            return "钥匙串返回的数据无效"
        }
    }
}

/// API Key 只保存在 macOS 钥匙串，按服务商 ID 归档，不写入项目文件、不进入仓库。
public enum UDaKeychain {
    public static let service = "com.udalink.udainkprompt.keys"

    private static func account(for providerID: UUID) -> String {
        "provider-\(providerID.uuidString)"
    }

    public static func setKey(_ key: String, for providerID: UUID) throws {
        let account = account(for: providerID)
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account
        ]
        SecItemDelete(query as CFDictionary)

        guard !key.isEmpty else { return }
        var attributes = query
        attributes[kSecValueData as String] = Data(key.utf8)
        attributes[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlock
        let status = SecItemAdd(attributes as CFDictionary, nil)
        guard status == errSecSuccess else {
            throw UDaKeychainError.status(status)
        }
    }

    public static func key(for providerID: UUID) -> String? {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account(for: providerID),
            kSecReturnData as String: true,
            kSecMatchLimit as String: kSecMatchLimitOne
        ]
        var item: CFTypeRef?
        let status = SecItemCopyMatching(query as CFDictionary, &item)
        guard status == errSecSuccess, let data = item as? Data else { return nil }
        return String(data: data, encoding: .utf8)
    }

    public static func deleteKey(for providerID: UUID) {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account(for: providerID)
        ]
        SecItemDelete(query as CFDictionary)
    }

    public static func hasKey(for providerID: UUID) -> Bool {
        (key(for: providerID)?.isEmpty == false)
    }
}
