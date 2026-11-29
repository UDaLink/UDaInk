import Foundation

public enum UDaProjectStoreError: LocalizedError {
    case notAProject(String)
    case alreadyExists(String)
    case missingProjectFile(String)
    case invalidProjectFile(String)

    public var errorDescription: String? {
        switch self {
        case .notAProject(let path):
            return "所选文件夹不是 UDaInkPrompt 项目：\(path)"
        case .alreadyExists(let path):
            return "目标位置已存在同名项目：\(path)"
        case .missingProjectFile(let path):
            return "缺少 project.json：\(path)"
        case .invalidProjectFile(let detail):
            return "项目文件损坏：\(detail)"
        }
    }
}

/// `.udaink` 项目包读写。
///
/// 目录结构（纯 JSON + Markdown，无私有二进制）：
/// ```
/// 作品.udaink/
/// ├── project.json                  # 结构、元数据、任务模板、资产/版本索引
/// ├── prompts/global.md             # 全局提示词
/// ├── assets/<id>/content.md        # 资产正文
/// ├── assets/<id>/versions/<id>.md  # 固化历史快照
/// ├── volumes/<id>/outline.md       # 卷大纲
/// ├── volumes/<id>/prompt.md        # 卷提示词
/// ├── volumes/<id>/parts/<id>/summary.md
/// ├── volumes/<id>/chapters/<id>/summary.md
/// ├── volumes/<id>/chapters/<id>/outline.md
/// ├── volumes/<id>/chapters/<id>/prompt.md
/// ├── volumes/<id>/chapters/<id>/content.md
/// └── sessions/<id>.json            # 演绎室会话
/// ```
public enum UDaProjectStore {
    public static let fileExtension = "udaink"
    public static let projectFileName = "project.json"

    // MARK: - 创建

    public static func create(
        at url: URL,
        title: String,
        author: String = "",
        genre: String = "仙侠"
    ) throws -> UDaProjectDocument {
        let fileManager = FileManager.default
        if fileManager.fileExists(atPath: url.appendingPathComponent(projectFileName).path) {
            throw UDaProjectStoreError.alreadyExists(url.path)
        }
        try fileManager.createDirectory(at: url, withIntermediateDirectories: true)

        let firstChapter = UDaChapter(title: "")
        let firstPart = UDaPart(title: "", chapters: [firstChapter])
        let firstVolume = UDaVolume(title: "", parts: [firstPart])
        let project = UDaProject(
            title: title,
            author: author,
            genre: genre,
            globalPrompt: UDaTaskDefaults.globalPrompt,
            taskTemplates: UDaTaskDefaults.templates(),
            volumes: [firstVolume],
            numberingMode: .hierarchical
        )
        let document = UDaProjectDocument(project: project, assets: [], sessions: [], url: url)
        try save(document, to: url)
        return document
    }

    // MARK: - 读取

    public static func load(from url: URL) throws -> UDaProjectDocument {
        let fileManager = FileManager.default
        var isDirectory: ObjCBool = false
        guard fileManager.fileExists(atPath: url.path, isDirectory: &isDirectory), isDirectory.boolValue else {
            throw UDaProjectStoreError.notAProject(url.path)
        }
        let metaURL = url.appendingPathComponent(projectFileName)
        guard fileManager.fileExists(atPath: metaURL.path) else {
            throw UDaProjectStoreError.missingProjectFile(url.path)
        }

        let meta: UDaProjectMetaFile
        do {
            let data = try Data(contentsOf: metaURL)
            meta = try decoder.decode(UDaProjectMetaFile.self, from: data)
        } catch {
            throw UDaProjectStoreError.invalidProjectFile(error.localizedDescription)
        }

        let globalPrompt = readText(url.appendingPathComponent("prompts/global.md"))

        var volumes: [UDaVolume] = []
        for volumeMeta in meta.volumes {
            let volumeURL = url.appendingPathComponent("volumes/\(volumeMeta.id.uuidString)")
            let outline = readText(volumeURL.appendingPathComponent("outline.md"))
            let prompt = readText(volumeURL.appendingPathComponent("prompt.md"))

            func readChapters(_ chapterMetas: [UDaChapterMetaFile]) -> [UDaChapter] {
                chapterMetas.map { chapterMeta in
                    let chapterURL = volumeURL.appendingPathComponent("chapters/\(chapterMeta.id.uuidString)")
                    return UDaChapter(
                        id: chapterMeta.id,
                        title: chapterMeta.title,
                        summary: readText(chapterURL.appendingPathComponent("summary.md")),
                        outline: readText(chapterURL.appendingPathComponent("outline.md")),
                        content: readText(chapterURL.appendingPathComponent("content.md")),
                        prompt: readText(chapterURL.appendingPathComponent("prompt.md")),
                        modelProfileID: chapterMeta.modelProfileID,
                        status: chapterMeta.status,
                        updatedAt: chapterMeta.updatedAt,
                        isNumbered: chapterMeta.isNumbered ?? true
                    )
                }
            }

            let parts: [UDaPart]
            if let partMetas = volumeMeta.parts, !partMetas.isEmpty {
                parts = partMetas.map { partMeta in
                    let partURL = volumeURL.appendingPathComponent("parts/\(partMeta.id.uuidString)")
                    return UDaPart(
                        id: partMeta.id,
                        title: partMeta.title,
                        summary: readText(partURL.appendingPathComponent("summary.md")),
                        outline: readText(partURL.appendingPathComponent("outline.md")),
                        prompt: readText(partURL.appendingPathComponent("prompt.md")),
                        modelProfileID: partMeta.modelProfileID,
                        chapters: readChapters(partMeta.chapters),
                        isNumbered: partMeta.isNumbered ?? true
                    )
                }
            } else if let legacyChapters = volumeMeta.chapters, !legacyChapters.isEmpty {
                // 旧项目：卷直接挂章。自动收进该卷的“第1篇”，不改变章节标题和顺序。
                parts = [UDaPart(title: "", chapters: readChapters(legacyChapters))]
            } else {
                parts = []
            }

            volumes.append(UDaVolume(
                id: volumeMeta.id,
                title: volumeMeta.title,
                outline: outline,
                prompt: prompt,
                modelProfileID: volumeMeta.modelProfileID,
                parts: parts,
                isNumbered: volumeMeta.isNumbered ?? true
            ))
        }

        var assets: [UDaAsset] = []
        for assetMeta in meta.assets {
            let assetURL = url.appendingPathComponent("assets/\(assetMeta.id.uuidString)")
            let content = readText(assetURL.appendingPathComponent("content.md"))
            var versions: [UDaAssetVersion] = []
            for versionMeta in assetMeta.versions {
                let versionURL = assetURL.appendingPathComponent("versions/\(versionMeta.id.uuidString).md")
                versions.append(UDaAssetVersion(
                    id: versionMeta.id,
                    content: readText(versionURL),
                    savedAt: versionMeta.savedAt,
                    note: versionMeta.note
                ))
            }
            assets.append(UDaAsset(
                id: assetMeta.id,
                title: assetMeta.title,
                category: assetMeta.category,
                kind: assetMeta.kind,
                content: content,
                isFrozen: assetMeta.isFrozen,
                versions: versions,
                character: assetMeta.character,
                createdAt: assetMeta.createdAt,
                updatedAt: assetMeta.updatedAt
            ))
        }

        var sessions: [UDaRoleplaySession] = []
        let sessionsURL = url.appendingPathComponent("sessions")
        if let fileNames = try? fileManager.contentsOfDirectory(atPath: sessionsURL.path) {
            for fileName in fileNames where fileName.hasSuffix(".json") {
                let sessionURL = sessionsURL.appendingPathComponent(fileName)
                if let data = try? Data(contentsOf: sessionURL),
                   let session = try? decoder.decode(UDaRoleplaySession.self, from: data) {
                    sessions.append(session)
                }
            }
        }
        sessions.sort { $0.createdAt < $1.createdAt }

        var taskTemplates = meta.taskTemplates
        for preset in UDaTaskDefaults.templates() where !taskTemplates.contains(where: { $0.kind == preset.kind }) {
            taskTemplates.append(preset)
        }
        // 旧项目的默认“章节目录”仍写着“本卷”；只在不曾被用户改写时更新为篇级文案。
        if let index = taskTemplates.firstIndex(where: { $0.kind == .chapterCatalog }),
           taskTemplates[index].prompt.trimmingCharacters(in: .whitespacesAndNewlines)
            == UDaTaskDefaults.legacyChapterCatalogPrompt.trimmingCharacters(in: .whitespacesAndNewlines),
           let partAware = UDaTaskDefaults.templates().first(where: { $0.kind == .chapterCatalog }) {
            taskTemplates[index].prompt = partAware.prompt
        }

        let project = UDaProject(
            id: meta.id,
            title: meta.title,
            author: meta.author,
            genre: meta.genre,
            createdAt: meta.createdAt,
            updatedAt: meta.updatedAt,
            globalPrompt: globalPrompt,
            defaultModelProfileID: meta.defaultModelProfileID,
            taskTemplates: taskTemplates,
            volumes: volumes,
            numberingMode: meta.numberingMode ?? .hierarchical
        )
        return UDaProjectDocument(project: project, assets: assets, sessions: sessions, url: url)
    }

    // MARK: - 写入

    public static func save(_ document: UDaProjectDocument) throws {
        guard let url = document.url else {
            throw UDaProjectStoreError.invalidProjectFile("document.url 为空")
        }
        try save(document, to: url)
    }

    public static func save(_ document: UDaProjectDocument, to url: URL) throws {
        let fileManager = FileManager.default
        guard fileManager.fileExists(atPath: url.path) else {
            throw UDaProjectStoreError.notAProject(url.path)
        }

        let meta = makeMeta(from: document)
        try ensureDirectory(url.appendingPathComponent("prompts"))
        try ensureDirectory(url.appendingPathComponent("assets"))
        try ensureDirectory(url.appendingPathComponent("volumes"))
        try ensureDirectory(url.appendingPathComponent("sessions"))

        let metaData = try encoder.encode(meta)
        try metaData.write(to: url.appendingPathComponent(projectFileName), options: .atomic)
        try writeText(document.project.globalPrompt, to: url.appendingPathComponent("prompts/global.md"))

        for volume in document.project.volumes {
            let volumeURL = url.appendingPathComponent("volumes/\(volume.id.uuidString)")
            try ensureDirectory(volumeURL)
            try ensureDirectory(volumeURL.appendingPathComponent("parts"))
            try writeText(volume.outline, to: volumeURL.appendingPathComponent("outline.md"))
            try writeText(volume.prompt, to: volumeURL.appendingPathComponent("prompt.md"))

            for part in volume.parts {
                let partURL = volumeURL.appendingPathComponent("parts/\(part.id.uuidString)")
                try ensureDirectory(partURL)
                try writeText(part.summary, to: partURL.appendingPathComponent("summary.md"))
                try writeText(part.outline, to: partURL.appendingPathComponent("outline.md"))
                try writeText(part.prompt, to: partURL.appendingPathComponent("prompt.md"))

                for chapter in part.chapters {
                    let chapterURL = volumeURL.appendingPathComponent("chapters/\(chapter.id.uuidString)")
                    try ensureDirectory(chapterURL)
                    try writeText(chapter.summary, to: chapterURL.appendingPathComponent("summary.md"))
                    try writeText(chapter.outline, to: chapterURL.appendingPathComponent("outline.md"))
                    try writeText(chapter.prompt, to: chapterURL.appendingPathComponent("prompt.md"))
                    try writeText(chapter.content, to: chapterURL.appendingPathComponent("content.md"))
                }
            }
        }

        for asset in document.assets {
            let assetURL = url.appendingPathComponent("assets/\(asset.id.uuidString)")
            try ensureDirectory(assetURL)
            try writeText(asset.content, to: assetURL.appendingPathComponent("content.md"))
            if !asset.versions.isEmpty {
                try ensureDirectory(assetURL.appendingPathComponent("versions"))
                for version in asset.versions {
                    try writeText(
                        version.content,
                        to: assetURL.appendingPathComponent("versions/\(version.id.uuidString).md")
                    )
                }
            }
        }

        for session in document.sessions {
            let data = try encoder.encode(session)
            try data.write(
                to: url.appendingPathComponent("sessions/\(session.id.uuidString).json"),
                options: .atomic
            )
        }
    }

    // MARK: - 内部工具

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

    private static func ensureDirectory(_ url: URL) throws {
        try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
    }

    private static func readText(_ url: URL) -> String {
        (try? String(contentsOf: url, encoding: .utf8)) ?? ""
    }

    private static func writeText(_ text: String, to url: URL) throws {
        try text.write(to: url, atomically: true, encoding: .utf8)
    }

    private static func makeMeta(from document: UDaProjectDocument) -> UDaProjectMetaFile {
        let volumeMetas = document.project.volumes.map { volume in
            UDaVolumeMetaFile(
                id: volume.id,
                title: volume.title,
                modelProfileID: volume.modelProfileID,
                parts: volume.parts.map { part in
                    UDaPartMetaFile(
                        id: part.id,
                        title: part.title,
                        modelProfileID: part.modelProfileID,
                        chapters: part.chapters.map { chapter in
                            UDaChapterMetaFile(
                                id: chapter.id,
                                title: chapter.title,
                                status: chapter.status,
                                modelProfileID: chapter.modelProfileID,
                                updatedAt: chapter.updatedAt,
                                isNumbered: chapter.isNumbered
                            )
                        },
                        isNumbered: part.isNumbered
                    )
                },
                chapters: nil,
                isNumbered: volume.isNumbered
            )
        }
        let assetMetas = document.assets.map { asset in
            UDaAssetMetaFile(
                id: asset.id,
                title: asset.title,
                category: asset.category,
                kind: asset.kind,
                isFrozen: asset.isFrozen,
                character: asset.character,
                createdAt: asset.createdAt,
                updatedAt: asset.updatedAt,
                versions: asset.versions.map { version in
                    UDaAssetVersionMetaFile(
                        id: version.id,
                        savedAt: version.savedAt,
                        note: version.note
                    )
                }
            )
        }
        return UDaProjectMetaFile(
            schemaVersion: 3,
            id: document.project.id,
            title: document.project.title,
            author: document.project.author,
            genre: document.project.genre,
            createdAt: document.project.createdAt,
            updatedAt: document.project.updatedAt,
            defaultModelProfileID: document.project.defaultModelProfileID,
            volumes: volumeMetas,
            assets: assetMetas,
            taskTemplates: document.project.taskTemplates,
            numberingMode: document.project.numberingMode
        )
    }
}

// MARK: - project.json 结构

struct UDaProjectMetaFile: Codable {
    var schemaVersion: Int
    var id: UUID
    var title: String
    var author: String
    var genre: String
    var createdAt: Date
    var updatedAt: Date
    var defaultModelProfileID: UUID?
    var volumes: [UDaVolumeMetaFile]
    var assets: [UDaAssetMetaFile]
    var taskTemplates: [UDaTaskTemplate]
    var numberingMode: UDaNumberingMode?
}

struct UDaPartMetaFile: Codable {
    var id: UUID
    var title: String
    var modelProfileID: UUID?
    var chapters: [UDaChapterMetaFile]
    var isNumbered: Bool?
}

struct UDaVolumeMetaFile: Codable {
    var id: UUID
    var title: String
    var modelProfileID: UUID?
    var parts: [UDaPartMetaFile]?
    var chapters: [UDaChapterMetaFile]?
    var isNumbered: Bool?
}

struct UDaChapterMetaFile: Codable {
    var id: UUID
    var title: String
    var status: UDaChapterStatus
    var modelProfileID: UUID?
    var updatedAt: Date
    var isNumbered: Bool?
}

struct UDaAssetMetaFile: Codable {
    var id: UUID
    var title: String
    var category: String
    var kind: UDaAssetKind
    var isFrozen: Bool
    var character: UDaCharacterProfile?
    var createdAt: Date
    var updatedAt: Date
    var versions: [UDaAssetVersionMetaFile]
}

struct UDaAssetVersionMetaFile: Codable {
    var id: UUID
    var savedAt: Date
    var note: String
}
