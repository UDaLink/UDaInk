import Foundation

/// 恢复密钥邮件的正文和附件在 SMTP 与系统邮件客户端之间共用，避免两条路径内容不一致。
public enum UDaRecoveryKeyMailContent {
    public static func make(key: String) -> UDaOutgoingMail {
        let body = """
        UDaInkPrompt 备份恢复密钥
        ==========================

        \(key)

        这份密钥可以解密本机生成的所有 UDaInkPrompt 备份。请妥善保存，不要转发给他人。
        在新机器上：打开 UDaInkPrompt → 设置 → 备份与同步 → 导入恢复密钥，粘贴上方密钥。
        """

        var attachments: [UDaMailAttachment] = [
            UDaMailAttachment(
                fileName: "UDaInkPrompt-恢复密钥.txt",
                mimeType: "text/plain",
                data: Data(body.utf8)
            )
        ]
        if let qr = UDaBackupQRCode.pngData(for: key) {
            attachments.append(UDaMailAttachment(
                fileName: "UDaInkPrompt-恢复密钥.png",
                mimeType: "image/png",
                data: qr
            ))
        }

        return UDaOutgoingMail(
            subject: "UDaInkPrompt 备份恢复密钥",
            body: body,
            attachments: attachments
        )
    }
}
