import Foundation

// MARK: - 导出格式

public enum UDaExportFormat: String, CaseIterable, Identifiable, Sendable {
    case markdown
    case pdf
    case docx
    case txt

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .markdown: return "Markdown"
        case .pdf: return "PDF"
        case .docx: return "Word（DOCX）"
        case .txt: return "纯文本（TXT）"
        }
    }

    public var shortName: String {
        switch self {
        case .markdown: return "Markdown"
        case .pdf: return "PDF"
        case .docx: return "DOCX"
        case .txt: return "TXT"
        }
    }

    public var fileExtension: String {
        switch self {
        case .markdown: return "md"
        case .pdf: return "pdf"
        case .docx: return "docx"
        case .txt: return "txt"
        }
    }
}

// MARK: - 导出范围

public enum UDaExportScope: Equatable, Sendable {
    case wholeBook
    case volume(UUID)
    case part(UUID)
    case chapter(UUID)

    public var isWholeBook: Bool {
        if case .wholeBook = self { return true }
        return false
    }

    public var isChapter: Bool {
        if case .chapter = self { return true }
        return false
    }
}

// MARK: - 中间书稿模型

public struct UDaExportMetadata: Equatable, Sendable {
    public var bookTitle: String
    public var author: String
    public var genre: String
    public var createdAt: Date

    public init(bookTitle: String, author: String, genre: String, createdAt: Date) {
        self.bookTitle = bookTitle
        self.author = author
        self.genre = genre
        self.createdAt = createdAt
    }

    public var dateText: String {
        UDaExportDateFormatting.longDate(createdAt)
    }
}

public struct UDaExportRun: Equatable, Sendable {
    public var text: String
    public var isBold: Bool
    public var isItalic: Bool

    public init(text: String, isBold: Bool = false, isItalic: Bool = false) {
        self.text = text
        self.isBold = isBold
        self.isItalic = isItalic
    }
}

public struct UDaExportParagraph: Equatable, Sendable {
    public enum Style: String, Equatable, Sendable {
        case body
        case heading1
        case heading2
        case heading3
        case quote
        case listItem
    }

    public var style: Style
    public var runs: [UDaExportRun]

    public init(style: Style = .body, runs: [UDaExportRun]) {
        self.style = style
        self.runs = runs
    }

    public var plainText: String {
        runs.map(\.text).joined()
    }

    public var isEmpty: Bool {
        plainText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }
}

public enum UDaExportBlockKind: String, Equatable, Sendable {
    case volume
    case part
    case chapter

    public var headingLevelInWholeBook: Int {
        switch self {
        case .volume: return 1
        case .part: return 2
        case .chapter: return 3
        }
    }
}

public struct UDaExportBlock: Equatable, Sendable {
    public var kind: UDaExportBlockKind
    public var displayTitle: String
    public var rawContent: String?
    public var paragraphs: [UDaExportParagraph]

    public init(
        kind: UDaExportBlockKind,
        displayTitle: String,
        rawContent: String? = nil,
        paragraphs: [UDaExportParagraph] = []
    ) {
        self.kind = kind
        self.displayTitle = displayTitle
        self.rawContent = rawContent
        self.paragraphs = paragraphs
    }
}

public struct UDaExportTOCEntry: Equatable, Sendable {
    public var level: Int
    public var title: String
    public var blockIndex: Int

    public init(level: Int, title: String, blockIndex: Int) {
        self.level = level
        self.title = title
        self.blockIndex = blockIndex
    }
}

public struct UDaExportManuscript: Equatable, Sendable {
    public var metadata: UDaExportMetadata
    public var scope: UDaExportScope
    /// 局部导出（当前卷 / 当前篇）的独立标题页文字；全书和单章为 nil。
    public var scopeTitle: String?
    public var blocks: [UDaExportBlock]
    public var includesCover: Bool
    public var includesTableOfContents: Bool
    public var exportedChapterCount: Int
    public var skippedChapterCount: Int
    public var suggestedBaseName: String

    public init(
        metadata: UDaExportMetadata,
        scope: UDaExportScope,
        scopeTitle: String? = nil,
        blocks: [UDaExportBlock],
        includesCover: Bool,
        includesTableOfContents: Bool,
        exportedChapterCount: Int,
        skippedChapterCount: Int,
        suggestedBaseName: String
    ) {
        self.metadata = metadata
        self.scope = scope
        self.scopeTitle = scopeTitle
        self.blocks = blocks
        self.includesCover = includesCover
        self.includesTableOfContents = includesTableOfContents
        self.exportedChapterCount = exportedChapterCount
        self.skippedChapterCount = skippedChapterCount
        self.suggestedBaseName = suggestedBaseName
    }

    /// 目录层级随导出范围变化：全书 1/2/3，当前卷 1/2，当前篇 1，单章无目录。
    public var tocEntries: [UDaExportTOCEntry] {
        guard includesTableOfContents else { return [] }
        let baseLevel: Int
        switch scope {
        case .wholeBook:
            baseLevel = 1
        case .volume:
            baseLevel = 1
        case .part:
            baseLevel = 1
        case .chapter:
            return []
        }
        return blocks.enumerated().map { index, block in
            let level: Int
            switch block.kind {
            case .volume:
                level = baseLevel
            case .part:
                level = scope.isWholeBook ? baseLevel + 1 : baseLevel
            case .chapter:
                if scope.isWholeBook {
                    level = baseLevel + 2
                } else if case .volume = scope {
                    level = baseLevel + 1
                } else {
                    level = baseLevel
                }
            }
            return UDaExportTOCEntry(level: level, title: block.displayTitle, blockIndex: index)
        }
    }

    public func headingLevel(for kind: UDaExportBlockKind) -> Int {
        switch scope {
        case .wholeBook:
            return kind.headingLevelInWholeBook + 1 // 书名占一级，导出 Markdown 时使用
        case .volume:
            switch kind {
            case .volume: return 1
            case .part: return 2
            case .chapter: return 3
            }
        case .part:
            switch kind {
            case .volume: return 1
            case .part: return 1
            case .chapter: return 2
            }
        case .chapter:
            return 1
        }
    }
}

public enum UDaExportDateFormatting {
    public static func longDate(_ date: Date, timeZone: TimeZone = .current) -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "zh_CN")
        formatter.timeZone = timeZone
        formatter.dateFormat = "yyyy年M月d日"
        return formatter.string(from: date)
    }

    public static func fileTimestamp(_ date: Date, timeZone: TimeZone = .current) -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = timeZone
        formatter.dateFormat = "yyyyMMdd-HHmm"
        return formatter.string(from: date)
    }
}

// MARK: - 错误

public enum UDaExportError: LocalizedError, Equatable {
    case noProject
    case noProse
    case invalidScope
    case cannotCreateFile(String)
    case pdfGenerationFailed(String)
    case docxGenerationFailed(String)
    case emptyFormats
    case noBaseName

    public var errorDescription: String? {
        switch self {
        case .noProject:
            return "请先打开一个作品，再导出。"
        case .noProse:
            return "所选范围内没有正文可导出。空章不会生成占位文本。"
        case .invalidScope:
            return "导出的卷、篇或章已经不存在，请重新选择。"
        case .cannotCreateFile(let detail):
            return "创建导出文件失败：\(detail)"
        case .pdfGenerationFailed(let detail):
            return "PDF 生成失败：\(detail)"
        case .docxGenerationFailed(let detail):
            return "DOCX 生成失败：\(detail)"
        case .emptyFormats:
            return "请至少选择一种导出格式。"
        case .noBaseName:
            return "请填写导出文件名。"
        }
    }
}
