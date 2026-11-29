import Foundation

/// 应用创建新项目时的默认位置。
/// 默认不是直接放在 `~/Documents`，而是统一放在 `~/Documents/UDaInk`，
/// 避免所有 `.udaink` 项目散落在文稿根目录。
public enum UDaProjectLocations {
    public static let defaultFolderName = "UDaInk"

    /// 返回默认项目目录，并尽最大努力创建它。
    /// - Parameters:
    ///   - documentsURL: 用于测试注入；传 nil 时使用当前用户的文稿目录。
    ///   - fileManager: 用于测试注入。
    public static func defaultProjectDirectory(
        documentsURL: URL? = nil,
        fileManager: FileManager = .default
    ) -> URL {
        let documents = documentsURL
            ?? fileManager.urls(for: .documentDirectory, in: .userDomainMask).first
            ?? fileManager.homeDirectoryForCurrentUser.appendingPathComponent("Documents", isDirectory: true)
        let directory = documents.appendingPathComponent(defaultFolderName, isDirectory: true)
        if !fileManager.fileExists(atPath: directory.path) {
            try? fileManager.createDirectory(at: directory, withIntermediateDirectories: true)
        }
        return directory
    }
}
