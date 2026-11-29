import Foundation

public enum UDaBackupProviderError: LocalizedError {
    case notConfigured(String)
    case invalidURL(String)
    case httpStatus(Int, String)
    case invalidResponse(String)
    case noPassword

    public var errorDescription: String? {
        switch self {
        case .notConfigured(let detail): return "备份目的地未配置：\(detail)"
        case .invalidURL(let detail): return "备份地址无效：\(detail)"
        case .httpStatus(let code, let detail):
            if code == 401 || code == 403 {
                return "WebDAV 认证失败（HTTP \(code)）：请检查账号和应用密码。"
            }
            return "WebDAV 请求失败（HTTP \(code)）：\(detail)"
        case .invalidResponse(let detail): return "备份目的地返回异常：\(detail)"
        case .noPassword: return "钥匙串里没有 WebDAV 密码，请先在备份设置里填写。"
        }
    }
}

public protocol UDaBackupProvider {
    var displayName: String { get }
    func testConnection() async throws
    func uploadBackup(fileURL: URL, project: UDaProject, fileName: String) async throws
    func listBackups(for project: UDaProject) async throws -> [UDaRemoteBackup]
    func download(_ backup: UDaRemoteBackup, to destinationURL: URL) async throws
    func delete(_ backup: UDaRemoteBackup) async throws
}

public enum UDaBackupNaming {
    public static let fileExtension = "udainkbackup"
    public static let rootFolderName = "UDaInkPrompt Backups"

    public static func projectFolder(for project: UDaProject) -> String {
        "project-\(project.id.uuidString.lowercased())"
    }

    public static func backupFileName(projectTitle: String, date: Date = Date(), sequence: Int = 0) -> String {
        let stamp = timestampFormatter.string(from: date)
        let safeTitle = sanitized(projectTitle, fallback: "未命名作品")
        let suffix = sequence > 0 ? "-\(sequence)" : ""
        return "\(stamp)_\(safeTitle)\(suffix).\(fileExtension)"
    }

    public static func sanitized(_ value: String, fallback: String) -> String {
        let trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines)
        let source = trimmed.isEmpty ? fallback : trimmed
        let allowed = CharacterSet.alphanumerics.union(CharacterSet(charactersIn: "-_一-鿿")
        )
        let mapped = source.unicodeScalars.map { scalar -> Character in
            allowed.contains(scalar) ? Character(scalar) : "-"
        }
        let collapsed = String(mapped)
            .replacingOccurrences(of: "--+", with: "-", options: .regularExpression)
            .trimmingCharacters(in: CharacterSet(charactersIn: "-"))
        return collapsed.isEmpty ? fallback : String(collapsed.prefix(48))
    }

    public static func isBackupFile(_ fileName: String) -> Bool {
        fileName.hasSuffix(".\(fileExtension)")
    }

    public static func date(fromBackupFileName fileName: String) -> Date? {
        guard let dash = fileName.firstIndex(of: "_") else { return nil }
        return timestampFormatter.date(from: String(fileName[..<dash]))
    }

    private static var timestampFormatter: DateFormatter {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = .current
        formatter.dateFormat = "yyyyMMdd-HHmmss"
        return formatter
    }
}
