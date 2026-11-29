import Foundation

/// 本地同步文件夹：应用只负责写入；坚果云、OneDrive 等客户端负责把该文件夹同步到云端。
public final class UDaLocalFolderBackupProvider: UDaBackupProvider {
    public let displayName = "本地同步文件夹"
    private let rootURL: URL

    public init(folderPath: String) throws {
        let trimmed = folderPath.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else {
            throw UDaBackupProviderError.notConfigured("请选择坚果云等网盘同步的本地文件夹。")
        }
        let folder = URL(fileURLWithPath: (trimmed as NSString).expandingTildeInPath, isDirectory: true)
        self.rootURL = folder.appendingPathComponent(UDaBackupNaming.rootFolderName, isDirectory: true)
    }

    private func projectDirectory(for project: UDaProject) -> URL {
        rootURL.appendingPathComponent(UDaBackupNaming.projectFolder(for: project), isDirectory: true)
    }

    public func testConnection() async throws {
        let fileManager = FileManager.default
        try fileManager.createDirectory(at: rootURL, withIntermediateDirectories: true)
        let probe = rootURL.appendingPathComponent(".uda-write-test-\(UUID().uuidString)")
        do {
            try Data("ok".utf8).write(to: probe, options: .atomic)
            try fileManager.removeItem(at: probe)
        } catch {
            throw UDaBackupProviderError.notConfigured("所选文件夹不可写：\(error.localizedDescription)")
        }
    }

    public func uploadBackup(fileURL: URL, project: UDaProject, fileName: String) async throws {
        let fileManager = FileManager.default
        let directory = projectDirectory(for: project)
        try fileManager.createDirectory(at: directory, withIntermediateDirectories: true)
        let destination = directory.appendingPathComponent(fileName)
        if fileManager.fileExists(atPath: destination.path) {
            try fileManager.removeItem(at: destination)
        }
        try fileManager.copyItem(at: fileURL, to: destination)
    }

    public func listBackups(for project: UDaProject) async throws -> [UDaRemoteBackup] {
        let fileManager = FileManager.default
        let directory = projectDirectory(for: project)
        guard fileManager.fileExists(atPath: directory.path) else { return [] }
        let urls = try fileManager.contentsOfDirectory(
            at: directory,
            includingPropertiesForKeys: [.contentModificationDateKey, .fileSizeKey, .isRegularFileKey],
            options: [.skipsHiddenFiles]
        )
        return urls.compactMap { url -> UDaRemoteBackup? in
            guard UDaBackupNaming.isBackupFile(url.lastPathComponent) else { return nil }
            let values = try? url.resourceValues(forKeys: [.contentModificationDateKey, .fileSizeKey, .isRegularFileKey])
            guard values?.isRegularFile != false else { return nil }
            let date = values?.contentModificationDate ?? UDaBackupNaming.date(fromBackupFileName: url.lastPathComponent) ?? .distantPast
            return UDaRemoteBackup(
                id: url.path,
                fileName: url.lastPathComponent,
                modifiedAt: date,
                byteSize: Int64(values?.fileSize ?? 0)
            )
        }
    }

    public func download(_ backup: UDaRemoteBackup, to destinationURL: URL) async throws {
        let fileManager = FileManager.default
        try fileManager.createDirectory(
            at: destinationURL.deletingLastPathComponent(),
            withIntermediateDirectories: true
        )
        if fileManager.fileExists(atPath: destinationURL.path) {
            try fileManager.removeItem(at: destinationURL)
        }
        try fileManager.copyItem(at: URL(fileURLWithPath: backup.id), to: destinationURL)
    }

    public func delete(_ backup: UDaRemoteBackup) async throws {
        let fileManager = FileManager.default
        guard fileManager.fileExists(atPath: backup.id) else { return }
        try fileManager.removeItem(atPath: backup.id)
    }
}
