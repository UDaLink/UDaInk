import Foundation

public struct UDaMailAttachment: Sendable {
    public var fileName: String
    public var mimeType: String
    public var data: Data

    public init(fileName: String, mimeType: String, data: Data) {
        self.fileName = fileName
        self.mimeType = mimeType
        self.data = data
    }
}

public enum UDaSMTPMailError: LocalizedError {
    case notConfigured(String)
    case invalidMessage
    case curlFailed(Int32, String)

    public var errorDescription: String? {
        switch self {
        case .notConfigured(let detail): return "邮件发送未配置：\(detail)"
        case .invalidMessage: return "邮件内容生成失败。"
        case .curlFailed(let status, let detail):
            return "邮件发送失败（curl \(status)：\(detail.isEmpty ? "请检查 SMTP 设置。" : detail)）"
        }
    }
}

/// 用系统自带 curl 的 SMTP/SMTPS 能力发送邮件，避免在应用里手写 TLS 状态机。
/// 密码写入 0600 临时 curl 配置，不放进进程参数，也不写日志。
public struct UDaSMTPMailer {
    public var settings: UDaSMTPMailSettings
    public var password: String

    public init(settings: UDaSMTPMailSettings, password: String) {
        self.settings = settings
        self.password = password
    }

    public func send(
        subject: String,
        body: String,
        attachments: [UDaMailAttachment] = []
    ) async throws {
        guard settings.isConfigured else {
            throw UDaSMTPMailError.notConfigured("请填写 SMTP 服务器、端口、账号、发件地址和收件地址。")
        }
        guard !password.isEmpty else {
            throw UDaSMTPMailError.notConfigured("钥匙串里没有 SMTP 密码。")
        }
        let message = UDaSMTPMIMEBuilder.build(
            settings: settings,
            subject: subject,
            body: body,
            attachments: attachments
        )
        guard !message.isEmpty else { throw UDaSMTPMailError.invalidMessage }

        let temporary = FileManager.default.temporaryDirectory
            .appendingPathComponent("UDaInkPromptMail-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: temporary, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: temporary) }

        let messageURL = temporary.appendingPathComponent("message.eml")
        let configURL = temporary.appendingPathComponent("curl.cfg")
        try message.write(to: messageURL, atomically: true, encoding: .utf8)
        let config = makeCurlConfig(messageURL: messageURL)
        try config.write(to: configURL, atomically: true, encoding: .utf8)
        try? FileManager.default.setAttributes(
            [.posixPermissions: 0o600],
            ofItemAtPath: configURL.path
        )

        try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, Error>) in
            DispatchQueue.global(qos: .userInitiated).async {
                let process = Process()
                process.executableURL = URL(fileURLWithPath: "/usr/bin/curl")
                process.arguments = ["--silent", "--show-error", "--max-time", "30", "--config", configURL.path]
                let errorPipe = Pipe()
                process.standardError = errorPipe
                process.standardOutput = Pipe()
                do {
                    try process.run()
                } catch {
                    continuation.resume(throwing: UDaSMTPMailError.curlFailed(-1, error.localizedDescription))
                    return
                }
                process.waitUntilExit()
                guard process.terminationStatus == 0 else {
                    let stderr = String(data: errorPipe.fileHandleForReading.readDataToEndOfFile(), encoding: .utf8) ?? ""
                    let detail = stderr
                        .split(separator: "\n")
                        .suffix(2)
                        .joined(separator: " ")
                        .trimmingCharacters(in: .whitespacesAndNewlines)
                    continuation.resume(throwing: UDaSMTPMailError.curlFailed(process.terminationStatus, detail))
                    return
                }
                continuation.resume()
            }
        }
    }

    private func makeCurlConfig(messageURL: URL) -> String {
        let scheme: String
        switch settings.encryption {
        case .ssl: scheme = "smtps"
        case .startTLS, .none: scheme = "smtp"
        }
        let url = "\(scheme)://\(settings.host):\(settings.port)"
        var lines = [
            "url = \"\(escapedConfigValue(url))\"",
            "user = \"\(escapedConfigValue("\(settings.username):\(password)"))\"",
            "mail-from = \"\(escapedConfigValue(settings.senderAddress))\"",
            "mail-rcpt = \"\(escapedConfigValue(settings.recipientAddress))\"",
            "upload-file = \"\(escapedConfigValue(messageURL.path))\""
        ]
        if settings.encryption == .startTLS {
            lines.append("ssl-reqd")
        }
        return lines.joined(separator: "\n") + "\n"
    }

    private func escapedConfigValue(_ value: String) -> String {
        value
            .replacingOccurrences(of: "\\", with: "\\\\")
            .replacingOccurrences(of: "\"", with: "\\\"")
    }
}

public enum UDaSMTPMIMEBuilder {
    public static func build(
        settings: UDaSMTPMailSettings,
        subject: String,
        body: String,
        attachments: [UDaMailAttachment]
    ) -> String {
        let boundary = "UDAINK-\(UUID().uuidString)"
        let date = RFC2822Date.format(Date())
        let from = "UDaInkPrompt <\(settings.senderAddress)>"
        let subjectHeader = encodedHeader(subject)
        var lines: [String] = [
            "From: \(from)",
            "To: \(settings.recipientAddress)",
            "Subject: \(subjectHeader)",
            "Date: \(date)",
            "Message-ID: <\(UUID().uuidString)@udaink.local>",
            "MIME-Version: 1.0",
            "Content-Type: multipart/mixed; boundary=\"\(boundary)\"",
            "",
            "This is a multi-part message in MIME format.",
            ""
        ]

        lines.append("--\(boundary)")
        lines.append("Content-Type: text/plain; charset=UTF-8")
        lines.append("Content-Transfer-Encoding: base64")
        lines.append("")
        lines.append(contentsOf: base64Lines(body.data(using: .utf8) ?? Data()))
        lines.append("")

        for attachment in attachments {
            lines.append("--\(boundary)")
            lines.append("Content-Type: \(attachment.mimeType); name=\"\(encodedParameter(attachment.fileName))\"")
            lines.append("Content-Disposition: attachment; filename=\"\(encodedParameter(attachment.fileName))\"")
            lines.append("Content-Transfer-Encoding: base64")
            lines.append("")
            lines.append(contentsOf: base64Lines(attachment.data))
            lines.append("")
        }

        lines.append("--\(boundary)--")
        lines.append("")
        return lines.joined(separator: "\r\n")
    }

    private static func encodedHeader(_ value: String) -> String {
        guard value.unicodeScalars.contains(where: { !$0.isASCII }) else { return value }
        let data = Data(value.utf8)
        return "=?UTF-8?B?\(data.base64EncodedString())?="
    }

    private static func encodedParameter(_ value: String) -> String {
        guard value.unicodeScalars.contains(where: { !$0.isASCII }) else { return value }
        let safe = value.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed) ?? value
        return "UTF-8''\(safe)"
    }

    private static func base64Lines(_ data: Data) -> [String] {
        let base64 = data.base64EncodedString()
        guard base64.count > 76 else { return [base64] }
        var lines: [String] = []
        var index = base64.startIndex
        while index < base64.endIndex {
            let end = base64.index(index, offsetBy: 76, limitedBy: base64.endIndex) ?? base64.endIndex
            lines.append(String(base64[index..<end]))
            index = end
        }
        return lines
    }
}

enum RFC2822Date {
    static func format(_ date: Date) -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = TimeZone(secondsFromGMT: 0)
        formatter.dateFormat = "EEE, dd MMM yyyy HH:mm:ss Z"
        return formatter.string(from: date)
    }
}
