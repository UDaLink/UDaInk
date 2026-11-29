import Foundation

// MARK: - 发送方式

public enum UDaMailDeliveryMethod: String, Codable, CaseIterable, Identifiable, Sendable {
    case systemClient
    case smtp

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .systemClient: return "系统邮件客户端"
        case .smtp: return "SMTP 直发"
        }
    }

    public var summary: String {
        switch self {
        case .systemClient:
            return "打开系统默认邮件 App 的草稿，正文和附件自动填好，由你确认后发送。"
        case .smtp:
            return "由应用直接通过 SMTP 发送；首次生成密钥时可自动发送一次。"
        }
    }
}

// MARK: - 常用 SMTP 预设

/// 只用于填写默认值，不绑定服务商。用户仍然可以在设置页修改任何一个字段。
public struct UDaSMTPProviderPreset: Identifiable, Equatable, Sendable {
    public let id: String
    public let displayName: String
    public let domains: [String]
    public let host: String
    public let port: Int
    public let encryption: UDaSMTPEncryption
    public let passwordHint: String

    public static let qq = UDaSMTPProviderPreset(
        id: "qq",
        displayName: "QQ 邮箱",
        domains: ["qq.com", "foxmail.com"],
        host: "smtp.qq.com",
        port: 465,
        encryption: .ssl,
        passwordHint: "QQ 邮箱需要在网页端开启 SMTP，并使用授权码作为密码。"
    )

    public static let netease163 = UDaSMTPProviderPreset(
        id: "netease163",
        displayName: "网易 163 邮箱",
        domains: ["163.com"],
        host: "smtp.163.com",
        port: 465,
        encryption: .ssl,
        passwordHint: "网易邮箱需要开启 SMTP，并使用客户端授权码作为密码。"
    )

    public static let netease126 = UDaSMTPProviderPreset(
        id: "netease126",
        displayName: "网易 126 邮箱",
        domains: ["126.com"],
        host: "smtp.126.com",
        port: 465,
        encryption: .ssl,
        passwordHint: "网易邮箱需要开启 SMTP，并使用客户端授权码作为密码。"
    )

    public static let gmail = UDaSMTPProviderPreset(
        id: "gmail",
        displayName: "Gmail",
        domains: ["gmail.com", "googlemail.com"],
        host: "smtp.gmail.com",
        port: 587,
        encryption: .startTLS,
        passwordHint: "Gmail 通常需要应用专用密码；普通密码可能被拒绝。"
    )

    public static let outlook = UDaSMTPProviderPreset(
        id: "outlook",
        displayName: "Outlook",
        domains: ["outlook.com", "hotmail.com", "live.com", "msn.com"],
        host: "smtp-mail.outlook.com",
        port: 587,
        encryption: .startTLS,
        passwordHint: "Outlook 可能要求应用密码或 OAuth；SMTP 直发不一定可用。"
    )

    public static let icloud = UDaSMTPProviderPreset(
        id: "icloud",
        displayName: "iCloud 邮箱",
        domains: ["icloud.com", "me.com", "mac.com"],
        host: "smtp.mail.me.com",
        port: 587,
        encryption: .startTLS,
        passwordHint: "iCloud 需要使用 App 专用密码。"
    )

    public static let all: [UDaSMTPProviderPreset] = [
        .qq, .netease163, .netease126, .gmail, .outlook, .icloud
    ]

    /// 根据发件邮箱的域名返回预设；只做提示和默认值，不做强制校验。
    public static func matching(email: String) -> UDaSMTPProviderPreset? {
        let trimmed = email.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard let at = trimmed.lastIndex(of: "@") else { return nil }
        let domain = String(trimmed[trimmed.index(after: at)...])
        return all.first { preset in
            preset.domains.contains(domain)
        }
    }
}

// MARK: - 邮件内容

public struct UDaOutgoingMail: Sendable {
    public var subject: String
    public var body: String
    public var attachments: [UDaMailAttachment]

    public init(subject: String, body: String, attachments: [UDaMailAttachment] = []) {
        self.subject = subject
        self.body = body
        self.attachments = attachments
    }
}

public enum UDaMailDispatchResult: Sendable, Equatable {
    case sent
    case composedDraft
}
