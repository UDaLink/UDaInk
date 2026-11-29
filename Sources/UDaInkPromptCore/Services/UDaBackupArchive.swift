import Foundation

public enum UDaBackupArchiveError: LocalizedError {
    case commandFailed(String)
    case noProjectFound(String)

    public var errorDescription: String? {
        switch self {
        case .commandFailed(let message): return "项目打包失败：\(message)"
        case .noProjectFound(let path): return "压缩包里没有找到 .udaink 项目：\(path)"
        }
    }
}

/// 使用 macOS 自带的 ditto 打包/解包 `.udaink` 纯文本包，避免把 zip 结构写进业务代码。
public enum UDaBackupArchive {
    public static func zip(projectURL: URL, to zipURL: URL) throws {
        let fileManager = FileManager.default
        try? fileManager.removeItem(at: zipURL)
        try run(
            executable: "/usr/bin/ditto",
            arguments: ["-c", "-k", "--sequesterRsrc", "--keepParent", projectURL.path, zipURL.path]
        )
        guard fileManager.fileExists(atPath: zipURL.path) else {
            throw UDaBackupArchiveError.commandFailed("ditto 没有生成压缩包")
        }
    }

    public static func unzip(zipURL: URL, to destinationDirectory: URL) throws {
        let fileManager = FileManager.default
        try fileManager.createDirectory(at: destinationDirectory, withIntermediateDirectories: true)
        try run(
            executable: "/usr/bin/ditto",
            arguments: ["-x", "-k", zipURL.path, destinationDirectory.path]
        )
    }

    /// 返回解压后包含 project.json 的 `.udaink` 根目录。
    public static func projectRoot(in directory: URL) throws -> URL {
        let fileManager = FileManager.default
        let direct = directory.appendingPathComponent(UDaProjectStore.projectFileName)
        if fileManager.fileExists(atPath: direct.path) {
            return directory
        }
        let children = try fileManager.contentsOfDirectory(
            at: directory,
            includingPropertiesForKeys: [.isDirectoryKey],
            options: [.skipsHiddenFiles]
        )
        for child in children {
            var isDirectory: ObjCBool = false
            guard fileManager.fileExists(atPath: child.path, isDirectory: &isDirectory), isDirectory.boolValue else {
                continue
            }
            if fileManager.fileExists(atPath: child.appendingPathComponent(UDaProjectStore.projectFileName).path) {
                return child
            }
        }
        throw UDaBackupArchiveError.noProjectFound(directory.path)
    }

    private static func run(executable: String, arguments: [String]) throws {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: executable)
        process.arguments = arguments
        let pipe = Pipe()
        process.standardError = pipe
        process.standardOutput = pipe
        do {
            try process.run()
        } catch {
            throw UDaBackupArchiveError.commandFailed(error.localizedDescription)
        }
        process.waitUntilExit()
        let output = String(data: pipe.fileHandleForReading.readDataToEndOfFile(), encoding: .utf8) ?? ""
        guard process.terminationStatus == 0 else {
            throw UDaBackupArchiveError.commandFailed(output.trimmingCharacters(in: .whitespacesAndNewlines))
        }
    }
}
