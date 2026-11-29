import Foundation

// MARK: - 备份目的地

public enum UDaBackupDestinationKind: String, Codable, CaseIterable, Identifiable, Sendable {
    case localFolder
    case webDAV

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .localFolder: return "本地同步文件夹"
        case .webDAV: return "WebDAV（含坚果云）"
        }
    }
}

public struct UDaWebDAVSettings: Codable, Equatable, Sendable {
    /// 坚果云默认地址；其他 WebDAV 服务可以改成自己的地址。
    public var serverURL: String
    public var username: String
    public var basePath: String

    public init(
        serverURL: String = "https://dav.jianguoyun.com/dav/",
        username: String = "",
        basePath: String = "UDaInkPrompt Backups"
    ) {
        self.serverURL = serverURL
        self.username = username
        self.basePath = basePath
    }

    public var isConfigured: Bool {
        !serverURL.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty &&
        !username.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }
}

public struct UDaBackupSettings: Codable, Equatable, Sendable {
    public var isEnabled: Bool
    public var destination: UDaBackupDestinationKind
    public var localFolderPath: String
    public var webDAV: UDaWebDAVSettings
    /// 应用启动并恢复最近项目时自动备份一次。
    public var autoBackupOnLaunch: Bool
    /// 每个项目最多保留的备份数量；超出后删除最旧的应用备份。
    public var retentionCount: Int
    /// 全局恢复密钥第一次生成后，是否已成功发送到邮箱。
    public var hasSentInitialKeyEmail: Bool
    public var lastSuccessfulBackupAt: Date?

    public init(
        isEnabled: Bool = false,
        destination: UDaBackupDestinationKind = .localFolder,
        localFolderPath: String = "",
        webDAV: UDaWebDAVSettings = UDaWebDAVSettings(),
        autoBackupOnLaunch: Bool = true,
        retentionCount: Int = 30,
        hasSentInitialKeyEmail: Bool = false,
        lastSuccessfulBackupAt: Date? = nil
    ) {
        self.isEnabled = isEnabled
        self.destination = destination
        self.localFolderPath = localFolderPath
        self.webDAV = webDAV
        self.autoBackupOnLaunch = autoBackupOnLaunch
        self.retentionCount = retentionCount
        self.hasSentInitialKeyEmail = hasSentInitialKeyEmail
        self.lastSuccessfulBackupAt = lastSuccessfulBackupAt
    }

    public var effectiveRetentionCount: Int {
        min(max(retentionCount, 1), 500)
    }

    /// 不包含密码，WebDAV 密码另存钥匙串。
    public var hasDestinationAddress: Bool {
        switch destination {
        case .localFolder:
            return !localFolderPath.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        case .webDAV:
            return webDAV.isConfigured
        }
    }
}

// MARK: - SMTP 邮件

public enum UDaSMTPEncryption: String, Codable, CaseIterable, Identifiable, Sendable {
    case ssl
    case startTLS
    case none

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .ssl: return "SSL/TLS（常用 465）"
        case .startTLS: return "STARTTLS（常用 587）"
        case .none: return "不加密（不推荐）"
        }
    }
}

public struct UDaSMTPMailSettings: Codable, Equatable, Sendable {
    public var deliveryMethod: UDaMailDeliveryMethod
    public var host: String
    public var port: Int
    public var username: String
    public var senderAddress: String
    public var recipientAddress: String
    public var encryption: UDaSMTPEncryption

    public init(
        host: String = "smtp.qq.com",
        port: Int = 465,
        username: String = "",
        senderAddress: String = "",
        recipientAddress: String = "",
        encryption: UDaSMTPEncryption = .ssl,
        deliveryMethod: UDaMailDeliveryMethod = .systemClient
    ) {
        self.deliveryMethod = deliveryMethod
        self.host = host
        self.port = port
        self.username = username
        self.senderAddress = senderAddress
        self.recipientAddress = recipientAddress
        self.encryption = encryption
    }

    private enum CodingKeys: String, CodingKey {
        case deliveryMethod
        case host
        case port
        case username
        case senderAddress
        case recipientAddress
        case encryption
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        let host = try container.decodeIfPresent(String.self, forKey: .host) ?? "smtp.qq.com"
        let port = try container.decodeIfPresent(Int.self, forKey: .port) ?? 465
        let username = try container.decodeIfPresent(String.self, forKey: .username) ?? ""
        let senderAddress = try container.decodeIfPresent(String.self, forKey: .senderAddress) ?? ""
        let recipientAddress = try container.decodeIfPresent(String.self, forKey: .recipientAddress) ?? ""
        let encryption = try container.decodeIfPresent(UDaSMTPEncryption.self, forKey: .encryption) ?? .ssl
        let decodedMethod = try container.decodeIfPresent(UDaMailDeliveryMethod.self, forKey: .deliveryMethod)
        let inferredMethod: UDaMailDeliveryMethod
        if let decodedMethod {
            inferredMethod = decodedMethod
        } else if host.isEmpty && username.isEmpty && senderAddress.isEmpty {
            inferredMethod = .systemClient
        } else {
            // 旧版设置没有发送方式字段；有 SMTP 配置时保留直发行为。
            inferredMethod = .smtp
        }

        self.deliveryMethod = inferredMethod
        self.host = host
        self.port = port
        self.username = username
        self.senderAddress = senderAddress
        self.recipientAddress = recipientAddress
        self.encryption = encryption
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(deliveryMethod, forKey: .deliveryMethod)
        try container.encode(host, forKey: .host)
        try container.encode(port, forKey: .port)
        try container.encode(username, forKey: .username)
        try container.encode(senderAddress, forKey: .senderAddress)
        try container.encode(recipientAddress, forKey: .recipientAddress)
        try container.encode(encryption, forKey: .encryption)
    }

    /// SMTP 直发所需的完整配置。
    public var isConfigured: Bool {
        !host.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty &&
        (1...65535).contains(port) &&
        !username.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty &&
        !senderAddress.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty &&
        !recipientAddress.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    /// 当前所选发送方式是否已经具备最少条件。
    public var isConfiguredForDelivery: Bool {
        switch deliveryMethod {
        case .systemClient:
            return !recipientAddress.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        case .smtp:
            return isConfigured
        }
    }
}

// MARK: - 远程备份记录

public struct UDaRemoteBackup: Identifiable, Equatable, Sendable {
    /// 提供者内部定位备份的标识：本地是路径，WebDAV 是完整 URL。
    public var id: String
    public var fileName: String
    public var modifiedAt: Date
    public var byteSize: Int64

    public init(id: String, fileName: String, modifiedAt: Date, byteSize: Int64 = 0) {
        self.id = id
        self.fileName = fileName
        self.modifiedAt = modifiedAt
        self.byteSize = byteSize
    }
}

// MARK: - 辅助扩展

public extension UDaAppSettings {
    var backupConfiguration: UDaBackupSettings {
        backup ?? UDaBackupSettings()
    }

    var smtpConfiguration: UDaSMTPMailSettings {
        smtp ?? UDaSMTPMailSettings()
    }
}
