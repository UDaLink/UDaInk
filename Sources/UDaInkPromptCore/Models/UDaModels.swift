import Foundation

// MARK: - 章节状态

public enum UDaChapterStatus: String, Codable, CaseIterable, Equatable {
    case draft
    case outlining
    case writing
    case done

    public var displayName: String {
        switch self {
        case .draft: return "草稿"
        case .outlining: return "大纲"
        case .writing: return "撰写中"
        case .done: return "完成"
        }
    }
}

// MARK: - 作品结构

public struct UDaProject: Codable, Identifiable, Equatable {
    public var id: UUID
    public var title: String
    public var author: String
    public var genre: String
    public var createdAt: Date
    public var updatedAt: Date
    public var globalPrompt: String
    public var defaultModelProfileID: UUID?
    public var taskTemplates: [UDaTaskTemplate]
    public var volumes: [UDaVolume]
    public var numberingMode: UDaNumberingMode

    public init(
        id: UUID = UUID(),
        title: String,
        author: String = "",
        genre: String = "仙侠",
        createdAt: Date = Date(),
        updatedAt: Date = Date(),
        globalPrompt: String = "",
        defaultModelProfileID: UUID? = nil,
        taskTemplates: [UDaTaskTemplate] = [],
        volumes: [UDaVolume] = [],
        numberingMode: UDaNumberingMode = .hierarchical
    ) {
        self.id = id
        self.title = title
        self.author = author
        self.genre = genre
        self.createdAt = createdAt
        self.updatedAt = updatedAt
        self.globalPrompt = globalPrompt
        self.defaultModelProfileID = defaultModelProfileID
        self.taskTemplates = taskTemplates
        self.volumes = volumes
        self.numberingMode = numberingMode
    }

    private enum CodingKeys: String, CodingKey {
        case id, title, author, genre, createdAt, updatedAt, globalPrompt
        case defaultModelProfileID, taskTemplates, volumes, numberingMode
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        id = try container.decode(UUID.self, forKey: .id)
        title = try container.decode(String.self, forKey: .title)
        author = try container.decodeIfPresent(String.self, forKey: .author) ?? ""
        genre = try container.decodeIfPresent(String.self, forKey: .genre) ?? "仙侠"
        createdAt = try container.decodeIfPresent(Date.self, forKey: .createdAt) ?? Date()
        updatedAt = try container.decodeIfPresent(Date.self, forKey: .updatedAt) ?? Date()
        globalPrompt = try container.decodeIfPresent(String.self, forKey: .globalPrompt) ?? ""
        defaultModelProfileID = try container.decodeIfPresent(UUID.self, forKey: .defaultModelProfileID)
        taskTemplates = try container.decodeIfPresent([UDaTaskTemplate].self, forKey: .taskTemplates) ?? []
        volumes = try container.decodeIfPresent([UDaVolume].self, forKey: .volumes) ?? []
        numberingMode = try container.decodeIfPresent(UDaNumberingMode.self, forKey: .numberingMode) ?? .hierarchical
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(id, forKey: .id)
        try container.encode(title, forKey: .title)
        try container.encode(author, forKey: .author)
        try container.encode(genre, forKey: .genre)
        try container.encode(createdAt, forKey: .createdAt)
        try container.encode(updatedAt, forKey: .updatedAt)
        try container.encode(globalPrompt, forKey: .globalPrompt)
        try container.encodeIfPresent(defaultModelProfileID, forKey: .defaultModelProfileID)
        try container.encode(taskTemplates, forKey: .taskTemplates)
        try container.encode(volumes, forKey: .volumes)
        try container.encode(numberingMode, forKey: .numberingMode)
    }
}

public struct UDaPart: Codable, Identifiable, Equatable {
    public var id: UUID
    public var title: String
    public var summary: String
    public var outline: String
    public var prompt: String
    public var modelProfileID: UUID?
    public var chapters: [UDaChapter]
    public var isNumbered: Bool

    public init(
        id: UUID = UUID(),
        title: String,
        summary: String = "",
        outline: String = "",
        prompt: String = "",
        modelProfileID: UUID? = nil,
        chapters: [UDaChapter] = [],
        isNumbered: Bool = true
    ) {
        self.id = id
        self.title = title
        self.summary = summary
        self.outline = outline
        self.prompt = prompt
        self.modelProfileID = modelProfileID
        self.chapters = chapters
        self.isNumbered = isNumbered
    }

    private enum CodingKeys: String, CodingKey {
        case id, title, summary, outline, prompt, modelProfileID, chapters, isNumbered
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        id = try container.decode(UUID.self, forKey: .id)
        title = try container.decode(String.self, forKey: .title)
        summary = try container.decodeIfPresent(String.self, forKey: .summary) ?? ""
        outline = try container.decodeIfPresent(String.self, forKey: .outline) ?? ""
        prompt = try container.decodeIfPresent(String.self, forKey: .prompt) ?? ""
        modelProfileID = try container.decodeIfPresent(UUID.self, forKey: .modelProfileID)
        chapters = try container.decodeIfPresent([UDaChapter].self, forKey: .chapters) ?? []
        isNumbered = try container.decodeIfPresent(Bool.self, forKey: .isNumbered) ?? true
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(id, forKey: .id)
        try container.encode(title, forKey: .title)
        try container.encode(summary, forKey: .summary)
        try container.encode(outline, forKey: .outline)
        try container.encode(prompt, forKey: .prompt)
        try container.encodeIfPresent(modelProfileID, forKey: .modelProfileID)
        try container.encode(chapters, forKey: .chapters)
        try container.encode(isNumbered, forKey: .isNumbered)
    }
}

public struct UDaVolume: Codable, Identifiable, Equatable {
    public var id: UUID
    public var title: String
    public var outline: String
    public var prompt: String
    public var modelProfileID: UUID?
    public var parts: [UDaPart]
    public var isNumbered: Bool

    /// 卷内所有篇的章节，按篇顺序展开；编号与“上一章”也按这个顺序计算。
    public var chapters: [UDaChapter] {
        parts.flatMap(\.chapters)
    }

    public var allChapters: [UDaChapter] {
        chapters
    }

    public init(
        id: UUID = UUID(),
        title: String,
        outline: String = "",
        prompt: String = "",
        modelProfileID: UUID? = nil,
        parts: [UDaPart] = [],
        isNumbered: Bool = true
    ) {
        self.id = id
        self.title = title
        self.outline = outline
        self.prompt = prompt
        self.modelProfileID = modelProfileID
        self.parts = parts
        self.isNumbered = isNumbered
    }

    /// 兼容旧调用点与旧结构：没有篇时，把章节放进默认“第1篇”。
    public init(
        id: UUID = UUID(),
        title: String,
        outline: String = "",
        prompt: String = "",
        modelProfileID: UUID? = nil,
        chapters: [UDaChapter]
    ) {
        self.init(
            id: id,
            title: title,
            outline: outline,
            prompt: prompt,
            modelProfileID: modelProfileID,
            parts: chapters.isEmpty ? [] : [UDaPart(title: "第1篇", chapters: chapters)]
        )
    }

    private enum CodingKeys: String, CodingKey {
        case id, title, outline, prompt, modelProfileID, parts, chapters, isNumbered
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        id = try container.decode(UUID.self, forKey: .id)
        title = try container.decode(String.self, forKey: .title)
        outline = try container.decodeIfPresent(String.self, forKey: .outline) ?? ""
        prompt = try container.decodeIfPresent(String.self, forKey: .prompt) ?? ""
        modelProfileID = try container.decodeIfPresent(UUID.self, forKey: .modelProfileID)
        isNumbered = try container.decodeIfPresent(Bool.self, forKey: .isNumbered) ?? true

        let decodedParts = try container.decodeIfPresent([UDaPart].self, forKey: .parts) ?? []
        let legacyChapters = try container.decodeIfPresent([UDaChapter].self, forKey: .chapters) ?? []
        if !decodedParts.isEmpty {
            parts = decodedParts
        } else if !legacyChapters.isEmpty {
            parts = [UDaPart(title: "第1篇", chapters: legacyChapters)]
        } else {
            parts = []
        }
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(id, forKey: .id)
        try container.encode(title, forKey: .title)
        try container.encode(outline, forKey: .outline)
        try container.encode(prompt, forKey: .prompt)
        try container.encodeIfPresent(modelProfileID, forKey: .modelProfileID)
        try container.encode(parts, forKey: .parts)
        try container.encode(isNumbered, forKey: .isNumbered)
    }
}

public struct UDaChapter: Codable, Identifiable, Equatable {
    public var id: UUID
    public var title: String
    public var summary: String
    public var outline: String
    public var content: String
    public var prompt: String
    public var modelProfileID: UUID?
    public var status: UDaChapterStatus
    public var updatedAt: Date
    public var isNumbered: Bool

    public init(
        id: UUID = UUID(),
        title: String,
        summary: String = "",
        outline: String = "",
        content: String = "",
        prompt: String = "",
        modelProfileID: UUID? = nil,
        status: UDaChapterStatus = .draft,
        updatedAt: Date = Date(),
        isNumbered: Bool = true
    ) {
        self.id = id
        self.title = title
        self.summary = summary
        self.outline = outline
        self.content = content
        self.prompt = prompt
        self.modelProfileID = modelProfileID
        self.status = status
        self.updatedAt = updatedAt
        self.isNumbered = isNumbered
    }

    private enum CodingKeys: String, CodingKey {
        case id, title, summary, outline, content, prompt, modelProfileID, status, updatedAt, isNumbered
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        id = try container.decode(UUID.self, forKey: .id)
        title = try container.decode(String.self, forKey: .title)
        summary = try container.decodeIfPresent(String.self, forKey: .summary) ?? ""
        outline = try container.decodeIfPresent(String.self, forKey: .outline) ?? ""
        content = try container.decodeIfPresent(String.self, forKey: .content) ?? ""
        prompt = try container.decodeIfPresent(String.self, forKey: .prompt) ?? ""
        modelProfileID = try container.decodeIfPresent(UUID.self, forKey: .modelProfileID)
        status = try container.decodeIfPresent(UDaChapterStatus.self, forKey: .status) ?? .draft
        updatedAt = try container.decodeIfPresent(Date.self, forKey: .updatedAt) ?? Date()
        isNumbered = try container.decodeIfPresent(Bool.self, forKey: .isNumbered) ?? true
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(id, forKey: .id)
        try container.encode(title, forKey: .title)
        try container.encode(summary, forKey: .summary)
        try container.encode(outline, forKey: .outline)
        try container.encode(content, forKey: .content)
        try container.encode(prompt, forKey: .prompt)
        try container.encodeIfPresent(modelProfileID, forKey: .modelProfileID)
        try container.encode(status, forKey: .status)
        try container.encode(updatedAt, forKey: .updatedAt)
        try container.encode(isNumbered, forKey: .isNumbered)
    }

    /// 最后一小段正文，用作下一章生成的上下文变量。
    public var tail: String {
        let trimmed = content.trimmingCharacters(in: .whitespacesAndNewlines)
        guard trimmed.count > 120 else { return trimmed }
        return String(trimmed.suffix(120))
    }
}

// MARK: - 提示词资产

public enum UDaAssetKind: String, Codable, CaseIterable, Equatable {
    case text
    case character

    public var displayName: String {
        switch self {
        case .text: return "设定资产"
        case .character: return "角色卡"
        }
    }
}

public struct UDaCharacterProfile: Codable, Equatable {
    public var displayName: String
    public var modelProfileID: UUID?

    public init(displayName: String, modelProfileID: UUID? = nil) {
        self.displayName = displayName
        self.modelProfileID = modelProfileID
    }
}

public struct UDaAssetVersion: Codable, Identifiable, Equatable {
    public var id: UUID
    public var content: String
    public var savedAt: Date
    public var note: String

    public init(id: UUID = UUID(), content: String, savedAt: Date = Date(), note: String = "") {
        self.id = id
        self.content = content
        self.savedAt = savedAt
        self.note = note
    }
}

public struct UDaAsset: Codable, Identifiable, Equatable {
    public var id: UUID
    public var title: String
    public var category: String
    public var kind: UDaAssetKind
    public var content: String
    public var isFrozen: Bool
    public var versions: [UDaAssetVersion]
    public var character: UDaCharacterProfile?
    public var createdAt: Date
    public var updatedAt: Date

    public init(
        id: UUID = UUID(),
        title: String,
        category: String = "未分类",
        kind: UDaAssetKind = .text,
        content: String = "",
        isFrozen: Bool = false,
        versions: [UDaAssetVersion] = [],
        character: UDaCharacterProfile? = nil,
        createdAt: Date = Date(),
        updatedAt: Date = Date()
    ) {
        self.id = id
        self.title = title
        self.category = category
        self.kind = kind
        self.content = content
        self.isFrozen = isFrozen
        self.versions = versions
        self.character = character
        self.createdAt = createdAt
        self.updatedAt = updatedAt
    }

    /// 用于提示词内引用的文本块。
    public var promptBlock: String {
        var header = "【设定资产：\(title)"
        if !category.isEmpty { header += "｜\(category)" }
        header += "｜ID:\(id.uuidString)】"
        return "\(header)\n\(content)"
    }
}

// MARK: - 任务模板

public enum UDaTaskKind: String, Codable, CaseIterable, Identifiable, Equatable {
    case assetDraft
    case volumeOutline
    case partOutline
    case partDirectory
    case chapterCatalog
    case chapterOutline
    case prose
    case characterTurn
    case directorScene

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .assetDraft: return "资产初稿"
        case .volumeOutline: return "卷大纲"
        case .partOutline: return "篇大纲"
        case .partDirectory: return "篇目录"
        case .chapterCatalog: return "章节目录"
        case .chapterOutline: return "章大纲"
        case .prose: return "正文"
        case .characterTurn: return "角色发言"
        case .directorScene: return "导演旁白"
        }
    }

    public var isRoleplayTask: Bool {
        self == .characterTurn || self == .directorScene
    }
}

public struct UDaTaskTemplate: Codable, Identifiable, Equatable {
    public var id: UUID
    public var kind: UDaTaskKind
    public var name: String
    public var prompt: String
    public var modelProfileID: UUID?

    public init(
        id: UUID = UUID(),
        kind: UDaTaskKind,
        name: String,
        prompt: String,
        modelProfileID: UUID? = nil
    ) {
        self.id = id
        self.kind = kind
        self.name = name
        self.prompt = prompt
        self.modelProfileID = modelProfileID
    }
}

// MARK: - 演绎室

public enum UDaTranscriptKind: String, Codable, Equatable {
    case director
    case character
}

public struct UDaTranscriptEntry: Codable, Identifiable, Equatable {
    public var id: UUID
    public var kind: UDaTranscriptKind
    public var speakerName: String
    public var text: String
    public var characterAssetID: UUID?
    public var createdAt: Date

    public init(
        id: UUID = UUID(),
        kind: UDaTranscriptKind,
        speakerName: String,
        text: String,
        characterAssetID: UUID? = nil,
        createdAt: Date = Date()
    ) {
        self.id = id
        self.kind = kind
        self.speakerName = speakerName
        self.text = text
        self.characterAssetID = characterAssetID
        self.createdAt = createdAt
    }
}

public struct UDaRoleplaySession: Codable, Identifiable, Equatable {
    public var id: UUID
    public var title: String
    public var scene: String
    public var directorProfileID: UUID?
    public var characterAssetIDs: [UUID]
    public var transcript: [UDaTranscriptEntry]
    public var createdAt: Date
    public var updatedAt: Date

    public init(
        id: UUID = UUID(),
        title: String,
        scene: String = "",
        directorProfileID: UUID? = nil,
        characterAssetIDs: [UUID] = [],
        transcript: [UDaTranscriptEntry] = [],
        createdAt: Date = Date(),
        updatedAt: Date = Date()
    ) {
        self.id = id
        self.title = title
        self.scene = scene
        self.directorProfileID = directorProfileID
        self.characterAssetIDs = characterAssetIDs
        self.transcript = transcript
        self.createdAt = createdAt
        self.updatedAt = updatedAt
    }
}

// MARK: - 项目文档

public struct UDaProjectDocument: Equatable {
    public var project: UDaProject
    public var assets: [UDaAsset]
    public var sessions: [UDaRoleplaySession]
    public var url: URL?

    public init(
        project: UDaProject,
        assets: [UDaAsset] = [],
        sessions: [UDaRoleplaySession] = [],
        url: URL? = nil
    ) {
        self.project = project
        self.assets = assets
        self.sessions = sessions
        self.url = url
    }

    // 常用查询
    public func volume(with id: UUID) -> UDaVolume? {
        project.volumes.first { $0.id == id }
    }

    public func chapter(with id: UUID) -> UDaChapter? {
        for volume in project.volumes {
            for part in volume.parts {
                if let chapter = part.chapters.first(where: { $0.id == id }) {
                    return chapter
                }
            }
        }
        return nil
    }

    public func part(with id: UUID) -> UDaPart? {
        for volume in project.volumes {
            if let part = volume.parts.first(where: { $0.id == id }) {
                return part
            }
        }
        return nil
    }

    public func volumeContaining(partID: UUID) -> UDaVolume? {
        project.volumes.first { $0.parts.contains(where: { $0.id == partID }) }
    }

    public func partContaining(chapterID: UUID) -> UDaPart? {
        for volume in project.volumes {
            if let part = volume.parts.first(where: { $0.chapters.contains(where: { $0.id == chapterID }) }) {
                return part
            }
        }
        return nil
    }

    public func volumeContaining(chapterID: UUID) -> UDaVolume? {
        project.volumes.first { volume in
            volume.parts.contains { $0.chapters.contains(where: { $0.id == chapterID }) }
        }
    }

    public func asset(with id: UUID) -> UDaAsset? {
        assets.first { $0.id == id }
    }

    public func session(with id: UUID) -> UDaRoleplaySession? {
        sessions.first { $0.id == id }
    }

    public func template(for kind: UDaTaskKind) -> UDaTaskTemplate? {
        project.taskTemplates.first { $0.kind == kind }
    }
}

// MARK: - 模型配置

public struct UDaProviderConfig: Codable, Identifiable, Equatable {
    public var id: UUID
    public var name: String
    public var baseURL: String
    public var createdAt: Date

    public init(
        id: UUID = UUID(),
        name: String,
        baseURL: String,
        createdAt: Date = Date()
    ) {
        self.id = id
        self.name = name
        self.baseURL = baseURL
        self.createdAt = createdAt
    }
}

public struct UDaModelProfile: Codable, Identifiable, Equatable {
    public var id: UUID
    public var name: String
    public var providerID: UUID
    public var model: String
    public var temperature: Double
    public var maxTokens: Int

    public init(
        id: UUID = UUID(),
        name: String,
        providerID: UUID,
        model: String,
        temperature: Double = 0.8,
        maxTokens: Int = 8192
    ) {
        self.id = id
        self.name = name
        self.providerID = providerID
        self.model = model
        self.temperature = temperature
        self.maxTokens = maxTokens
    }
}

public struct UDaAppSettings: Codable, Equatable {
    public var providers: [UDaProviderConfig]
    public var models: [UDaModelProfile]
    public var defaultModelID: UUID?
    public var recentProjects: [String]
    /// 可选以兼容旧版 settings.json；读取时用 `backupConfiguration` 取默认值。
    public var backup: UDaBackupSettings?
    /// SMTP 配置不含密码；密码存钥匙串。
    public var smtp: UDaSMTPMailSettings?

    public init(
        providers: [UDaProviderConfig] = [],
        models: [UDaModelProfile] = [],
        defaultModelID: UUID? = nil,
        recentProjects: [String] = [],
        backup: UDaBackupSettings? = nil,
        smtp: UDaSMTPMailSettings? = nil
    ) {
        self.providers = providers
        self.models = models
        self.defaultModelID = defaultModelID
        self.recentProjects = recentProjects
        self.backup = backup
        self.smtp = smtp
    }

    public func provider(for model: UDaModelProfile) -> UDaProviderConfig? {
        providers.first { $0.id == model.providerID }
    }

    public func model(with id: UUID?) -> UDaModelProfile? {
        guard let id else { return nil }
        return models.first { $0.id == id }
    }
}

// MARK: - 默认目录（固定 ID，便于 Keychain 预置与示例项目对齐）

public enum UDaDefaultCatalog {
    public static let deepSeekProviderID = UUID(uuidString: "8F0C2A61-3B7D-4A9E-9C41-1D2E3F4A5B60")!
    public static let deepSeekFlashModelID = UUID(uuidString: "A1B2C3D4-E5F6-4A7B-8C9D-0E1F2A3B4C5D")!
    public static let deepSeekProModelID = UUID(uuidString: "B2C3D4E5-F6A7-4B8C-9D0E-1F2A3B4C5D6E")!
    public static let ollamaProviderID = UUID(uuidString: "C3D4E5F6-A7B8-4C9D-8E1F-2A3B4C5D6E7F")!
    public static let ollamaModelID = UUID(uuidString: "D4E5F6A7-B8C9-4D0E-9F2A-3B4C5D6E7F80")!

    public static func settings() -> UDaAppSettings {
        let deepSeek = UDaProviderConfig(
            id: deepSeekProviderID,
            name: "DeepSeek",
            baseURL: "https://api.deepseek.com/v1"
        )
        let ollama = UDaProviderConfig(
            id: ollamaProviderID,
            name: "Ollama（本地）",
            baseURL: "http://localhost:11434/v1"
        )
        let flash = UDaModelProfile(
            id: deepSeekFlashModelID,
            name: "DeepSeek Flash",
            providerID: deepSeekProviderID,
            model: "deepseek-flash",
            temperature: 0.8,
            maxTokens: 8192
        )
        let pro = UDaModelProfile(
            id: deepSeekProModelID,
            name: "DeepSeek V4 Pro",
            providerID: deepSeekProviderID,
            model: "deepseek-v4-pro",
            temperature: 0.7,
            maxTokens: 8192
        )
        let llama = UDaModelProfile(
            id: ollamaModelID,
            name: "Ollama · llama3.1",
            providerID: ollamaProviderID,
            model: "llama3.1",
            temperature: 0.8,
            maxTokens: 4096
        )
        return UDaAppSettings(
            providers: [deepSeek, ollama],
            models: [flash, pro, llama],
            defaultModelID: deepSeekFlashModelID,
            recentProjects: []
        )
    }
}
