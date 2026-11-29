import Foundation

/// 一次生成任务自动携带的上下文。
/// 章节类任务最容易缺少“本章大纲”，这里在拼装模板之前统一补齐；
/// 同时按标题匹配本章大纲里出现的人物/设定资产，减少用户手动引用。
public struct UDaTaskContextBlock: Equatable {
    public var prompt: String
    public var matchedAssets: [UDaAsset]

    public init(prompt: String = "", matchedAssets: [UDaAsset] = []) {
        self.prompt = prompt
        self.matchedAssets = matchedAssets
    }

    public var isEmpty: Bool {
        prompt.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && matchedAssets.isEmpty
    }
}

public enum UDaTaskContextBuilder {
    public static func build(task: UDaTaskKind, context: UDaPromptContext) -> UDaTaskContextBlock {
        switch task {
        case .assetDraft, .characterTurn, .directorScene:
            return UDaTaskContextBlock()
        case .volumeOutline, .partOutline, .partDirectory:
            return UDaTaskContextBlock()
        case .chapterCatalog, .chapterOutline, .prose:
            break
        }

        let numbering = UDaNumbering.assignments(for: context.project)
        var sections: [String] = []
        var matchedAssets: [UDaAsset] = []

        if let volume = context.volume {
            var lines = ["【本卷】\(numbering.displayTitle(for: volume))"]
            let outline = volume.outline.trimmingCharacters(in: .whitespacesAndNewlines)
            if !outline.isEmpty {
                lines.append("本卷大纲：\n\(outline)")
            }
            sections.append(lines.joined(separator: "\n"))
        }

        if let part = context.part {
            var lines = ["【本篇】\(numbering.displayTitle(for: part))"]
            let outline = part.outline.trimmingCharacters(in: .whitespacesAndNewlines)
            if !outline.isEmpty {
                lines.append("本篇大纲：\n\(outline)")
            }
            sections.append(lines.joined(separator: "\n"))
        }

        if let chapter = context.chapter {
            var lines = ["【本章】\(numbering.displayTitle(for: chapter))"]
            let outline = chapter.outline.trimmingCharacters(in: .whitespacesAndNewlines)
            if !outline.isEmpty {
                lines.append("本章大纲：\n\(outline)")
            }
            sections.append(lines.joined(separator: "\n"))
        }

        if task == .prose || task == .chapterOutline {
            let tail = (context.previousChapterTail ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
            if !tail.isEmpty {
                sections.append("【上一章结尾】\n\(tail)")
            }
        }

        matchedAssets = matchAssets(context: context)

        if task == .prose {
            sections.append(
                "【写作约束】\n以上是当前可用的完整上下文。请直接据此写作，不要向用户索要大纲、人物或设定资料；若确有细节缺失，按最小合理原则补全。"
            )
        }

        return UDaTaskContextBlock(
            prompt: sections.joined(separator: "\n\n"),
            matchedAssets: matchedAssets
        )
    }

    /// 只做标题级匹配，不做模糊语义匹配，避免把整库资产无差别塞进上下文。
    /// 本章大纲、卷大纲或章节标题中出现资产标题时，才自动注入。
    private static func matchAssets(context: UDaPromptContext) -> [UDaAsset] {
        var searchParts: [String] = []
        if let chapter = context.chapter {
            searchParts.append(chapter.title)
            searchParts.append(chapter.outline)
        }
        if let volume = context.volume {
            searchParts.append(volume.title)
            searchParts.append(volume.outline)
        }
        if let part = context.part {
            searchParts.append(part.title)
            searchParts.append(part.outline)
        }
        let haystack = searchParts.joined(separator: "\n")
        guard !haystack.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return [] }

        return context.assets.filter { asset in
            guard !asset.content.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return false }
            if haystack.contains(asset.title) { return true }
            if let displayName = asset.character?.displayName, haystack.contains(displayName) { return true }
            return false
        }
    }
}
