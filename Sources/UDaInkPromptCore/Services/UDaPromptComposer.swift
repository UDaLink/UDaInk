import Foundation

/// 组装一次生成请求所需的上下文。
public struct UDaPromptContext {
    public var project: UDaProject
    public var volume: UDaVolume?
    public var part: UDaPart?
    public var chapter: UDaChapter?
    public var previousChapterTail: String?
    public var assets: [UDaAsset]
    public var explicitAssets: [UDaAsset]
    public var extraVariables: [String: String]

    public var numbering: UDaNumberingAssignments {
        UDaNumbering.assignments(for: project)
    }

    public init(
        project: UDaProject,
        volume: UDaVolume? = nil,
        part: UDaPart? = nil,
        chapter: UDaChapter? = nil,
        previousChapterTail: String? = nil,
        assets: [UDaAsset] = [],
        explicitAssets: [UDaAsset] = [],
        extraVariables: [String: String] = [:]
    ) {
        self.project = project
        self.volume = volume
        self.part = part
        self.chapter = chapter
        self.previousChapterTail = previousChapterTail
        self.assets = assets
        self.explicitAssets = explicitAssets
        self.extraVariables = extraVariables
    }
}

public struct UDaComposedPrompt: Equatable {
    public var systemPrompt: String
    public var userPrompt: String
    public var resolvedAssets: [UDaAsset]
    public var missingReferences: [String]

    public init(
        systemPrompt: String,
        userPrompt: String,
        resolvedAssets: [UDaAsset] = [],
        missingReferences: [String] = []
    ) {
        self.systemPrompt = systemPrompt
        self.userPrompt = userPrompt
        self.resolvedAssets = resolvedAssets
        self.missingReferences = missingReferences
    }
}

/// 分层提示词拼装器。
/// 规则：全局 → 卷 → 篇 → 章 逐层拼接，每层可独立开关；任务模板作为用户指令；
/// `{{asset:标题或ID}}` 在原文位置替换为资产块；变量统一渲染。
public enum UDaPromptComposer {
    public static func compose(
        templateText: String,
        context: UDaPromptContext,
        includeGlobal: Bool = true,
        includeVolume: Bool = true,
        includePart: Bool = true,
        includeChapter: Bool = true,
        autoContext: String = ""
    ) -> UDaComposedPrompt {
        var variables = baseVariables(context: context)
        for (key, value) in context.extraVariables {
            variables[key] = value
        }

        var resolved: [UDaAsset] = []
        var missing: [String] = []
        let availableAssets = context.assets

        func render(_ text: String) -> String {
            var output = replaceAssetReferences(in: text, assets: availableAssets, resolved: &resolved, missing: &missing)
            output = replaceVariables(in: output, variables: variables)
            return output.trimmingCharacters(in: .whitespacesAndNewlines)
        }

        var layers: [String] = []
        if includeGlobal {
            layers.append(render(context.project.globalPrompt))
        }
        if includeVolume, let volume = context.volume {
            layers.append(render(volume.prompt))
        }
        if includePart, let part = context.part {
            layers.append(render(part.prompt))
        }
        if includeChapter, let chapter = context.chapter {
            layers.append(render(chapter.prompt))
        }

        for asset in context.explicitAssets {
            if !resolved.contains(where: { $0.id == asset.id }) {
                resolved.append(asset)
                layers.append(asset.promptBlock)
            }
        }

        let systemParts = layers.filter { !$0.isEmpty }
        let system = systemParts.isEmpty
            ? "你是一位专业的中文小说作者，请严格遵循用户的设定与指令进行创作。"
            : systemParts.joined(separator: "\n\n")

        var userParts: [String] = []
        let renderedAuto = render(autoContext)
        if !renderedAuto.isEmpty {
            userParts.append(renderedAuto)
        }
        let renderedTemplate = render(templateText)
        if !renderedTemplate.isEmpty {
            userParts.append(renderedTemplate)
        }
        var user = userParts.joined(separator: "\n\n")
        let extra = context.extraVariables["user.input"] ?? ""
        if !extra.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
           !templateText.contains("{{user.input}}") {
            user += "\n\n补充要求：\(extra)"
        }

        return UDaComposedPrompt(
            systemPrompt: system,
            userPrompt: user,
            resolvedAssets: resolved,
            missingReferences: missing
        )
    }

    // MARK: - 变量

    public static func baseVariables(context: UDaPromptContext) -> [String: String] {
        let numbering = UDaNumbering.assignments(for: context.project)
        var variables: [String: String] = [:]
        variables["book.title"] = context.project.title
        variables["book.author"] = context.project.author
        variables["book.genre"] = context.project.genre

        if let volume = context.volume {
            let number = numbering.volumeNumber(for: volume)
            variables["volume.index"] = number.map(String.init) ?? ""
            variables["volume.title"] = volume.title
            variables["volume.displayTitle"] = numbering.displayTitle(for: volume)
            variables["volume.outline"] = volume.outline
            variables["volume.prompt"] = volume.prompt
        }
        if let part = context.part {
            let number = numbering.partNumber(for: part)
            variables["part.index"] = number.map(String.init) ?? ""
            variables["part.title"] = part.title
            variables["part.displayTitle"] = numbering.displayTitle(for: part)
            variables["part.outline"] = part.outline
            variables["part.prompt"] = part.prompt
        }
        if let chapter = context.chapter {
            let number = numbering.chapterNumber(for: chapter)
            variables["chapter.index"] = number.map(String.init) ?? ""
            variables["chapter.title"] = chapter.title
            variables["chapter.displayTitle"] = numbering.displayTitle(for: chapter)
            variables["chapter.outline"] = chapter.outline
            variables["chapter.content"] = chapter.content
            variables["chapter.prompt"] = chapter.prompt
        }
        if let tail = context.previousChapterTail {
            variables["previous.chapter.tail"] = tail
        }
        if variables["user.input"] == nil {
            variables["user.input"] = ""
        }
        return variables
    }

    // MARK: - 资产引用

    static func replaceAssetReferences(
        in text: String,
        assets: [UDaAsset],
        resolved: inout [UDaAsset],
        missing: inout [String]
    ) -> String {
        guard let regex = try? NSRegularExpression(pattern: "\\{\\{asset:([^}]+)\\}\\}", options: []) else {
            return text
        }
        let nsText = text as NSString
        let matches = regex.matches(in: text, options: [], range: NSRange(location: 0, length: nsText.length))
        guard !matches.isEmpty else { return text }

        var output = text
        for match in matches.reversed() {
            let referenceRange = match.range(at: 1)
            let reference = nsText.substring(with: referenceRange).trimmingCharacters(in: .whitespacesAndNewlines)
            let replacement: String
            if let asset = resolveAsset(reference: reference, assets: assets) {
                if !resolved.contains(where: { $0.id == asset.id }) {
                    resolved.append(asset)
                }
                replacement = asset.promptBlock
            } else {
                missing.append(reference)
                replacement = "【缺失资产：\(reference)】"
            }
            if let range = Range(match.range, in: output) {
                output.replaceSubrange(range, with: replacement)
            }
        }
        return output
    }

    public static func resolveAsset(reference: String, assets: [UDaAsset]) -> UDaAsset? {
        let trimmed = reference.trimmingCharacters(in: .whitespacesAndNewlines)
        if let id = UUID(uuidString: trimmed),
           let asset = assets.first(where: { $0.id == id }) {
            return asset
        }
        if let exact = assets.first(where: { $0.title == trimmed }) {
            return exact
        }
        // 容忍大小写与首尾空白，不做模糊包含，避免误引用。
        return assets.first(where: { $0.title.caseInsensitiveCompare(trimmed) == .orderedSame })
    }

    // MARK: - 变量渲染

    public static func replaceVariables(in text: String, variables: [String: String]) -> String {
        guard let regex = try? NSRegularExpression(pattern: "\\{\\{([^{}]+)\\}\\}", options: []) else {
            return text
        }
        let nsText = text as NSString
        let matches = regex.matches(in: text, options: [], range: NSRange(location: 0, length: nsText.length))
        guard !matches.isEmpty else { return text }

        var output = text
        for match in matches.reversed() {
            let key = nsText.substring(with: match.range(at: 1)).trimmingCharacters(in: .whitespaces)
            var replacement: String? = nil
            if key.hasPrefix("asset:") {
                replacement = nil
            } else if let value = variables[key] {
                replacement = value
            }
            if let replacement, let range = Range(match.range, in: output) {
                output.replaceSubrange(range, with: replacement)
            }
        }
        return output
    }

    public static func extractAssetReferences(from text: String) -> [String] {
        guard let regex = try? NSRegularExpression(pattern: "\\{\\{asset:([^}]+)\\}\\}", options: []) else {
            return []
        }
        let nsText = text as NSString
        let matches = regex.matches(in: text, options: [], range: NSRange(location: 0, length: nsText.length))
        return matches.map { nsText.substring(with: $0.range(at: 1)).trimmingCharacters(in: .whitespaces) }
    }
}
