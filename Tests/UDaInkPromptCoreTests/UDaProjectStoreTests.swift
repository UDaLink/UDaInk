import XCTest
@testable import UDaInkPromptCore

final class UDaProjectStoreTests: XCTestCase {
    private var tempRoot: URL!

    override func setUpWithError() throws {
        tempRoot = FileManager.default.temporaryDirectory
            .appendingPathComponent("UDaInkPromptTests-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: tempRoot, withIntermediateDirectories: true)
    }

    override func tearDownWithError() throws {
        if let tempRoot {
            try? FileManager.default.removeItem(at: tempRoot)
        }
    }

    func testCreateWritesReadablePackage() throws {
        let url = tempRoot.appendingPathComponent("测试书.udaink")
        let document = try UDaProjectStore.create(at: url, title: "测试书", author: "作者", genre: "仙侠")

        let fm = FileManager.default
        XCTAssertTrue(fm.fileExists(atPath: url.appendingPathComponent("project.json").path))
        XCTAssertTrue(fm.fileExists(atPath: url.appendingPathComponent("prompts/global.md").path))
        XCTAssertTrue(fm.fileExists(atPath: url.appendingPathComponent("volumes/\(document.project.volumes[0].id.uuidString)/outline.md").path))
        XCTAssertTrue(fm.fileExists(atPath: url.appendingPathComponent("assets").path))

        let globalPrompt = try String(contentsOf: url.appendingPathComponent("prompts/global.md"), encoding: .utf8)
        XCTAssertFalse(globalPrompt.isEmpty)
        XCTAssertEqual(document.project.taskTemplates.count, UDaTaskKind.allCases.count)
        XCTAssertEqual(document.project.numberingMode, .hierarchical)
        XCTAssertEqual(document.project.volumes.first?.title, "")
        XCTAssertEqual(document.project.volumes.first?.parts.count, 1)
        XCTAssertEqual(document.project.volumes.first?.parts.first?.title, "")
        XCTAssertEqual(document.project.volumes.first?.parts.first?.chapters.first?.title, "")
        let numbering = UDaNumbering.assignments(for: document.project)
        XCTAssertEqual(numbering.volumeNumber(for: document.project.volumes[0]), 1)
        XCTAssertEqual(numbering.partNumber(for: document.project.volumes[0].parts[0]), 1)
        XCTAssertEqual(numbering.chapterNumber(for: document.project.volumes[0].parts[0].chapters[0]), 1)
    }

    func testRoundTripPreservesTextAndStructure() throws {
        let url = tempRoot.appendingPathComponent("往返.udaink")
        var document = try UDaProjectStore.create(at: url, title: "往返", author: "某作者", genre: "玄幻")

        document.project.globalPrompt = "全局设定：九州大陆。"
        document.project.volumes[0].parts[0].chapters[0].content = "正文第一段。\n第二段。"
        document.project.volumes[0].parts[0].chapters[0].outline = "本章大纲"
        document.project.volumes[0].parts[0].chapters[0].summary = "本章简介"
        document.project.volumes[0].prompt = "本卷提示词"
        document.project.volumes[0].outline = "本卷大纲"
        document.project.volumes[0].parts[0].prompt = "本篇提示词"
        document.project.volumes[0].parts[0].outline = "本篇大纲"
        document.project.volumes[0].parts[0].summary = "本篇简介"

        var asset = UDaAsset(title: "境界体系", category: "世界观", content: "炼气、筑基、金丹")
        UDaAssetService.freeze(&asset, note: "初版")
        document.assets = [asset]

        document.sessions = [
            UDaRoleplaySession(
                title: "山门夜谈",
                scene: "青云山，夜。",
                transcript: [
                    UDaTranscriptEntry(kind: .director, speakerName: "导演", text: "山风掠过。"),
                    UDaTranscriptEntry(kind: .character, speakerName: "林惊鸿", text: "师兄，你看那是什么？", characterAssetID: asset.id)
                ]
            )
        ]

        try UDaProjectStore.save(document, to: url)
        let loaded = try UDaProjectStore.load(from: url)

        XCTAssertEqual(loaded.project.title, "往返")
        XCTAssertEqual(loaded.project.author, "某作者")
        XCTAssertEqual(loaded.project.genre, "玄幻")
        XCTAssertEqual(loaded.project.globalPrompt, "全局设定：九州大陆。")
        XCTAssertEqual(loaded.project.volumes[0].outline, "本卷大纲")
        XCTAssertEqual(loaded.project.volumes[0].prompt, "本卷提示词")
        XCTAssertEqual(loaded.project.volumes[0].parts[0].title, "")
        XCTAssertEqual(loaded.project.volumes[0].parts[0].outline, "本篇大纲")
        XCTAssertEqual(loaded.project.volumes[0].parts[0].summary, "本篇简介")
        XCTAssertEqual(loaded.project.volumes[0].parts[0].prompt, "本篇提示词")
        XCTAssertEqual(loaded.project.volumes[0].parts[0].chapters[0].content, "正文第一段。\n第二段。")
        XCTAssertEqual(loaded.project.volumes[0].parts[0].chapters[0].outline, "本章大纲")
        XCTAssertEqual(loaded.project.volumes[0].parts[0].chapters[0].summary, "本章简介")
        XCTAssertEqual(loaded.assets.count, 1)
        XCTAssertEqual(loaded.assets[0].content, "炼气、筑基、金丹")
        XCTAssertTrue(loaded.assets[0].isFrozen)
        XCTAssertEqual(loaded.assets[0].versions.count, 1)
        XCTAssertEqual(loaded.assets[0].versions[0].note, "初版")
        XCTAssertEqual(loaded.sessions.count, 1)
        XCTAssertEqual(loaded.sessions[0].transcript.count, 2)
        XCTAssertEqual(loaded.sessions[0].transcript[1].text, "师兄，你看那是什么？")
    }

    func testLoadRejectsPlainFolder() throws {
        let folder = tempRoot.appendingPathComponent("普通文件夹", isDirectory: true)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        XCTAssertThrowsError(try UDaProjectStore.load(from: folder))
    }

    func testSaveIsIdempotentForVersions() throws {
        let url = tempRoot.appendingPathComponent("版本.udaink")
        var document = try UDaProjectStore.create(at: url, title: "版本", genre: "武侠")
        var asset = UDaAsset(title: "剑法", content: "第一版")
        UDaAssetService.freeze(&asset)
        document.assets = [asset]
        try UDaProjectStore.save(document, to: url)
        try UDaProjectStore.save(document, to: url)
        let loaded = try UDaProjectStore.load(from: url)
        XCTAssertEqual(loaded.assets[0].versions.count, 1)
        XCTAssertEqual(loaded.assets[0].content, "第一版")
    }

    func testLegacyVolumeChaptersAreWrappedIntoFirstPart() throws {
        let url = tempRoot.appendingPathComponent("旧结构.udaink")
        let fm = FileManager.default
        try fm.createDirectory(at: url, withIntermediateDirectories: true)

        let projectID = UUID()
        let volumeID = UUID()
        let chapterID = UUID()
        let date = "2026-11-29T00:00:00Z"
        let volumeURL = url.appendingPathComponent("volumes/\(volumeID.uuidString)")
        let chapterURL = volumeURL.appendingPathComponent("chapters/\(chapterID.uuidString)")
        try fm.createDirectory(at: chapterURL, withIntermediateDirectories: true)
        try "旧卷大纲".write(to: volumeURL.appendingPathComponent("outline.md"), atomically: true, encoding: .utf8)
        try "旧卷提示词".write(to: volumeURL.appendingPathComponent("prompt.md"), atomically: true, encoding: .utf8)
        try "旧章内容".write(to: chapterURL.appendingPathComponent("content.md"), atomically: true, encoding: .utf8)
        try "旧章大纲".write(to: chapterURL.appendingPathComponent("outline.md"), atomically: true, encoding: .utf8)

        let json: [String: Any] = [
            "schemaVersion": 1,
            "id": projectID.uuidString,
            "title": "旧项目",
            "author": "旧作者",
            "genre": "仙侠",
            "createdAt": date,
            "updatedAt": date,
            "volumes": [[
                "id": volumeID.uuidString,
                "title": "第一卷",
                "chapters": [[
                    "id": chapterID.uuidString,
                    "title": "第一章",
                    "status": "draft",
                    "updatedAt": date,
                ]],
            ]],
            "assets": [],
            "taskTemplates": [[
                "id": UUID().uuidString,
                "kind": "chapterCatalog",
                "name": "章节目录",
                "prompt": UDaTaskDefaults.legacyChapterCatalogPrompt,
            ]],
        ]
        let data = try JSONSerialization.data(withJSONObject: json, options: [.prettyPrinted, .sortedKeys])
        try data.write(to: url.appendingPathComponent("project.json"), options: .atomic)

        let loaded = try UDaProjectStore.load(from: url)
        XCTAssertEqual(loaded.project.volumes.count, 1)
        XCTAssertEqual(loaded.project.volumes[0].parts.count, 1)
        XCTAssertEqual(loaded.project.volumes[0].parts[0].title, "")
        XCTAssertEqual(loaded.project.volumes[0].parts[0].chapters.count, 1)
        XCTAssertEqual(loaded.project.volumes[0].parts[0].chapters[0].title, "第一章")
        XCTAssertEqual(loaded.project.volumes[0].parts[0].chapters[0].content, "旧章内容")
        XCTAssertEqual(loaded.project.taskTemplates.count, UDaTaskKind.allCases.count)
        let catalogTemplate = try XCTUnwrap(loaded.project.taskTemplates.first(where: { $0.kind == .chapterCatalog }))
        XCTAssertTrue(catalogTemplate.prompt.contains("本篇"), "旧默认模板应升级为篇级文案")

        try UDaProjectStore.save(loaded, to: url)
        let saved = try UDaProjectStore.load(from: url)
        XCTAssertEqual(saved.project.volumes[0].parts[0].title, "")
        XCTAssertEqual(saved.project.volumes[0].parts[0].chapters[0].content, "旧章内容")
    }

    func testNumberingModeAndNumberedFlagsRoundTrip() throws {
        let url = tempRoot.appendingPathComponent("编号.udaink")
        var document = try UDaProjectStore.create(at: url, title: "编号", genre: "仙侠")
        document.project.numberingMode = .unified
        document.project.volumes[0].isNumbered = false
        document.project.volumes[0].parts[0].isNumbered = false
        document.project.volumes[0].parts[0].chapters[0].isNumbered = false
        try UDaProjectStore.save(document, to: url)

        let loaded = try UDaProjectStore.load(from: url)
        XCTAssertEqual(loaded.project.numberingMode, .unified)
        XCTAssertFalse(loaded.project.volumes[0].isNumbered)
        XCTAssertFalse(loaded.project.volumes[0].parts[0].isNumbered)
        XCTAssertFalse(loaded.project.volumes[0].parts[0].chapters[0].isNumbered)

        let json = try String(contentsOf: url.appendingPathComponent("project.json"), encoding: .utf8)
        XCTAssertTrue(json.contains("\"numberingMode\""))
        XCTAssertTrue(json.contains("\"isNumbered\""))
        XCTAssertTrue(json.contains("\"schemaVersion\" : 3"))
    }

}
