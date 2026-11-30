import Foundation

public enum UDaExportDOCXRenderer {
    public static func data(for manuscript: UDaExportManuscript) throws -> Data {
        var archive = UDaZipWriter(date: manuscript.metadata.createdAt)
        archive.addFile(name: "[Content_Types].xml", data: Data(contentTypesXML.utf8))
        archive.addFile(name: "_rels/.rels", data: Data(rootRelationshipsXML.utf8))
        archive.addFile(name: "docProps/core.xml", data: Data(corePropertiesXML(for: manuscript).utf8))
        archive.addFile(name: "docProps/app.xml", data: Data(appPropertiesXML.utf8))
        archive.addFile(name: "word/document.xml", data: Data(documentXML(for: manuscript).utf8))
        archive.addFile(name: "word/styles.xml", data: Data(stylesXML.utf8))
        archive.addFile(name: "word/settings.xml", data: Data(settingsXML.utf8))
        archive.addFile(name: "word/footer-front.xml", data: Data(frontFooterXML.utf8))
        archive.addFile(name: "word/footer-body.xml", data: Data(bodyFooterXML.utf8))
        archive.addFile(name: "word/_rels/document.xml.rels", data: Data(documentRelationshipsXML.utf8))
        return archive.makeData()
    }

    // MARK: - Document

    private static func documentXML(for manuscript: UDaExportManuscript) -> String {
        var paragraphs: [String] = []

        if manuscript.includesCover {
            paragraphs.append(contentsOf: coverParagraphs(for: manuscript))
        } else if let scopeTitle = manuscript.scopeTitle {
            paragraphs.append(contentsOf: scopeTitleParagraphs(scopeTitle, bookTitle: manuscript.metadata.bookTitle))
        }

        if manuscript.includesTableOfContents {
            paragraphs.append(
                paragraph(style: "TOCHeading", runs: [run(text: "目录")], pageBreakBefore: true)
            )
            paragraphs.append(
                "<w:p><w:pPr><w:pStyle w:val=\"TOC1\"/></w:pPr><w:fldSimple w:instr=\" TOC \\o &quot;1-3&quot; \\h \\z \\u \"><w:r><w:rPr><w:rFonts w:ascii=\"Times New Roman\" w:eastAsia=\"宋体\" w:hAnsi=\"SimSun\"/><w:sz w:val=\"21\"/></w:rPr><w:t>目录将在 Word 中自动更新</w:t></w:r></w:fldSimple></w:p>"
            )
            paragraphs.append(frontSectionBreakParagraph)
        }

        for (index, block) in manuscript.blocks.enumerated() {
            let pageBreak = shouldPageBreakBefore(
                block: block,
                at: index,
                in: manuscript
            )
            paragraphs.append(
                paragraph(
                    style: structuralStyle(for: block.kind, in: manuscript),
                    runs: [run(text: block.displayTitle)],
                    pageBreakBefore: pageBreak,
                    keepNext: true
                )
            )

            if block.kind == .chapter {
                for paragraphValue in block.paragraphs {
                    paragraphs.append(docxParagraph(for: paragraphValue))
                }
            }
        }

        let bodySection = sectionProperties(footerReference: "rIdFooterBody", restartPageNumbers: true)
        return """
        <?xml version="1.0" encoding="UTF-8" standalone="yes"?>
        <w:document xmlns:w="http://schemas.openxmlformats.org/wordprocessingml/2006/main" xmlns:r="http://schemas.openxmlformats.org/officeDocument/2006/relationships">
        <w:body>
        \(paragraphs.joined(separator: "\n"))
        \(bodySection)
        </w:body>
        </w:document>
        """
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

    private static func structuralStyle(for kind: UDaExportBlockKind, in manuscript: UDaExportManuscript) -> String {
        switch manuscript.scope {
        case .wholeBook:
            switch kind {
            case .volume: return "VolumeTitle"
            case .part: return "PartTitle"
            case .chapter: return "ChapterTitle"
            }
        case .volume:
            switch kind {
            case .volume: return "VolumeTitle"
            case .part: return "PartTitle"
            case .chapter: return "ChapterTitle"
            }
        case .part, .chapter:
            return kind == .chapter ? "ChapterTitle" : (kind == .part ? "PartTitle" : "VolumeTitle")
        }
    }

    // MARK: - Front matter

    private static func coverParagraphs(for manuscript: UDaExportManuscript) -> [String] {
        var result: [String] = []
        result.append(contentsOf: Array(repeating: emptyParagraph, count: 5))
        result.append(paragraph(style: "CoverTitle", runs: [run(text: manuscript.metadata.bookTitle)]))
        if !manuscript.metadata.author.isEmpty {
            result.append(paragraph(style: "CoverAuthor", runs: [run(text: manuscript.metadata.author)]))
        }
        if !manuscript.metadata.genre.isEmpty {
            result.append(paragraph(style: "CoverMeta", runs: [run(text: manuscript.metadata.genre)]))
        }
        result.append(paragraph(style: "CoverMeta", runs: [run(text: "导出日期：\(manuscript.metadata.dateText)")]))
        return result
    }

    private static func scopeTitleParagraphs(_ title: String, bookTitle: String) -> [String] {
        var result: [String] = []
        result.append(contentsOf: Array(repeating: emptyParagraph, count: 6))
        result.append(paragraph(style: "CoverTitle", runs: [run(text: title)]))
        result.append(paragraph(style: "CoverMeta", runs: [run(text: "《\(bookTitle)》")]))
        return result
    }

    // MARK: - Paragraphs

    private static func docxParagraph(for paragraphValue: UDaExportParagraph) -> String {
        let style: String
        var runs = paragraphValue.runs
        switch paragraphValue.style {
        case .body:
            style = "BodyText"
        case .heading1:
            style = "MDHeading1"
        case .heading2:
            style = "MDHeading2"
        case .heading3:
            style = "MDHeading3"
        case .quote:
            style = "Quote"
        case .listItem:
            style = "ListParagraph"
            runs.insert(UDaExportRun(text: "• "), at: 0)
        }
        return paragraph(
            style: style,
            runs: runs.map { docxRun(from: $0) }
        )
    }

    private static func paragraph(
        style: String,
        runs: [String],
        pageBreakBefore: Bool = false,
        keepNext: Bool = false
    ) -> String {
        var pPr = "<w:pPr><w:pStyle w:val=\"\(style)\"/>"
        if pageBreakBefore { pPr += "<w:pageBreakBefore/>" }
        if keepNext { pPr += "<w:keepNext/>" }
        pPr += "</w:pPr>"
        return "<w:p>\(pPr)\(runs.joined())</w:p>"
    }

    private static func paragraph(style: String, run: String) -> String {
        paragraph(style: style, runs: [run])
    }

    private static func docxRun(from source: UDaExportRun) -> String {
        let properties = runProperties(bold: source.isBold, italic: source.isItalic)
        var result = "<w:r><w:rPr>\(properties)</w:rPr>"
        let pieces = source.text.components(separatedBy: "\n")
        for (index, piece) in pieces.enumerated() {
            if index > 0 { result += "<w:br/>" }
            if !piece.isEmpty {
                result += "<w:t xml:space=\"preserve\">\(xmlEscaped(piece))</w:t>"
            }
        }
        result += "</w:r>"
        return result
    }

    private static func run(text: String, bold: Bool = false, italic: Bool = false) -> String {
        "<w:r><w:rPr>\(runProperties(bold: bold, italic: italic))</w:rPr><w:t xml:space=\"preserve\">\(xmlEscaped(text))</w:t></w:r>"
    }

    private static func runProperties(bold: Bool, italic: Bool) -> String {
        var result = "<w:rFonts w:ascii=\"Times New Roman\" w:eastAsia=\"宋体\" w:hAnsi=\"SimSun\"/>"
        if bold { result += "<w:b/><w:bCs/>" }
        if italic { result += "<w:i/><w:iCs/>" }
        return result
    }

    private static let emptyParagraph = "<w:p/>"
    private static let frontSectionBreakParagraph = "<w:p><w:pPr>\(sectionProperties(footerReference: "rIdFooterFront", restartPageNumbers: false))</w:pPr></w:p>"

    // MARK: - Sections

    private static func sectionProperties(footerReference: String, restartPageNumbers: Bool) -> String {
        var xml = "<w:sectPr>"
        xml += "<w:footerReference w:type=\"default\" r:id=\"\(footerReference)\"/>"
        if restartPageNumbers { xml += "<w:pgNumType w:start=\"1\"/>" }
        xml += "<w:pgSz w:w=\"11906\" w:h=\"16838\"/>"
        xml += "<w:pgMar w:top=\"1440\" w:right=\"1440\" w:bottom=\"1440\" w:left=\"1440\" w:header=\"709\" w:footer=\"709\" w:gutter=\"0\"/>"
        xml += "<w:cols w:space=\"708\"/>"
        xml += "<w:docGrid w:linePitch=\"312\"/>"
        xml += "</w:sectPr>"
        return xml
    }

    // MARK: - Properties

    private static func corePropertiesXML(for manuscript: UDaExportManuscript) -> String {
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime]
        let timestamp = formatter.string(from: manuscript.metadata.createdAt)
        let creator = manuscript.metadata.author.isEmpty ? "UDaInkPrompt" : manuscript.metadata.author
        return """
        <?xml version="1.0" encoding="UTF-8" standalone="yes"?>
        <cp:coreProperties xmlns:cp="http://schemas.openxmlformats.org/package/2006/metadata/core-properties" xmlns:dc="http://purl.org/dc/elements/1.1/" xmlns:dcterms="http://purl.org/dc/terms/" xmlns:dcmitype="http://purl.org/dc/dcmitype/" xmlns:xsi="http://www.w3.org/2001/XMLSchema-instance">
        <dc:title>\(xmlEscaped(manuscript.metadata.bookTitle))</dc:title>
        <dc:creator>\(xmlEscaped(creator))</dc:creator>
        <cp:lastModifiedBy>\(xmlEscaped(creator))</cp:lastModifiedBy>
        <dc:description>由 UDaInkPrompt 导出</dc:description>
        <dcterms:created xsi:type="dcterms:W3CDTF">\(timestamp)</dcterms:created>
        <dcterms:modified xsi:type="dcterms:W3CDTF">\(timestamp)</dcterms:modified>
        </cp:coreProperties>
        """
    }

    private static let appPropertiesXML = """
    <?xml version="1.0" encoding="UTF-8" standalone="yes"?>
    <Properties xmlns="http://schemas.openxmlformats.org/officeDocument/2006/extended-properties" xmlns:vt="http://schemas.openxmlformats.org/officeDocument/2006/docPropsVTypes">
    <Application>UDaInkPrompt</Application>
    <DocSecurity>0</DocSecurity>
    <ScaleCrop>false</ScaleCrop>
    <Company></Company>
    <AppVersion>1.1.0</AppVersion>
    </Properties>
    """

    private static let settingsXML = """
    <?xml version="1.0" encoding="UTF-8" standalone="yes"?>
    <w:settings xmlns:w="http://schemas.openxmlformats.org/wordprocessingml/2006/main">
    <w:zoom w:percent="100"/>
    <w:updateFields w:val="true"/>
    <w:defaultTabStop w:val="420"/>
    <w:characterSpacingControl w:val="compressPunctuation"/>
    <w:compat>
    <w:compatSetting w:name="compatibilityMode" w:uri="http://schemas.microsoft.com/office/word" w:val="15"/>
    </w:compat>
    </w:settings>
    """

    private static let frontFooterXML = """
    <?xml version="1.0" encoding="UTF-8" standalone="yes"?>
    <w:footer xmlns:w="http://schemas.openxmlformats.org/wordprocessingml/2006/main" xmlns:r="http://schemas.openxmlformats.org/officeDocument/2006/relationships">
    <w:p/>
    </w:footer>
    """

    private static let bodyFooterXML = """
    <?xml version="1.0" encoding="UTF-8" standalone="yes"?>
    <w:footer xmlns:w="http://schemas.openxmlformats.org/wordprocessingml/2006/main" xmlns:r="http://schemas.openxmlformats.org/officeDocument/2006/relationships">
    <w:p>
    <w:pPr><w:jc w:val="center"/></w:pPr>
    <w:fldSimple w:instr=" PAGE ">
    <w:r><w:rPr><w:rFonts w:ascii="Times New Roman" w:eastAsia="宋体" w:hAnsi="SimSun"/><w:sz w:val="18"/></w:rPr><w:t>1</w:t></w:r>
    </w:fldSimple>
    </w:p>
    </w:footer>
    """

    private static let contentTypesXML = """
    <?xml version="1.0" encoding="UTF-8" standalone="yes"?>
    <Types xmlns="http://schemas.openxmlformats.org/package/2006/content-types">
    <Default Extension="rels" ContentType="application/vnd.openxmlformats-package.relationships+xml"/>
    <Default Extension="xml" ContentType="application/xml"/>
    <Override PartName="/word/document.xml" ContentType="application/vnd.openxmlformats-officedocument.wordprocessingml.document.main+xml"/>
    <Override PartName="/word/styles.xml" ContentType="application/vnd.openxmlformats-officedocument.wordprocessingml.styles+xml"/>
    <Override PartName="/word/settings.xml" ContentType="application/vnd.openxmlformats-officedocument.wordprocessingml.settings+xml"/>
    <Override PartName="/word/footer-front.xml" ContentType="application/vnd.openxmlformats-officedocument.wordprocessingml.footer+xml"/>
    <Override PartName="/word/footer-body.xml" ContentType="application/vnd.openxmlformats-officedocument.wordprocessingml.footer+xml"/>
    <Override PartName="/docProps/core.xml" ContentType="application/vnd.openxmlformats-package.core-properties+xml"/>
    <Override PartName="/docProps/app.xml" ContentType="application/vnd.openxmlformats-officedocument.extended-properties+xml"/>
    </Types>
    """

    private static let rootRelationshipsXML = """
    <?xml version="1.0" encoding="UTF-8" standalone="yes"?>
    <Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">
    <Relationship Id="rId1" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/officeDocument" Target="word/document.xml"/>
    <Relationship Id="rId2" Type="http://schemas.openxmlformats.org/package/2006/relationships/metadata/core-properties" Target="docProps/core.xml"/>
    <Relationship Id="rId3" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/extended-properties" Target="docProps/app.xml"/>
    </Relationships>
    """

    private static let documentRelationshipsXML = """
    <?xml version="1.0" encoding="UTF-8" standalone="yes"?>
    <Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">
    <Relationship Id="rIdStyles" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/styles" Target="styles.xml"/>
    <Relationship Id="rIdSettings" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/settings" Target="settings.xml"/>
    <Relationship Id="rIdFooterFront" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/footer" Target="footer-front.xml"/>
    <Relationship Id="rIdFooterBody" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/footer" Target="footer-body.xml"/>
    </Relationships>
    """

    // MARK: - Styles

    private static let stylesXML = """
    <?xml version="1.0" encoding="UTF-8" standalone="yes"?>
    <w:styles xmlns:w="http://schemas.openxmlformats.org/wordprocessingml/2006/main">
    <w:docDefaults>
    <w:rPrDefault><w:rPr><w:rFonts w:ascii="Times New Roman" w:eastAsia="宋体" w:hAnsi="SimSun"/><w:sz w:val="24"/><w:szCs w:val="24"/></w:rPr></w:rPrDefault>
    <w:pPrDefault><w:pPr><w:spacing w:after="0"/></w:pPr></w:pPrDefault>
    </w:docDefaults>
    <w:style w:type="paragraph" w:default="1" w:styleId="Normal"><w:name w:val="Normal"/><w:qFormat/></w:style>
    <w:style w:type="paragraph" w:styleId="BodyText">
    <w:name w:val="正文"/><w:basedOn w:val="Normal"/><w:qFormat/>
    <w:pPr><w:jc w:val="both"/><w:ind w:firstLineChars="200" w:firstLine="480"/><w:spacing w:line="360" w:lineRule="auto" w:after="0"/></w:pPr>
    <w:rPr><w:rFonts w:ascii="Times New Roman" w:eastAsia="宋体" w:hAnsi="SimSun"/><w:sz w:val="24"/><w:szCs w:val="24"/></w:rPr>
    </w:style>
    <w:style w:type="paragraph" w:styleId="Quote">
    <w:name w:val="引用"/><w:basedOn w:val="BodyText"/><w:qFormat/>
    <w:pPr><w:ind w:left="480" w:right="240" w:firstLine="0"/><w:spacing w:line="360" w:lineRule="auto"/></w:pPr>
    <w:rPr><w:i/><w:iCs/></w:rPr>
    </w:style>
    <w:style w:type="paragraph" w:styleId="ListParagraph">
    <w:name w:val="列表段落"/><w:basedOn w:val="BodyText"/><w:qFormat/>
    <w:pPr><w:ind w:left="480" w:firstLine="0"/><w:spacing w:line="360" w:lineRule="auto" w:after="120"/></w:pPr>
    </w:style>
    <w:style w:type="paragraph" w:styleId="VolumeTitle">
    <w:name w:val="卷标题"/><w:basedOn w:val="Normal"/><w:qFormat/>
    <w:pPr><w:jc w:val="center"/><w:spacing w:before="2400" w:after="480"/><w:outlineLvl w:val="0"/><w:keepNext/></w:pPr>
    <w:rPr><w:rFonts w:ascii="Arial" w:eastAsia="黑体" w:hAnsi="Arial"/><w:b/><w:sz w:val="40"/><w:szCs w:val="40"/></w:rPr>
    </w:style>
    <w:style w:type="paragraph" w:styleId="PartTitle">
    <w:name w:val="篇标题"/><w:basedOn w:val="Normal"/><w:qFormat/>
    <w:pPr><w:jc w:val="center"/><w:spacing w:before="1440" w:after="360"/><w:outlineLvl w:val="1"/><w:keepNext/></w:pPr>
    <w:rPr><w:rFonts w:ascii="Arial" w:eastAsia="黑体" w:hAnsi="Arial"/><w:b/><w:sz w:val="32"/><w:szCs w:val="32"/></w:rPr>
    </w:style>
    <w:style w:type="paragraph" w:styleId="ChapterTitle">
    <w:name w:val="章标题"/><w:basedOn w:val="Normal"/><w:qFormat/>
    <w:pPr><w:jc w:val="left"/><w:spacing w:before="360" w:after="240"/><w:outlineLvl w:val="2"/><w:keepNext/></w:pPr>
    <w:rPr><w:rFonts w:ascii="Arial" w:eastAsia="黑体" w:hAnsi="Arial"/><w:b/><w:sz w:val="28"/><w:szCs w:val="28"/></w:rPr>
    </w:style>
    <w:style w:type="paragraph" w:styleId="Heading1">
    <w:name w:val="heading 1"/><w:basedOn w:val="Normal"/><w:next w:val="BodyText"/><w:qFormat/>
    <w:pPr><w:jc w:val="center"/><w:spacing w:before="1440" w:after="360"/><w:outlineLvl w:val="0"/><w:keepNext/></w:pPr>
    <w:rPr><w:rFonts w:ascii="Arial" w:eastAsia="黑体" w:hAnsi="Arial"/><w:b/><w:sz w:val="32"/><w:szCs w:val="32"/></w:rPr>
    </w:style>
    <w:style w:type="paragraph" w:styleId="Heading2">
    <w:name w:val="heading 2"/><w:basedOn w:val="Normal"/><w:next w:val="ChapterTitle"/><w:qFormat/>
    <w:pPr><w:jc w:val="left"/><w:spacing w:before="1440" w:after="360"/><w:outlineLvl w:val="1"/><w:keepNext/></w:pPr>
    <w:rPr><w:rFonts w:ascii="Arial" w:eastAsia="黑体" w:hAnsi="Arial"/><w:b/><w:sz w:val="30"/><w:szCs w:val="30"/></w:rPr>
    </w:style>
    <w:style w:type="paragraph" w:styleId="Heading3">
    <w:name w:val="heading 3"/><w:basedOn w:val="Normal"/><w:next w:val="BodyText"/><w:qFormat/>
    <w:pPr><w:jc w:val="left"/><w:spacing w:before="360" w:after="240"/><w:outlineLvl w:val="2"/><w:keepNext/></w:pPr>
    <w:rPr><w:rFonts w:ascii="Arial" w:eastAsia="黑体" w:hAnsi="Arial"/><w:b/><w:sz w:val="28"/><w:szCs w:val="28"/></w:rPr>
    </w:style>
    <w:style w:type="paragraph" w:styleId="MDHeading1">
    <w:name w:val="正文 Markdown 标题 1"/><w:basedOn w:val="BodyText"/><w:qFormat/>
    <w:pPr><w:spacing w:before="240" w:after="120"/><w:outlineLvl w:val="9"/><w:keepNext/></w:pPr>
    <w:rPr><w:b/><w:sz w:val="28"/><w:szCs w:val="28"/></w:rPr>
    </w:style>
    <w:style w:type="paragraph" w:styleId="MDHeading2">
    <w:name w:val="正文 Markdown 标题 2"/><w:basedOn w:val="BodyText"/><w:qFormat/>
    <w:pPr><w:spacing w:before="200" w:after="100"/><w:outlineLvl w:val="9"/><w:keepNext/></w:pPr>
    <w:rPr><w:b/><w:sz w:val="26"/><w:szCs w:val="26"/></w:rPr>
    </w:style>
    <w:style w:type="paragraph" w:styleId="MDHeading3">
    <w:name w:val="正文 Markdown 标题 3"/><w:basedOn w:val="BodyText"/><w:qFormat/>
    <w:pPr><w:spacing w:before="160" w:after="80"/><w:outlineLvl w:val="9"/><w:keepNext/></w:pPr>
    <w:rPr><w:b/><w:sz w:val="24"/><w:szCs w:val="24"/></w:rPr>
    </w:style>
    <w:style w:type="paragraph" w:styleId="CoverTitle">
    <w:name w:val="封面书名"/><w:basedOn w:val="Normal"/><w:qFormat/>
    <w:pPr><w:jc w:val="center"/><w:spacing w:before="600" w:after="360"/></w:pPr>
    <w:rPr><w:rFonts w:ascii="Arial" w:eastAsia="黑体" w:hAnsi="Arial"/><w:b/><w:sz w:val="52"/><w:szCs w:val="52"/></w:rPr>
    </w:style>
    <w:style w:type="paragraph" w:styleId="CoverAuthor">
    <w:name w:val="封面作者"/><w:basedOn w:val="Normal"/><w:qFormat/>
    <w:pPr><w:jc w:val="center"/><w:spacing w:after="240"/></w:pPr>
    <w:rPr><w:rFonts w:ascii="Times New Roman" w:eastAsia="宋体" w:hAnsi="SimSun"/><w:sz w:val="28"/><w:szCs w:val="28"/></w:rPr>
    </w:style>
    <w:style w:type="paragraph" w:styleId="CoverMeta">
    <w:name w:val="封面信息"/><w:basedOn w:val="Normal"/><w:qFormat/>
    <w:pPr><w:jc w:val="center"/><w:spacing w:after="120"/></w:pPr>
    <w:rPr><w:rFonts w:ascii="Times New Roman" w:eastAsia="宋体" w:hAnsi="SimSun"/><w:color w:val="777777"/><w:sz w:val="22"/><w:szCs w:val="22"/></w:rPr>
    </w:style>
    <w:style w:type="paragraph" w:styleId="TOCHeading">
    <w:name w:val="目录标题"/><w:basedOn w:val="Normal"/><w:qFormat/>
    <w:pPr><w:jc w:val="center"/><w:spacing w:before="720" w:after="360"/></w:pPr>
    <w:rPr><w:rFonts w:ascii="Arial" w:eastAsia="黑体" w:hAnsi="Arial"/><w:b/><w:sz w:val="40"/><w:szCs w:val="40"/></w:rPr>
    </w:style>
    <w:style w:type="paragraph" w:styleId="TOC1">
    <w:name w:val="toc 1"/><w:basedOn w:val="Normal"/><w:next w:val="TOC1"/>
    <w:pPr><w:spacing w:after="120"/></w:pPr>
    <w:rPr><w:sz w:val="22"/><w:szCs w:val="22"/></w:rPr>
    </w:style>
    </w:styles>
    """

    // MARK: - XML

    private static func xmlEscaped(_ string: String) -> String {
        let valid = string.filter { character in
            guard let scalar = character.unicodeScalars.first else { return false }
            return !(0x00...0x08).contains(scalar.value)
                && !(0x0B...0x0C).contains(scalar.value)
                && !(0x0E...0x1F).contains(scalar.value)
                && scalar.value != 0xFFFE
                && scalar.value != 0xFFFF
        }
        return valid
            .replacingOccurrences(of: "&", with: "&amp;")
            .replacingOccurrences(of: "<", with: "&lt;")
            .replacingOccurrences(of: ">", with: "&gt;")
            .replacingOccurrences(of: "\"", with: "&quot;")
            .replacingOccurrences(of: "'", with: "&apos;")
    }
}
