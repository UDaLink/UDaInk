import Foundation
import UDaInkPromptCore

/// 应用级设置（服务商、模型档案、默认模型、最近项目）。
/// 路径：~/Library/Application Support/UDaInkPrompt/settings.json
public final class UDaSettingsStore {
    public let directoryURL: URL
    public let fileURL: URL

    public init(directoryURL: URL? = nil) {
        let base = directoryURL ?? FileManager.default
            .homeDirectoryForCurrentUser
            .appendingPathComponent("Library/Application Support/UDaInkPrompt", isDirectory: true)
        self.directoryURL = base
        self.fileURL = base.appendingPathComponent("settings.json")
    }

    public func load() -> UDaAppSettings {
        let fileManager = FileManager.default
        if !fileManager.fileExists(atPath: directoryURL.path) {
            try? fileManager.createDirectory(at: directoryURL, withIntermediateDirectories: true)
        }
        guard let data = try? Data(contentsOf: fileURL),
              let settings = try? Self.decoder.decode(UDaAppSettings.self, from: data) else {
            let defaults = UDaDefaultCatalog.settings()
            try? save(defaults)
            return defaults
        }
        return settings
    }

    public func save(_ settings: UDaAppSettings) throws {
        try FileManager.default.createDirectory(at: directoryURL, withIntermediateDirectories: true)
        let data = try Self.encoder.encode(settings)
        try data.write(to: fileURL, options: .atomic)
    }

    private static let encoder: JSONEncoder = {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
        encoder.dateEncodingStrategy = .iso8601
        return encoder
    }()

    private static let decoder: JSONDecoder = {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return decoder
    }()
}
