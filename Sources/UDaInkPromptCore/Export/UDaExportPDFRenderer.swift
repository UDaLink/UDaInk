import Foundation
import CoreGraphics
import CoreText

public enum UDaExportPDFRenderer {
    public static func data(for manuscript: UDaExportManuscript) throws -> Data {
        let body = try paginateBody(manuscript)
        let tocPages = paginateTOC(manuscript, bodyStartPages: body.startPages)

        let output = NSMutableData()
        guard let consumer = CGDataConsumer(data: output as CFMutableData) else {
            throw UDaExportError.pdfGenerationFailed("无法创建 PDF 数据消费者")
        }
        var mediaBox = PDFStyle.pageRect
        let info: [CFString: Any] = [
            kCGPDFContextTitle: manuscript.metadata.bookTitle,
            kCGPDFContextAuthor: manuscript.metadata.author.isEmpty ? "UDaInkPrompt" : manuscript.metadata.author,
            kCGPDFContextCreator: "UDaInkPrompt 1.1.0",
        ]
        guard let context = CGContext(
            consumer: consumer,
            mediaBox: &mediaBox,
            info as CFDictionary
        ) else {
            throw UDaExportError.pdfGenerationFailed("无法创建 PDF 上下文")
        }

        context.setShouldAntialias(true)

        if manuscript.includesCover {
            beginPage(context)
            drawCover(manuscript, in: context)
            context.endPDFPage()
        } else if let scopeTitle = manuscript.scopeTitle {
            beginPage(context)
            drawScopeTitle(scopeTitle, bookTitle: manuscript.metadata.bookTitle, in: context)
            context.endPDFPage()
        }

        for (index, page) in tocPages.enumerated() {
            beginPage(context)
            drawTOCPage(page, isFirst: index == 0, in: context)
            context.endPDFPage()
        }

        for (index, page) in body.pages.enumerated() {
            beginPage(context)
            drawBodyPage(page, pageNumber: index + 1, in: context)
            context.endPDFPage()
        }

        context.closePDF()
        return output as Data
    }

    private static func beginPage(_ context: CGContext) {
        context.beginPDFPage(nil)
        context.setFillColor(CGColor(gray: 1, alpha: 1))
        context.fill(PDFStyle.pageRect)
    }

    // MARK: - Body pagination

    private struct BodyPagination {
        var pages: [PDFBodyPage]
        var startPages: [Int: Int]
    }

    private struct PDFBodyPage {
        var chunks: [PDFChunk] = []
        var remaining: CGFloat = PDFStyle.contentHeight
    }

    private static func paginateBody(_ manuscript: UDaExportManuscript) throws -> BodyPagination {
        var pages = [PDFBodyPage()]
        var startPages: [Int: Int] = [:]

        func newPage() {
            pages.append(PDFBodyPage())
        }

        func append(_ chunk: PDFChunk, to index: Int) {
            pages[index].chunks.append(chunk)
            pages[index].remaining -= chunk.height
        }

        func add(_ chunk: PDFChunk) throws {
            var chunk = chunk
            while !chunk.lines.isEmpty {
                let pageIndex = pages.count - 1
                if pages[pageIndex].remaining >= chunk.height {
                    append(chunk, to: pageIndex)
                    return
                }
                if chunk.isHeading {
                    if pages[pageIndex].chunks.isEmpty {
                        append(chunk, to: pageIndex)
                        return
                    }
                    newPage()
                    continue
                }
                let usable = pages[pageIndex].remaining - chunk.topPadding - chunk.bottomPadding
                let fitting = max(0, Int(floor(usable / chunk.style.lineHeight)))
                if fitting > 0 {
                    append(chunk.prefix(fitting), to: pageIndex)
                    chunk = chunk.remainder(dropping: fitting)
                }
                if pages[pageIndex].chunks.isEmpty {
                    append(chunk, to: pageIndex)
                    return
                }
                newPage()
            }
        }

        for (blockIndex, block) in manuscript.blocks.enumerated() {
            if shouldPageBreakBefore(block: block, at: blockIndex, in: manuscript) {
                if !pages[pages.count - 1].chunks.isEmpty {
                    newPage()
                }
            }

            let heading = headingChunk(for: block, in: manuscript)
            if block.kind == .chapter,
               !pages[pages.count - 1].chunks.isEmpty,
               pages[pages.count - 1].remaining < heading.height + PDFStyle.bodyLineHeight * 2 {
                newPage()
            }
            startPages[blockIndex] = pages.count - 1
            try add(heading)

            if block.kind == .chapter {
                for paragraph in block.paragraphs where !paragraph.isEmpty {
                    for chunk in paragraphChunks(paragraph) {
                        try add(chunk)
                    }
                }
            }
        }

        return BodyPagination(pages: pages, startPages: startPages)
    }

    private static func shouldPageBreakBefore(
        block: UDaExportBlock,
        at index: Int,
        in manuscript: UDaExportManuscript
    ) -> Bool {
        switch manuscript.scope {
        case .wholeBook:
            if block.kind == .volume { return index > 0 }
            if block.kind == .part { return true }
            return false
        case .volume:
            if block.kind == .part { return index > 0 }
            return false
        case .part, .chapter:
            return false
        }
    }

    // MARK: - Chunks

    private struct PDFChunk {
        var lines: [CTLine]
        var style: PDFTextStyle
        var topPadding: CGFloat
        var bottomPadding: CGFloat
        var isHeading: Bool
        var isContinuation: Bool
        var alignment: PDFAlignment

        var height: CGFloat {
            topPadding + bottomPadding + CGFloat(lines.count) * style.lineHeight
        }

        func prefix(_ count: Int) -> PDFChunk {
            PDFChunk(
                lines: Array(lines.prefix(count)),
                style: style,
                topPadding: topPadding,
                bottomPadding: 0,
                isHeading: false,
                isContinuation: isContinuation,
                alignment: alignment
            )
        }

        func remainder(dropping count: Int) -> PDFChunk {
            PDFChunk(
                lines: Array(lines.dropFirst(count)),
                style: style,
                topPadding: 0,
                bottomPadding: bottomPadding,
                isHeading: false,
                isContinuation: true,
                alignment: alignment
            )
        }
    }

    private static func headingChunk(for block: UDaExportBlock, in manuscript: UDaExportManuscript) -> PDFChunk {
        let style: PDFTextStyle
        let top: CGFloat
        let bottom: CGFloat
        let alignment: PDFAlignment

        switch block.kind {
        case .volume:
            style = PDFStyle.volumeTitle
            top = 140
            bottom = 16
            alignment = .center
        case .part:
            style = PDFStyle.partTitle
            top = 40
            bottom = 12
            alignment = .center
        case .chapter:
            style = PDFStyle.chapterTitle
            top = 14
            bottom = 10
            alignment = .left
        }

        let attributed = NSAttributedString(
            string: block.displayTitle,
            attributes: [
                PDFStyle.fontKey: style.font,
                PDFStyle.colorKey: style.color,
            ]
        )
        let lines = makeLines(
            attributed,
            maxWidth: PDFStyle.contentWidth - style.leftIndent - style.firstLineIndent,
            firstIndent: style.firstLineIndent
        )
        return PDFChunk(
            lines: lines,
            style: style,
            topPadding: top,
            bottomPadding: bottom,
            isHeading: true,
            isContinuation: false,
            alignment: alignment
        )
    }

    private static func paragraphChunks(_ paragraph: UDaExportParagraph) -> [PDFChunk] {
        let style: PDFTextStyle
        var runs = paragraph.runs
        switch paragraph.style {
        case .body:
            style = PDFStyle.body
        case .heading1:
            style = PDFStyle.markdownHeading1
        case .heading2:
            style = PDFStyle.markdownHeading2
        case .heading3:
            style = PDFStyle.markdownHeading3
        case .quote:
            style = PDFStyle.quote
        case .listItem:
            style = PDFStyle.list
            runs.insert(UDaExportRun(text: "· "), at: 0)
        }

        var top: CGFloat = 0
        var bottom: CGFloat = 0
        switch paragraph.style {
        case .heading1: top = 8; bottom = 4
        case .heading2: top = 6; bottom = 3
        case .heading3: top = 4; bottom = 2
        default: break
        }

        let attributed = attributedText(runs, style: style)
        guard attributed.length > 0 else { return [] }
        let lines = makeLines(
            attributed,
            maxWidth: PDFStyle.contentWidth - style.leftIndent,
            firstIndent: style.firstLineIndent
        )
        return [
            PDFChunk(
                lines: lines,
                style: style,
                topPadding: top,
                bottomPadding: bottom,
                isHeading: false,
                isContinuation: false,
                alignment: .left
            )
        ]
    }

    private static func attributedText(_ runs: [UDaExportRun], style: PDFTextStyle) -> NSAttributedString {
        let result = NSMutableAttributedString()
        for run in runs where !run.text.isEmpty {
            var font = style.font
            var traits: CTFontSymbolicTraits = []
            if run.isBold { traits.insert(.boldTrait) }
            if run.isItalic { traits.insert(.italicTrait) }
            if !traits.isEmpty {
                font = CTFontCreateCopyWithSymbolicTraits(
                    font,
                    CTFontGetSize(font),
                    nil,
                    traits,
                    traits
                ) ?? font
            }
            result.append(
                NSAttributedString(
                    string: run.text,
                    attributes: [
                        PDFStyle.fontKey: font,
                        PDFStyle.colorKey: style.color,
                    ]
                )
            )
        }
        return result
    }

    private static func makeLines(
        _ attributed: NSAttributedString,
        maxWidth: CGFloat,
        firstIndent: CGFloat
    ) -> [CTLine] {
        guard attributed.length > 0 else { return [] }
        let typesetter = CTTypesetterCreateWithAttributedString(attributed as CFAttributedString)
        var lines: [CTLine] = []
        var location = 0
        var isFirst = true
        while location < attributed.length {
            let available = maxWidth - (isFirst ? firstIndent : 0)
            var count = CTTypesetterSuggestLineBreak(typesetter, location, Double(available))
            if count <= 0 { count = 1 }
            if location + count > attributed.length {
                count = attributed.length - location
            }
            let line = CTTypesetterCreateLine(
                typesetter,
                CFRange(location: location, length: count)
            )
            lines.append(line)
            location += count
            isFirst = false
        }
        return lines
    }

    // MARK: - TOC

    private struct PDFTOCLine {
        var title: String
        var level: Int
        var pageNumber: Int
    }

    private static func paginateTOC(
        _ manuscript: UDaExportManuscript,
        bodyStartPages: [Int: Int]
    ) -> [[PDFTOCLine]] {
        let entries = manuscript.tocEntries.map { entry in
            PDFTOCLine(
                title: entry.title,
                level: entry.level,
                pageNumber: (bodyStartPages[entry.blockIndex] ?? 0) + 1
            )
        }
        guard !entries.isEmpty else { return [] }

        var pages: [[PDFTOCLine]] = []
        var current: [PDFTOCLine] = []
        var remaining = PDFStyle.contentHeight - PDFStyle.tocHeadingSpace
        for entry in entries {
            if remaining < PDFStyle.tocLineHeight, !current.isEmpty {
                pages.append(current)
                current = []
                remaining = PDFStyle.contentHeight
            }
            current.append(entry)
            remaining -= PDFStyle.tocLineHeight
        }
        if !current.isEmpty {
            pages.append(current)
        }
        return pages
    }

    // MARK: - Drawing

    private static func drawCover(_ manuscript: UDaExportManuscript, in context: CGContext) {
        var y = PDFStyle.pageHeight - 250
        y = drawCentered(
            manuscript.metadata.bookTitle,
            topY: y,
            font: PDFStyle.coverTitle,
            lineHeight: 44,
            maxWidth: PDFStyle.contentWidth - 24,
            color: PDFStyle.black,
            in: context
        )
        y -= 28
        if !manuscript.metadata.author.isEmpty {
            y = drawCentered(
                manuscript.metadata.author,
                topY: y,
                font: PDFStyle.coverAuthor,
                lineHeight: 26,
                maxWidth: PDFStyle.contentWidth,
                color: PDFStyle.black,
                in: context
            )
        }

        var metaY: CGFloat = 190
        if !manuscript.metadata.genre.isEmpty {
            metaY = drawCentered(
                manuscript.metadata.genre,
                topY: metaY,
                font: PDFStyle.coverMeta,
                lineHeight: 20,
                maxWidth: PDFStyle.contentWidth,
                color: PDFStyle.gray,
                in: context
            )
            metaY -= 8
        }
        _ = drawCentered(
            "导出日期：\(manuscript.metadata.dateText)",
            topY: metaY,
            font: PDFStyle.coverMeta,
            lineHeight: 20,
            maxWidth: PDFStyle.contentWidth,
            color: PDFStyle.gray,
            in: context
        )
    }

    private static func drawScopeTitle(_ title: String, bookTitle: String, in context: CGContext) {
        var y = PDFStyle.pageHeight - 260
        y = drawCentered(
            title,
            topY: y,
            font: PDFStyle.scopeTitle,
            lineHeight: 38,
            maxWidth: PDFStyle.contentWidth,
            color: PDFStyle.black,
            in: context
        )
        y -= 24
        _ = drawCentered(
            "《\(bookTitle)》",
            topY: y,
            font: PDFStyle.coverMeta,
            lineHeight: 22,
            maxWidth: PDFStyle.contentWidth,
            color: PDFStyle.gray,
            in: context
        )
    }

    private static func drawTOCPage(_ lines: [PDFTOCLine], isFirst: Bool, in context: CGContext) {
        var y = PDFStyle.pageHeight - PDFStyle.margin
        if isFirst {
            drawCentered(
                "目录",
                topY: y,
                font: PDFStyle.tocHeading,
                lineHeight: 40,
                maxWidth: PDFStyle.contentWidth,
                color: PDFStyle.black,
                in: context
            )
            y -= PDFStyle.tocHeadingSpace
        } else {
            y -= 12
        }

        for entry in lines {
            let baseline = y - (PDFStyle.tocLineHeight - CGFloat(14)) / 2
            let indent = CGFloat(entry.level - 1) * 18
            let titleFont = PDFStyle.tocEntryFont
            let numberFont = PDFStyle.tocPageNumberFont

            let titleAttributes: [NSAttributedString.Key: Any] = [
                PDFStyle.fontKey: titleFont,
                PDFStyle.colorKey: PDFStyle.black,
            ]
            let titleLine = CTLineCreateWithAttributedString(
                NSAttributedString(string: entry.title, attributes: titleAttributes)
            )
            let numberAttributes: [NSAttributedString.Key: Any] = [
                PDFStyle.fontKey: numberFont,
                PDFStyle.colorKey: PDFStyle.gray,
            ]
            let numberLine = CTLineCreateWithAttributedString(
                NSAttributedString(string: "\(entry.pageNumber)", attributes: numberAttributes)
            )
            let numberWidth = CGFloat(CTLineGetTypographicBounds(numberLine, nil, nil, nil))
            let numberX = PDFStyle.pageWidth - PDFStyle.margin - numberWidth
            let availableTitleWidth = numberX - PDFStyle.margin - indent - 18
            var drawLine = titleLine
            var width = CGFloat(CTLineGetTypographicBounds(titleLine, nil, nil, nil))
            if width > availableTitleWidth {
                let token = CTLineCreateWithAttributedString(
                    NSAttributedString(
                        string: "…",
                        attributes: [
                            PDFStyle.fontKey: titleFont,
                            PDFStyle.colorKey: PDFStyle.black,
                        ]
                    )
                )
                if let truncated = CTLineCreateTruncatedLine(
                    titleLine,
                    Double(availableTitleWidth),
                    .end,
                    token
                ) {
                    drawLine = truncated
                    width = CGFloat(CTLineGetTypographicBounds(truncated, nil, nil, nil))
                }
            }
            context.textPosition = CGPoint(x: PDFStyle.margin + indent, y: baseline)
            CTLineDraw(drawLine, context)
            context.textPosition = CGPoint(x: numberX, y: baseline)
            CTLineDraw(numberLine, context)
            _ = width
            y -= PDFStyle.tocLineHeight
        }
    }

    private static func drawBodyPage(_ page: PDFBodyPage, pageNumber: Int, in context: CGContext) {
        var y = PDFStyle.pageHeight - PDFStyle.margin
        for chunk in page.chunks {
            y -= chunk.topPadding
            for (lineIndex, line) in chunk.lines.enumerated() {
                let baseline = y - chunk.style.lineHeight + CTFontGetDescent(chunk.style.font)
                let x: CGFloat
                if chunk.alignment == .center {
                    let width = CGFloat(CTLineGetTypographicBounds(line, nil, nil, nil))
                    x = (PDFStyle.pageWidth - width) / 2
                } else {
                    var left = PDFStyle.margin + chunk.style.leftIndent
                    if lineIndex == 0, !chunk.isContinuation {
                        left += chunk.style.firstLineIndent
                    }
                    x = left
                }
                context.textPosition = CGPoint(x: x, y: baseline)
                CTLineDraw(line, context)
                y -= chunk.style.lineHeight
            }
            y -= chunk.bottomPadding
        }

        let footer = NSAttributedString(
            string: "\(pageNumber)",
            attributes: [
                PDFStyle.fontKey: PDFStyle.footerFont,
                PDFStyle.colorKey: PDFStyle.gray,
            ]
        )
        let line = CTLineCreateWithAttributedString(footer)
        let width = CGFloat(CTLineGetTypographicBounds(line, nil, nil, nil))
        context.textPosition = CGPoint(x: (PDFStyle.pageWidth - width) / 2, y: 40)
        CTLineDraw(line, context)
    }

    @discardableResult
    private static func drawCentered(
        _ text: String,
        topY: CGFloat,
        font: CTFont,
        lineHeight: CGFloat,
        maxWidth: CGFloat,
        color: CGColor,
        in context: CGContext
    ) -> CGFloat {
        let attributed = NSAttributedString(
            string: text,
            attributes: [
                PDFStyle.fontKey: font,
                PDFStyle.colorKey: color,
            ]
        )
        let lines = makeLines(attributed, maxWidth: maxWidth, firstIndent: 0)
        var y = topY
        for line in lines {
            let width = CGFloat(CTLineGetTypographicBounds(line, nil, nil, nil))
            let baseline = y - lineHeight + CTFontGetDescent(font)
            context.textPosition = CGPoint(x: (PDFStyle.pageWidth - width) / 2, y: baseline)
            CTLineDraw(line, context)
            y -= lineHeight
        }
        return y
    }

    // MARK: - Style

    private enum PDFAlignment {
        case left
        case center
    }

    private struct PDFTextStyle {
        var font: CTFont
        var lineHeight: CGFloat
        var leftIndent: CGFloat
        var firstLineIndent: CGFloat
        var color: CGColor
    }

    private enum PDFStyle {
        static let pageWidth: CGFloat = 595.28
        static let pageHeight: CGFloat = 841.89
        static let margin: CGFloat = 72
        static let contentWidth = pageWidth - margin * 2
        static let contentHeight = pageHeight - margin * 2
        static let bodyLineHeight: CGFloat = 18
        static let tocLineHeight: CGFloat = 24
        static let tocHeadingSpace: CGFloat = 64
        static let pageRect = CGRect(x: 0, y: 0, width: pageWidth, height: pageHeight)

        static let fontKey = NSAttributedString.Key(kCTFontAttributeName as String)
        static let colorKey = NSAttributedString.Key(kCTForegroundColorAttributeName as String)

        static let black = CGColor(gray: 0, alpha: 1)
        static let gray = CGColor(gray: 0.42, alpha: 1)

        static let body = PDFTextStyle(
            font: serif(12, bold: false, italic: false),
            lineHeight: bodyLineHeight,
            leftIndent: 0,
            firstLineIndent: 24,
            color: black
        )
        static let quote = PDFTextStyle(
            font: serif(11, bold: false, italic: false),
            lineHeight: 17,
            leftIndent: 24,
            firstLineIndent: 0,
            color: CGColor(gray: 0.28, alpha: 1)
        )
        static let list = PDFTextStyle(
            font: serif(12, bold: false, italic: false),
            lineHeight: bodyLineHeight,
            leftIndent: 24,
            firstLineIndent: 0,
            color: black
        )
        static let markdownHeading1 = PDFTextStyle(
            font: sans(16, bold: true),
            lineHeight: 24,
            leftIndent: 0,
            firstLineIndent: 0,
            color: black
        )
        static let markdownHeading2 = PDFTextStyle(
            font: sans(14, bold: true),
            lineHeight: 21,
            leftIndent: 0,
            firstLineIndent: 0,
            color: black
        )
        static let markdownHeading3 = PDFTextStyle(
            font: sans(12, bold: true),
            lineHeight: 18,
            leftIndent: 0,
            firstLineIndent: 0,
            color: black
        )
        static let volumeTitle = PDFTextStyle(
            font: sans(28, bold: true),
            lineHeight: 44,
            leftIndent: 0,
            firstLineIndent: 0,
            color: black
        )
        static let partTitle = PDFTextStyle(
            font: sans(22, bold: true),
            lineHeight: 34,
            leftIndent: 0,
            firstLineIndent: 0,
            color: black
        )
        static let chapterTitle = PDFTextStyle(
            font: sans(18, bold: true),
            lineHeight: 28,
            leftIndent: 0,
            firstLineIndent: 0,
            color: black
        )
        static let coverTitle = sans(30, bold: true)
        static let coverAuthor = serif(16, bold: false, italic: false)
        static let coverMeta = serif(11, bold: false, italic: false)
        static let scopeTitle = sans(26, bold: true)
        static let tocHeading = sans(22, bold: true)
        static let tocEntryFont = serif(12, bold: false, italic: false)
        static let tocPageNumberFont = serif(11, bold: false, italic: false)
        static let footerFont = serif(9, bold: false, italic: false)

        static func serif(_ size: CGFloat, bold: Bool, italic: Bool) -> CTFont {
            makeFont(name: "Songti SC", size: size, bold: bold, italic: italic)
        }

        static func sans(_ size: CGFloat, bold: Bool) -> CTFont {
            makeFont(name: "Heiti SC", size: size, bold: bold, italic: false)
        }

        private static func makeFont(
            name: String,
            size: CGFloat,
            bold: Bool,
            italic: Bool
        ) -> CTFont {
            var font = CTFontCreateWithName(name as CFString, size, nil)
            var traits: CTFontSymbolicTraits = []
            if bold { traits.insert(.boldTrait) }
            if italic { traits.insert(.italicTrait) }
            if !traits.isEmpty {
                font = CTFontCreateCopyWithSymbolicTraits(font, size, nil, traits, traits) ?? font
            }
            return font
        }
    }
}
