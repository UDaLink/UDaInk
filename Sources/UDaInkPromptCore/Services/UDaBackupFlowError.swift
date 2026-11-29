import Foundation

public enum UDaBackupFlowError: LocalizedError {
    case noProject
    case disabled
    case noDestination
    case noKey
    case smtpNotConfigured
    case mailRecipientMissing
    case webDAVPasswordMissing
    case mailPasswordMissing
    case saveFailed
    case backupFailed(String)

    public var errorDescription: String? {
        switch self {
        case .noProject: return "当前没有打开的项目。"
        case .disabled: return "备份功能未启用，请先在设置 → 备份与同步中配置。"
        case .noDestination: return "还没有配置备份目的地。"
        case .noKey: return "还没有恢复密钥；请先备份或生成恢复密钥。"
        case .smtpNotConfigured: return "SMTP 直发未配置，请填写发件邮箱、SMTP 密码和收件邮箱。"
        case .mailRecipientMissing: return "请先填写恢复密钥邮件的收件邮箱。"
        case .webDAVPasswordMissing: return "WebDAV 密码不在钥匙串，请重新填写。"
        case .mailPasswordMissing: return "SMTP 密码不在钥匙串，请重新填写。"
        case .saveFailed: return "项目保存失败，已取消本次备份。"
        case .backupFailed(let detail): return "备份失败：\(detail)"
        }
    }
}
