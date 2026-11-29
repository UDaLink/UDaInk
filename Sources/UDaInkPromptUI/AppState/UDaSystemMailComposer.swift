import AppKit
import Foundation
import UDaInkPromptCore

public enum UDaSystemMailComposerError: LocalizedError {
    case unavailable
    case missingRecipient
    case attachmentWriteFailed(String)

    public var errorDescription: String? {
        switch self {
        case .unavailable:
            return "系统没有可用的邮件客户端，或该客户端不支持撰写带附件的邮件。"
        case .missingRecipient:
            return "请先填写收件邮箱。"
        case .attachmentWriteFailed(let detail):
            return "准备邮件附件失败：\(detail)"
        }
    }
}

/// 调用 macOS 默认邮件客户端撰写一封带附件的邮件。不会自动发送，最终由用户在邮件 App 里确认。
///
/// `NSSharingService` 必须在整个撰写过程中保持存活，否则系统可能取消这次共享。
/// 因此这里用单例持有服务，并作为 delegate 在完成或失败后释放。
@MainActor
public final class UDaSystemMailComposer: NSObject, NSSharingServiceDelegate {
    public static let shared = UDaSystemMailComposer()

    private var activeService: NSSharingService?
    private var activeDraftDirectory: URL?

    private override init() {
        super.init()
    }

    public func compose(_ mail: UDaOutgoingMail, to recipient: String) throws {
        let recipient = recipient.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !recipient.isEmpty else { throw UDaSystemMailComposerError.missingRecipient }
        guard let service = NSSharingService(named: .composeEmail) else {
            throw UDaSystemMailComposerError.unavailable
        }

        cleanupOldDrafts()
        let directory = FileManager.default.temporaryDirectory
            .appendingPathComponent("UDaInkPromptMailDraft-\(UUID().uuidString)", isDirectory: true)
        do {
            try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
            try FileManager.default.setAttributes([.posixPermissions: 0o700], ofItemAtPath: directory.path)
        } catch {
            throw UDaSystemMailComposerError.attachmentWriteFailed(error.localizedDescription)
        }

        var items: [Any] = [mail.body]
        for attachment in mail.attachments {
            let fileName = attachment.fileName.replacingOccurrences(of: "/", with: "_")
            let url = directory.appendingPathComponent(fileName)
            do {
                try attachment.data.write(to: url, options: .atomic)
                try FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: url.path)
            } catch {
                throw UDaSystemMailComposerError.attachmentWriteFailed(error.localizedDescription)
            }
            items.append(url)
        }

        activeService = service
        activeDraftDirectory = directory
        service.delegate = self
        service.recipients = [recipient]
        service.subject = mail.subject
        service.perform(withItems: items)
    }

    public func sharingService(_ sharingService: NSSharingService, didShareItems items: [Any]) {
        finish(sharingService)
    }

    public func sharingService(_ sharingService: NSSharingService, didFailToShareItems items: [Any], error: Error) {
        finish(sharingService)
    }

    private func finish(_ service: NSSharingService) {
        guard activeService === service else { return }
        activeService = nil
        guard let directory = activeDraftDirectory else { return }
        activeDraftDirectory = nil
        // 给邮件客户端留出读取附件的时间，之后删除临时密钥文件。
        DispatchQueue.main.asyncAfter(deadline: .now() + 600) {
            try? FileManager.default.removeItem(at: directory)
        }
    }

    private func cleanupOldDrafts() {
        let fm = FileManager.default
        let root = fm.temporaryDirectory
        guard let entries = try? fm.contentsOfDirectory(at: root, includingPropertiesForKeys: [.contentModificationDateKey]) else { return }
        let cutoff = Date().addingTimeInterval(-86_400)
        for entry in entries where entry.lastPathComponent.hasPrefix("UDaInkPromptMailDraft-") {
            let modified = (try? entry.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate) ?? .distantPast
            if modified < cutoff {
                try? fm.removeItem(at: entry)
            }
        }
    }
}
