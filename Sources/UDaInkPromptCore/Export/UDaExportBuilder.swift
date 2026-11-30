import Foundation

public enum UDaExportBuilder {
    public static func build(
        document: UDaProjectDocument,
        scope: UDaExportScope,
        now: Date = Date()
    ) throws -> UDaExportManuscript {
        let project = document.project
        let numbering = UDaNumbering.assignments(for: project)
        let selectedTitle = project.title.trimmingCharacters(in: .whitespacesAndNewlines)
        let bookTitle = selectedTitle.isEmpty ? "未命名作品" : selectedTitle

        var blocks: [UDaExportBlock] = []
        var scopeTitle: String?
        var totalChapters = 0
        var exportedChapters = 0

        func chapterBlock(for chapter: UDaChapter) -> UDaExportBlock? {
            let trimmed = chapter.content.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !trimmed.isEmpty else { return nil }
            return UDaExportBlock(
                kind: .chapter,
                displayTitle: numbering.displayTitle(for: chapter),
                rawContent: trimmed,
                paragraphs: UDaExportMarkdownParser.paragraphs(from: trimmed)
            )
        }

        func addChapters(from chapters: [UDaChapter]) {
            totalChapters += chapters.count
            for chapter in chapters {
                if let block = chapterBlock(for: chapter) {
                    blocks.append(block)
                    exportedChapters += 1
                }
            }
        }

        switch scope {
        case .wholeBook:
            for volume in project.volumes {
                blocks.append(
                    UDaExportBlock(kind: .volume, displayTitle: numbering.displayTitle(for: volume))
                )
                for part in volume.parts {
                    blocks.append(
                        UDaExportBlock(kind: .part, displayTitle: numbering.displayTitle(for: part))
                    )
                    addChapters(from: part.chapters)
                }
            }

        case .volume(let id):
            guard let volume = document.volume(with: id) else { throw UDaExportError.invalidScope }
            scopeTitle = numbering.displayTitle(for: volume)
            for part in volume.parts {
                blocks.append(
                    UDaExportBlock(kind: .part, displayTitle: numbering.displayTitle(for: part))
                )
                addChapters(from: part.chapters)
            }

        case .part(let id):
            guard let part = document.part(with: id) else { throw UDaExportError.invalidScope }
            scopeTitle = numbering.displayTitle(for: part)
            addChapters(from: part.chapters)

        case .chapter(let id):
            guard let chapter = document.chapter(with: id) else { throw UDaExportError.invalidScope }
            totalChapters = 1
            if let block = chapterBlock(for: chapter) {
                blocks.append(block)
                exportedChapters = 1
            }
        }

        guard exportedChapters > 0 else { throw UDaExportError.noProse }

        let includesCover: Bool
        let includesTOC: Bool
        switch scope {
        case .wholeBook:
            includesCover = true
            includesTOC = true
        case .volume, .part:
            includesCover = false
            includesTOC = true
        case .chapter:
            includesCover = false
            includesTOC = false
        }

        let nameScope: String?
        if case .chapter = scope {
            nameScope = blocks.first?.displayTitle
        } else {
            nameScope = scopeTitle
        }
        let baseName = suggestedBaseName(
            bookTitle: bookTitle,
            scopeTitle: nameScope,
            scope: scope
        )

        return UDaExportManuscript(
            metadata: UDaExportMetadata(
                bookTitle: bookTitle,
                author: project.author.trimmingCharacters(in: .whitespacesAndNewlines),
                genre: project.genre.trimmingCharacters(in: .whitespacesAndNewlines),
                createdAt: now
            ),
            scope: scope,
            scopeTitle: scopeTitle,
            blocks: blocks,
            includesCover: includesCover,
            includesTableOfContents: includesTOC,
            exportedChapterCount: exportedChapters,
            skippedChapterCount: max(0, totalChapters - exportedChapters),
            suggestedBaseName: baseName
        )
    }

    public static func sanitizedFileName(_ raw: String) -> String {
        let invalid = CharacterSet(charactersIn: "/\\:*?\"<>|\u{0000}")
        var result = raw
            .components(separatedBy: invalid)
            .joined(separator: " ")
            .replacingOccurrences(of: "\n", with: " ")
            .replacingOccurrences(of: "\r", with: " ")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        while result.contains("  ") {
            result = result.replacingOccurrences(of: "  ", with: " ")
        }
        if result.isEmpty {
            result = "未命名作品"
        }
        if result.count > 120 {
            result = String(result.prefix(120)).trimmingCharacters(in: .whitespaces)
        }
        return result
    }

    private static func suggestedBaseName(
        bookTitle: String,
        scopeTitle: String?,
        scope: UDaExportScope
    ) -> String {
        let title = sanitizedFileName(bookTitle)
        guard let scopeTitle else { return title }
        return sanitizedFileName("\(title) - \(scopeTitle)")
    }
}
