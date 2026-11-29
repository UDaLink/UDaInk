import Foundation
import Security
import CryptoKit

// MARK: - 密钥与凭据

public enum UDaBackupKeychainError: LocalizedError {
    case status(OSStatus)
    case invalidKey(String)
    case unexpectedData

    public var errorDescription: String? {
        switch self {
        case .status(let status):
            return "钥匙串操作失败（OSStatus \(status)）"
        case .invalidKey(let detail):
            return "恢复密钥无效：\(detail)"
        case .unexpectedData:
            return "钥匙串返回的数据无效。"
        }
    }
}

/// 备份恢复密钥和 WebDAV/SMTP 密码都只保存在 macOS 钥匙串。
public enum UDaBackupKeychain {
    public static let service = "com.udalink.udainkprompt.backup"
    public static let masterKeyAccount = "master-key"
    public static let webDAVPasswordAccount = "webdav-password"
    public static let smtpPasswordAccount = "smtp-password"

    public static func setSecret(_ value: String, account: String) throws {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account
        ]
        SecItemDelete(query as CFDictionary)
        guard !value.isEmpty else { return }
        var attributes = query
        attributes[kSecValueData as String] = Data(value.utf8)
        attributes[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlock
        let status = SecItemAdd(attributes as CFDictionary, nil)
        guard status == errSecSuccess else { throw UDaBackupKeychainError.status(status) }
    }

    public static func secret(account: String) -> String? {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account,
            kSecReturnData as String: true,
            kSecMatchLimit as String: kSecMatchLimitOne
        ]
        var item: CFTypeRef?
        let status = SecItemCopyMatching(query as CFDictionary, &item)
        guard status == errSecSuccess, let data = item as? Data else { return nil }
        return String(data: data, encoding: .utf8)
    }

    public static func hasSecret(account: String) -> Bool {
        secret(account: account)?.isEmpty == false
    }

    public static func deleteSecret(account: String) {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account
        ]
        SecItemDelete(query as CFDictionary)
    }
}

// MARK: - 恢复密钥

/// 全局恢复密钥：32 字节 AES-256，使用 base64url 表示，便于复制和二维码编码。
public enum UDaBackupRecoveryKey {
    public static let prefix = "UDAINK-BACKUP-KEY-"

    public static func makeNew() -> SymmetricKey {
        SymmetricKey(size: .bits256)
    }

    public static func encode(_ key: SymmetricKey) -> String {
        prefix + base64URL(Data(key.withUnsafeBytes { Data($0) }))
    }

    public static func decode(_ text: String) throws -> SymmetricKey {
        var normalized = text.trimmingCharacters(in: .whitespacesAndNewlines)
        if normalized.hasPrefix(prefix) {
            normalized.removeFirst(prefix.count)
        }
        normalized = normalized
            .replacingOccurrences(of: " ", with: "")
            .replacingOccurrences(of: "\n", with: "")
            .replacingOccurrences(of: "\r", with: "")
            .replacingOccurrences(of: "\t", with: "")
        guard let data = dataFromBase64URL(normalized), data.count == 32 else {
            throw UDaBackupKeychainError.invalidKey("应为 32 字节的恢复密钥")
        }
        return SymmetricKey(data: data)
    }

    public static func isPlausible(_ text: String) -> Bool {
        (try? decode(text)) != nil
    }

    private static func base64URL(_ data: Data) -> String {
        data.base64EncodedString()
            .replacingOccurrences(of: "+", with: "-")
            .replacingOccurrences(of: "/", with: "_")
            .replacingOccurrences(of: "=", with: "")
    }

    private static func dataFromBase64URL(_ text: String) -> Data? {
        var base64 = text
            .replacingOccurrences(of: "-", with: "+")
            .replacingOccurrences(of: "_", with: "/")
        let remainder = base64.count % 4
        if remainder != 0 {
            base64 += String(repeating: "=", count: 4 - remainder)
        }
        return Data(base64Encoded: base64)
    }
}

/// 确保恢复密钥存在。首次生成会返回 isNew=true，调用方据此决定是否自动发送邮件。
public enum UDaBackupKeyStore {
    public static func storedKeyString() -> String? {
        UDaBackupKeychain.secret(account: UDaBackupKeychain.masterKeyAccount)
    }

    public static func hasStoredKey() -> Bool {
        guard let string = storedKeyString(), !string.isEmpty else { return false }
        return (try? UDaBackupRecoveryKey.decode(string)) != nil
    }

    public static func loadKey() throws -> SymmetricKey? {
        guard let string = storedKeyString(), !string.isEmpty else { return nil }
        return try UDaBackupRecoveryKey.decode(string)
    }

    public static func ensureKey() throws -> (key: SymmetricKey, keyString: String, isNew: Bool) {
        if let existing = try loadKey() {
            return (existing, UDaBackupRecoveryKey.encode(existing), false)
        }
        let key = UDaBackupRecoveryKey.makeNew()
        let string = UDaBackupRecoveryKey.encode(key)
        try UDaBackupKeychain.setSecret(string, account: UDaBackupKeychain.masterKeyAccount)
        return (key, string, true)
    }

    public static func importKey(_ text: String) throws -> SymmetricKey {
        let key = try UDaBackupRecoveryKey.decode(text)
        try UDaBackupKeychain.setSecret(UDaBackupRecoveryKey.encode(key), account: UDaBackupKeychain.masterKeyAccount)
        return key
    }
}
