import Foundation
import CryptoKit

public enum UDaBackupRestoreMode: String, CaseIterable, Identifiable, Sendable {
    case newCopy
    case overwrite

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .newCopy: return "恢复为新副本"
        case .overwrite: return "覆盖当前项目"
        }
    }
}

public struct UDaBackupResult: Sendable {
    public var fileName: String
    public var createdAt: Date
    public var providerName: String
    public var prunedCount: Int
}

public struct UDaBackupRestoreResult: Sendable {
    public var projectURL: URL
    public var projectTitle: String
}

public enum UDaBackupRestoreError: LocalizedError {
    case projectIDMismatch
    case cannotReplace(String)
    case validateFailed(String)

    public var errorDescription: String? {
        switch self {
        case .projectIDMismatch: return "这份备份属于另一个项目，不能覆盖当前项目。"
        case .cannotReplace(let detail): return "覆盖当前项目失败：\(detail)"
        case .validateFailed(let detail): return "备份项目校验失败：\(detail)"
        }
    }
}

/// 备份/恢复编排：本地包 → zip → 加密 → 上传；下载 → 解密 → 解包 → 恢复。
public enum UDaBackupService {
    public static func provider(
        for config: UDaBackupSettings,
        webDAVPassword: String
    ) throws -> any UDaBackupProvider {
        switch config.destination {
        case .localFolder:
            return try UDaLocalFolderBackupProvider(folderPath: config.localFolderPath)
        case .webDAV:
            return try UDaWebDAVBackupProvider(settings: config.webDAV, password: webDAVPassword)
        }
    }

    public static func createBackup(
        projectURL: URL,
        project: UDaProject,
        config: UDaBackupSettings,
        provider: any UDaBackupProvider,
        key: SymmetricKey,
        now: Date = Date()
    ) async throws -> UDaBackupResult {
        let temporary = try makeTemporaryDirectory()
        defer { try? FileManager.default.removeItem(at: temporary) }

        let zipURL = temporary.appendingPathComponent("project.zip")
        let encryptedURL = temporary.appendingPathComponent("project.udainkbackup")
        try UDaBackupArchive.zip(projectURL: projectURL, to: zipURL)
        try UDaBackupCrypto.encrypt(fileURL: zipURL, to: encryptedURL, key: key)

        let existing = (try? await provider.listBackups(for: project)) ?? []
        var sequence = 0
        var fileName = UDaBackupNaming.backupFileName(projectTitle: project.title, date: now)
        while existing.contains(where: { $0.fileName == fileName }) && sequence < 99 {
            sequence += 1
            fileName = UDaBackupNaming.backupFileName(projectTitle: project.title, date: now, sequence: sequence)
        }

        try await provider.uploadBackup(fileURL: encryptedURL, project: project, fileName: fileName)

        var pruned = 0
        let records = (try? await provider.listBackups(for: project)) ?? existing
        let sorted = records.sorted { $0.modifiedAt > $1.modifiedAt }
        let overflow = max(0, sorted.count - config.effectiveRetentionCount)
        if overflow > 0 {
            for record in sorted.dropFirst(config.effectiveRetentionCount) {
                do {
                    try await provider.delete(record)
                    pruned += 1
                } catch {
                    // 旧备份清理失败不能影响本次备份成功；下次备份会再次尝试。
                }
            }
        }

        return UDaBackupResult(
            fileName: fileName,
            createdAt: now,
            providerName: provider.displayName,
            prunedCount: pruned
        )
    }

    public static func listBackups(
        project: UDaProject,
        provider: any UDaBackupProvider
    ) async throws -> [UDaRemoteBackup] {
        try await provider.listBackups(for: project)
            .sorted { $0.modifiedAt > $1.modifiedAt }
    }

    public static func restore(
        backup: UDaRemoteBackup,
        currentProject: UDaProject,
        currentProjectURL: URL,
        provider: any UDaBackupProvider,
        key: SymmetricKey,
        mode: UDaBackupRestoreMode,
        destinationParent: URL
    ) async throws -> UDaBackupRestoreResult {
        let temporary = try makeTemporaryDirectory()
        defer { try? FileManager.default.removeItem(at: temporary) }

        let encryptedURL = temporary.appendingPathComponent("backup.udainkbackup")
        let zipURL = temporary.appendingPathComponent("backup.zip")
        let extractedURL = temporary.appendingPathComponent("extracted", isDirectory: true)
        try await provider.download(backup, to: encryptedURL)
        try UDaBackupCrypto.decrypt(fileURL: encryptedURL, to: zipURL, key: key)
        try UDaBackupArchive.unzip(zipURL: zipURL, to: extractedURL)
        let sourceRoot = try UDaBackupArchive.projectRoot(in: extractedURL)

        let loaded: UDaProjectDocument
        do {
            loaded = try UDaProjectStore.load(from: sourceRoot)
        } catch {
            throw UDaBackupRestoreError.validateFailed(error.localizedDescription)
        }
        guard loaded.project.id == currentProject.id else {
            throw UDaBackupRestoreError.projectIDMismatch
        }

        switch mode {
        case .newCopy:
            let parent = destinationParent
            try FileManager.default.createDirectory(at: parent, withIntermediateDirectories: true)
            let targetURL = uniqueProjectURL(for: loaded.project.title, in: parent)
            do {
                try FileManager.default.copyItem(at: sourceRoot, to: targetURL)
                _ = try UDaProjectStore.load(from: targetURL)
            } catch {
                try? FileManager.default.removeItem(at: targetURL)
                throw UDaBackupRestoreError.validateFailed(error.localizedDescription)
            }
            return UDaBackupRestoreResult(projectURL: targetURL, projectTitle: loaded.project.title)

        case .overwrite:
            let parent = currentProjectURL.deletingLastPathComponent()
            let oldURL = parent.appendingPathComponent(
                ".\(currentProjectURL.lastPathComponent).restore-old-\(UUID().uuidString)",
                isDirectory: true
            )
            let fileManager = FileManager.default
            do {
                if fileManager.fileExists(atPath: oldURL.path) {
                    try fileManager.removeItem(at: oldURL)
                }
                try fileManager.moveItem(at: currentProjectURL, to: oldURL)
                do {
                    try fileManager.copyItem(at: sourceRoot, to: currentProjectURL)
                    _ = try UDaProjectStore.load(from: currentProjectURL)
                    try? fileManager.removeItem(at: oldURL)
                } catch {
                    try? fileManager.removeItem(at: currentProjectURL)
                    try? fileManager.moveItem(at: oldURL, to: currentProjectURL)
                    throw error
                }
            } catch {
                throw UDaBackupRestoreError.cannotReplace(error.localizedDescription)
            }
            return UDaBackupRestoreResult(projectURL: currentProjectURL, projectTitle: loaded.project.title)
        }
    }

    public static func uniqueProjectURL(for title: String, in parent: URL) -> URL {
        let base = UDaBackupNaming.sanitized(title, fallback: "未命名作品")
        let fileManager = FileManager.default
        var candidate = parent.appendingPathComponent("\(base) 恢复.\(UDaProjectStore.fileExtension)", isDirectory: true)
        var index = 2
        while fileManager.fileExists(atPath: candidate.path) {
            candidate = parent.appendingPathComponent("\(base) 恢复 \(index).\(UDaProjectStore.fileExtension)", isDirectory: true)
            index += 1
        }
        return candidate
    }

    private static func makeTemporaryDirectory() throws -> URL {
        let url = FileManager.default.temporaryDirectory
            .appendingPathComponent("UDaInkPromptBackup-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        return url
    }
}
