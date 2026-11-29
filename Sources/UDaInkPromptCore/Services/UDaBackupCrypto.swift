import Foundation
import CryptoKit

public enum UDaBackupCryptoError: LocalizedError {
    case invalidEnvelope
    case decryptionFailed

    public var errorDescription: String? {
        switch self {
        case .invalidEnvelope: return "备份文件格式无效或已损坏。"
        case .decryptionFailed: return "恢复密钥不匹配，无法解密备份。"
        }
    }
}

/// 应用专用加密包：`UDAINKB1` + AES-256-GCM 的 nonce/ciphertext/tag。
/// 压缩包本身不落地到云端；云端只有这个加密文件。
public enum UDaBackupCrypto {
    public static let magic = Data("UDAINKB1".utf8)

    public static func encrypt(fileURL: URL, to destinationURL: URL, key: SymmetricKey) throws {
        let plaintext = try Data(contentsOf: fileURL)
        let sealed = try AES.GCM.seal(plaintext, using: key, authenticating: magic)
        let envelope = makeEnvelope(from: sealed)
        try envelope.write(to: destinationURL, options: .atomic)
    }

    public static func decrypt(fileURL: URL, to destinationURL: URL, key: SymmetricKey) throws {
        let envelope = try Data(contentsOf: fileURL)
        guard envelope.count > magic.count, envelope.prefix(magic.count) == magic else {
            throw UDaBackupCryptoError.invalidEnvelope
        }
        do {
            let sealed = try sealedBox(from: Data(envelope.dropFirst(magic.count)))
            let plaintext = try AES.GCM.open(sealed, using: key, authenticating: magic)
            try plaintext.write(to: destinationURL, options: .atomic)
        } catch {
            throw UDaBackupCryptoError.decryptionFailed
        }
    }

    public static func encryptData(_ data: Data, key: SymmetricKey) throws -> Data {
        let sealed = try AES.GCM.seal(data, using: key, authenticating: magic)
        return makeEnvelope(from: sealed)
    }

    private static func makeEnvelope(from sealed: AES.GCM.SealedBox) -> Data {
        var data = magic
        data.append(contentsOf: sealed.nonce)
        data.append(sealed.ciphertext)
        data.append(sealed.tag)
        return data
    }

    private static func sealedBox(from data: Data) throws -> AES.GCM.SealedBox {
        let nonceLength = 12
        let tagLength = 16
        guard data.count > nonceLength + tagLength else {
            throw UDaBackupCryptoError.invalidEnvelope
        }
        let nonce = try AES.GCM.Nonce(data: data.prefix(nonceLength))
        let tag = Data(data.suffix(tagLength))
        let ciphertext = Data(data.dropFirst(nonceLength).dropLast(tagLength))
        return try AES.GCM.SealedBox(nonce: nonce, ciphertext: ciphertext, tag: tag)
    }

    public static func decryptData(_ envelope: Data, key: SymmetricKey) throws -> Data {
        guard envelope.count > magic.count, envelope.prefix(magic.count) == magic else {
            throw UDaBackupCryptoError.invalidEnvelope
        }
        do {
            let sealed = try sealedBox(from: Data(envelope.dropFirst(magic.count)))
            return try AES.GCM.open(sealed, using: key, authenticating: magic)
        } catch {
            throw UDaBackupCryptoError.decryptionFailed
        }
    }
}
