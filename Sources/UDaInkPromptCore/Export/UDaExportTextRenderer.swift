import Foundation

public enum UDaExportTextRenderer {
    public static func markdown(for manuscript: UDaExportManuscript) -> String {
        var parts: [String] = []

        if manuscript.includesCover {
            var cover = ["# \(manuscript.metadata.bookTitle)"]
            if !manuscript.metadata.author.isEmpty {
                cover.append("**作者：** \(manuscript.metadata.author)")
            }
            if !manuscript.metadata.genre.isEmpty {
                cover.append("题材：\(manuscript.metadata.genre)")
            }
            cover.append("导出日期：\(manuscript.metadata.dateText)")
            parts.append(cover.joined(separator: "\n\n"))
        } else if let scopeTitle = manuscript.scopeTitle {
            parts.append("# \(scopeTitle)\n\n《\(manuscript.metadata.bookTitle)》")
        }

        if manuscript.includesTableOfContents {
            let entries = manuscript.tocEntries.map { entry in
                String(repeating: "  ", count: max(0, entry.level - 1)) + "- \(entry.title)"
            }
            parts.append("## 目录\n\n\(entries.joined(separator: "\n"))")
        }

        for block in manuscript.blocks {
            let level = manuscript.headingLevel(for: block.kind)
            let heading = String(repeating: "#", count: level)
            parts.append("\(heading) \(block.displayTitle)")
            if let raw = block.rawContent {
                parts.append(raw)
            }
        }

        return parts
            .filter { !$0.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
            .joined(separator: "\n\n")
            .trimmingCharacters(in: .whitespacesAndNewlines) + "\n"
    }

    public static func plainText(for manuscript: UDaExportManuscript) -> String {
        var parts: [String] = []

        if manuscript.includesCover {
            var cover = [manuscript.metadata.bookTitle]
            if !manuscript.metadata.author.isEmpty {
                cover.append("作者：\(manuscript.metadata.author)")
            }
            if !manuscript.metadata.genre.isEmpty {
                cover.append("题材：\(manuscript.metadata.genre)")
            }
            cover.append("导出日期：\(manuscript.metadata.dateText)")
            parts.append(cover.joined(separator: "\n"))
        } else if let scopeTitle = manuscript.scopeTitle {
            parts.append("\(scopeTitle)\n《\(manuscript.metadata.bookTitle)》")
        }

        if manuscript.includesTableOfContents {
            let entries = manuscript.tocEntries.map { entry in
                String(repeating: "  ", count: max(0, entry.level - 1)) + entry.title
            }
            parts.append("目录\n\n\(entries.joined(separator: "\n"))")
        }

        for block in manuscript.blocks {
            parts.append(blockHeading(block, in: manuscript, indent: true))
            for paragraph in block.paragraphs {
                let prefix = paragraph.style == .listItem ? "· " : ""
                let text = prefix + paragraph.plainText
                if !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                    parts.append(text)
                }
            }
        }

        return parts
            .filter { !$0.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
            .joined(separator: "\n\n")
            .trimmingCharacters(in: .whitespacesAndNewlines) + "\n"
    }

    private static func blockHeading(
        _ block: UDaExportBlock,
        in manuscript: UDaExportManuscript,
        indent: Bool
    ) -> String {
        let depth: Int
        switch manuscript.scope {
        case .wholeBook:
            switch block.kind {
            case .volume: depth = 0
            case .part: depth = 1
            case .chapter: depth = 2
            }
        case .volume:
            switch block.kind {
            case .volume: depth = 0
            case .part: depth = 0
            case .chapter: depth = 1
            }
        case .part, .chapter:
            depth = 0
        }
        let spaces = indent ? String(repeating: "  ", count: depth) : ""
        return spaces + block.displayTitle
    }
}
