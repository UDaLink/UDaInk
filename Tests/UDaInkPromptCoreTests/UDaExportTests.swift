import XCTest
@testable import UDaInkPromptCore

final class UDaExportTests: XCTestCase {
    private func sampleDocument() -> UDaProjectDocument {
        let chapterWithProse = UDaChapter(
            title: "灯骨",
            content: """
            # 开篇

            雨落在青石板上，**灯影**在门缝里摇晃。

            > 修灯的人，先要学会等。

            - 第一件事：熄灯
            - 第二件事：听雨
            """
        )
        let emptyChapter = UDaChapter(title: "空章", content: "   \n")
        let secondProse = UDaChapter(
            title: "照夜",
            content: "他提着灯走进雨里。\n\n那一夜，青川的灯全亮了。"
        )
        let partOne = UDaPart(title: "雨夜修灯", chapters: [chapterWithProse, emptyChapter])
        let partTwo = UDaPart(title: "空篇", chapters: [])
        let volumeOne = UDaVolume(title: "青川灯影", parts: [partOne, partTwo])
        let partThree = UDaPart(title: "长街", chapters: [secondProse])
        let volumeTwo = UDaVolume(title: "照夜行", parts: [partThree])
        let project = UDaProject(
            title: "照夜行",
            author: "UDaLink",
            genre: "仙侠",
            volumes: [volumeOne, volumeTwo],
            numberingMode: .hierarchical
        )
        return UDaProjectDocument(project: project)
    }

    func testWholeBookExportBuildsManuscriptAndTextFormats() throws {
        let document = sampleDocument()
        let manuscript = try UDaExportBuilder.build(document: document, scope: .wholeBook)

        XCTAssertEqual(manuscript.exportedChapterCount, 2)
        XCTAssertEqual(manuscript.skippedChapterCount, 1)
        XCTAssertTrue(manuscript.includesCover)
        XCTAssertTrue(manuscript.includesTableOfContents)
        XCTAssertEqual(
            manuscript.blocks.map(\.kind),
            [.volume, .part, .chapter, .part, .volume, .part, .chapter]
        )
        XCTAssertEqual(manuscript.blocks.first?.displayTitle, "第1卷 · 青川灯影")
        XCTAssertEqual(manuscript.blocks[1].displayTitle, "第1篇 · 雨夜修灯")
        XCTAssertEqual(manuscript.blocks[2].displayTitle, "第1章 · 灯骨")
        XCTAssertEqual(manuscript.blocks[3].displayTitle, "第2篇 · 空篇")
        XCTAssertEqual(manuscript.blocks[4].displayTitle, "第2卷 · 照夜行")
        XCTAssertEqual(manuscript.blocks[6].displayTitle, "第1章 · 照夜")
        XCTAssertEqual(manuscript.tocEntries.count, 7)
        XCTAssertEqual(manuscript.tocEntries.map(\.level), [1, 2, 3, 2, 1, 2, 3])

        let markdown = UDaExportTextRenderer.markdown(for: manuscript)
        XCTAssertTrue(markdown.contains("# 照夜行"))
        XCTAssertTrue(markdown.contains("**作者：** UDaLink"))
        XCTAssertTrue(markdown.contains("## 目录"))
        XCTAssertTrue(markdown.contains("## 第1卷 · 青川灯影"))
        XCTAssertTrue(markdown.contains("### 第1篇 · 雨夜修灯"))
        XCTAssertTrue(markdown.contains("#### 第1章 · 灯骨"))
        XCTAssertFalse(markdown.contains("空章"))
        XCTAssertTrue(markdown.contains("> 修灯的人"))

        let plain = UDaExportTextRenderer.plainText(for: manuscript)
        XCTAssertFalse(plain.contains("**"))
        XCTAssertFalse(plain.contains("# 开篇"))
        XCTAssertTrue(plain.contains("开篇"))
        XCTAssertTrue(plain.contains("· 第一件事：熄灯"))
        XCTAssertFalse(plain.contains("空章"))
        XCTAssertEqual(UDaExportTextRenderer.plainText(for: manuscript).contains("第1卷 · 青川灯影"), true)
    }

    func testChapterScopeHasNoCoverOrTOC() throws {
        let document = sampleDocument()
        let chapter = document.project.volumes[1].parts[0].chapters[0]
        let manuscript = try UDaExportBuilder.build(document: document, scope: .chapter(chapter.id))

        XCTAssertFalse(manuscript.includesCover)
        XCTAssertFalse(manuscript.includesTableOfContents)
        XCTAssertNil(manuscript.scopeTitle)
        XCTAssertEqual(manuscript.blocks.count, 1)
        XCTAssertEqual(manuscript.blocks[0].displayTitle, "第1章 · 照夜")
        XCTAssertEqual(manuscript.exportedChapterCount, 1)
        XCTAssertEqual(manuscript.skippedChapterCount, 0)
        XCTAssertTrue(manuscript.suggestedBaseName.hasPrefix("照夜行 - 第1章 · 照夜"))

        let markdown = UDaExportTextRenderer.markdown(for: manuscript)
        XCTAssertFalse(markdown.contains("目录"))
        XCTAssertTrue(markdown.hasPrefix("# 第1章 · 照夜"))
    }

    func testEmptyScopeThrowsNoProse() throws {
        let document = sampleDocument()
        let empty = document.project.volumes[0].parts[1]
        XCTAssertThrowsError(try UDaExportBuilder.build(document: document, scope: .part(empty.id))) { error in
            XCTAssertEqual(error as? UDaExportError, .noProse)
        }
    }

    func testVolumeAndPartScopesKeepTheirOwnTitlePage() throws {
        let document = sampleDocument()
        let volume = document.project.volumes[0]
        let volumeManuscript = try UDaExportBuilder.build(document: document, scope: .volume(volume.id))

        XCTAssertFalse(volumeManuscript.includesCover)
        XCTAssertTrue(volumeManuscript.includesTableOfContents)
        XCTAssertEqual(volumeManuscript.scopeTitle, "第1卷 · 青川灯影")
        XCTAssertEqual(volumeManuscript.exportedChapterCount, 1)
        XCTAssertEqual(volumeManuscript.skippedChapterCount, 1)
        XCTAssertEqual(volumeManuscript.blocks.map(\.kind), [.part, .chapter, .part])

        let part = volume.parts[0]
        let partManuscript = try UDaExportBuilder.build(document: document, scope: .part(part.id))
        XCTAssertFalse(partManuscript.includesCover)
        XCTAssertTrue(partManuscript.includesTableOfContents)
        XCTAssertEqual(partManuscript.scopeTitle, "第1篇 · 雨夜修灯")
        XCTAssertEqual(partManuscript.blocks.map(\.kind), [.chapter])
        XCTAssertTrue(partManuscript.suggestedBaseName.hasPrefix("照夜行 - 第1篇 · 雨夜修灯"))
    }

    func testServiceWritesAllFormatsAndDetectsCollisions() throws {
        let document = sampleDocument()
        let manuscript = try UDaExportBuilder.build(document: document, scope: .wholeBook)
        let directory = FileManager.default.temporaryDirectory
            .appendingPathComponent("UDaExportTests-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }

        let baseName = "照夜行 / 第一卷: 测试"
        let results = try UDaExportService.export(
            manuscript: manuscript,
            formats: UDaExportFormat.allCases,
            baseName: baseName,
            directory: directory
        )

        XCTAssertEqual(results.count, 4)
        XCTAssertEqual(Set(results.map(\.format)), Set(UDaExportFormat.allCases))
        for result in results {
            XCTAssertTrue(FileManager.default.fileExists(atPath: result.url.path))
            XCTAssertEqual(result.url.lastPathComponent, "照夜行 第一卷 测试.\(result.format.fileExtension)")
            let size = try FileManager.default.attributesOfItem(atPath: result.url.path)[.size] as? Int ?? 0
            XCTAssertGreaterThan(size, 200)
        }
        XCTAssertEqual(
            UDaExportService.existingFileURLs(
                baseName: baseName,
                formats: UDaExportFormat.allCases,
                directory: directory
            ).count,
            4
        )
    }

    func testDOCXAndPDFDataSignatures() throws {
        let document = sampleDocument()
        let manuscript = try UDaExportBuilder.build(document: document, scope: .wholeBook)
        let docx = try UDaExportDOCXRenderer.data(for: manuscript)
        XCTAssertTrue(docx.starts(with: Data([0x50, 0x4B, 0x03, 0x04])))
        XCTAssertTrue(String(data: docx, encoding: .utf8)?.contains("word/document.xml") == true || containsFileName(docx, "word/document.xml"))

        let pdf = try UDaExportPDFRenderer.data(for: manuscript)
        XCTAssertTrue(pdf.starts(with: Data("%PDF".utf8)))
        XCTAssertGreaterThan(pdf.count, 4_000)
    }

    func testSanitizedFileName() {
        XCTAssertEqual(UDaExportBuilder.sanitizedFileName("照夜行 / 第1章: 灯骨?"), "照夜行 第1章 灯骨")
        XCTAssertEqual(UDaExportBuilder.sanitizedFileName("   "), "未命名作品")
    }

    private func containsFileName(_ data: Data, _ name: String) -> Bool {
        guard let bytes = name.data(using: .utf8) else { return false }
        return data.range(of: bytes) != nil
    }
}
