import XCTest
import UDaInkPromptCore
@testable import UDaInkPromptUI
@testable import UDaInkPromptAI

/// UI 层（AppState）集成测试：不启动窗口，直接验证“打开项目 → 拼装 → 采用 → 固化拦截”的完整链路。
@MainActor
final class UDaAppStateTests: XCTestCase {
    private var temporaryDirectories: [URL] = []

    override func tearDownWithError() throws {
        for url in temporaryDirectories {
            try? FileManager.default.removeItem(at: url)
        }
        temporaryDirectories.removeAll()
        try super.tearDownWithError()
    }

    private var exampleURL: URL {
        URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .appendingPathComponent("Examples/DemoXianxia.udaink", isDirectory: true)
    }

    private func makeState() throws -> UDaAppState {
        let directory = URL(fileURLWithPath: NSTemporaryDirectory())
            .appendingPathComponent("UDaInkPromptUITests-\(UUID().uuidString)", isDirectory: true)
        temporaryDirectories.append(directory)
        let store = UDaSettingsStore(directoryURL: directory)
        return UDaAppState(settingsStore: store)
    }

    /// 测试会写回项目，必须打开仓库示例的临时副本，绝不能污染被版本控制的 Examples。
    private func makeExampleCopy() throws -> URL {
        let directory = URL(fileURLWithPath: NSTemporaryDirectory())
            .appendingPathComponent("UDaInkPromptExample-\(UUID().uuidString)", isDirectory: true)
        temporaryDirectories.append(directory)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let copy = directory.appendingPathComponent("DemoXianxia.udaink", isDirectory: true)
        try FileManager.default.copyItem(at: exampleURL, to: copy)
        return copy
    }

    func testOpenExampleAndComposeChapterPrompt() throws {
        try XCTSkipUnless(FileManager.default.fileExists(atPath: exampleURL.path), "示例项目不存在。")
        let state = try makeState()
        state.openProject(at: try makeExampleCopy())

        let document = try XCTUnwrap(state.document)
        XCTAssertEqual(document.project.title, "照夜行")
        XCTAssertEqual(document.project.volumes.count, 2)

        let volume = try XCTUnwrap(document.project.volumes.first)
        let chapter = try XCTUnwrap(volume.chapters.first)
        state.openTab(.chapter(chapter.id))
        XCTAssertEqual(state.currentTab?.kind, .chapter(chapter.id))

        state.mutateDocument { doc in
            guard let index = doc.project.taskTemplates.firstIndex(where: { $0.kind == .prose }) else { return }
            doc.project.taskTemplates[index].prompt += "\n必须遵守{{asset:灯境九阶}}"
        }

        let context = UDaGenerationContext(
            taskKind: .prose,
            target: .chapterContent(chapter.id),
            suggestedTitle: "续写测试"
        )
        let composed = try XCTUnwrap(state.composition(for: context, instruction: "续写三百字"))
        let combined = composed.systemPrompt + "\n" + composed.userPrompt
        XCTAssertTrue(combined.contains("本章大纲"), "章节生成必须自动带入本章大纲")
        XCTAssertTrue(combined.contains(chapter.outline), "自动上下文应包含本章大纲正文")
        XCTAssertTrue(combined.contains("燃芯"), "境界资产应被展开进提示词")
        XCTAssertTrue(composed.resolvedAssets.contains { $0.title == "谢无咎" }, "大纲里出现的人物卡应自动注入")
        XCTAssertFalse(combined.contains("{{asset:"), "资产引用应在拼装阶段解析完毕")
        XCTAssertTrue(composed.userPrompt.contains("续写三百字"))
        XCTAssertTrue(composed.missingReferences.isEmpty)
    }

    func testAdoptGenerationCreatesAssetAndFrozenAssetRejectsRewrite() throws {
        try XCTSkipUnless(FileManager.default.fileExists(atPath: exampleURL.path), "示例项目不存在。")
        let state = try makeState()
        state.openProject(at: try makeExampleCopy())

        let before = try XCTUnwrap(state.document).assets.count
        let context = UDaGenerationContext(
            taskKind: .assetDraft,
            target: .newAsset(category: "设定"),
            suggestedTitle: "宗门规矩"
        )
        state.adoptGeneration(text: "一、不得以境界压人。", context: context, mode: .replace)
        XCTAssertEqual(state.document?.assets.count, before + 1)

        let newAsset = try XCTUnwrap(state.document?.assets.last)
        XCTAssertEqual(newAsset.title, "宗门规矩")
        XCTAssertEqual(newAsset.content, "一、不得以境界压人。")

        state.freezeAsset(newAsset.id)
        XCTAssertTrue(try XCTUnwrap(state.document?.asset(with: newAsset.id)).isFrozen)

        let rewrite = UDaGenerationContext(
            taskKind: .assetDraft,
            target: .asset(newAsset.id),
            suggestedTitle: "宗门规矩"
        )
        state.adoptGeneration(text: "二、可以以境界压人。", context: rewrite, mode: .replace)
        XCTAssertEqual(state.errorMessage, "该资产已固化，先解锁才能写入。")
        XCTAssertEqual(state.document?.asset(with: newAsset.id)?.content, "一、不得以境界压人。")
    }

    func testAdoptVolumePartDirectoryCreatesAndReplacesParts() throws {
        try XCTSkipUnless(FileManager.default.fileExists(atPath: exampleURL.path), "示例项目不存在。")
        let state = try makeState()
        state.openProject(at: try makeExampleCopy())

        let volume = try XCTUnwrap(state.document?.project.volumes.first)
        let originalParts = volume.parts.count
        let context = UDaGenerationContext(
            taskKind: .partDirectory,
            target: .volumePartDirectory(volume.id),
            suggestedTitle: "卷篇目录"
        )
        state.adoptGeneration(text: "1|新篇甲|第一篇简介\n2|新篇乙|第二篇简介", context: context, mode: .append)
        XCTAssertEqual(state.document?.project.volumes.first?.parts.count, originalParts + 2)
        XCTAssertEqual(state.document?.project.volumes.first?.parts.last?.title, "新篇乙")
        XCTAssertEqual(state.document?.project.volumes.first?.parts.last?.summary, "第二篇简介")
        XCTAssertTrue(state.document?.project.volumes.first?.parts.last?.chapters.isEmpty ?? false)

        state.adoptGeneration(text: "1|替换篇|替换后的简介", context: context, mode: .replace)
        let replaced = try XCTUnwrap(state.document?.project.volumes.first)
        XCTAssertEqual(replaced.parts.count, 1)
        XCTAssertEqual(replaced.parts[0].title, "替换篇")
        XCTAssertEqual(replaced.parts[0].summary, "替换后的简介")
        XCTAssertTrue(replaced.parts[0].chapters.isEmpty)
    }

    func testExampleRoleplayStateIsRunnable() throws {
        try XCTSkipUnless(FileManager.default.fileExists(atPath: exampleURL.path), "示例项目不存在。")
        let state = try makeState()
        state.openProject(at: try makeExampleCopy())

        let session = try XCTUnwrap(state.document?.sessions.first)
        XCTAssertNotNil(state.nextRoleplaySpeakerName(sessionID: session.id))
        XCTAssertEqual(session.characterAssetIDs.count, 2)
        XCTAssertFalse(session.transcript.isEmpty)
    }

    func testDeletingSelectedAssetTabFallsBackToAnotherOpenTab() throws {
        try XCTSkipUnless(FileManager.default.fileExists(atPath: exampleURL.path), "示例项目不存在。")
        let state = try makeState()
        state.openProject(at: try makeExampleCopy())

        let asset = try XCTUnwrap(state.document?.assets.first)
        state.openTab(.asset(asset.id))
        let removedTabID = try XCTUnwrap(state.selectedTabID)
        XCTAssertEqual(state.currentTab?.kind, .asset(asset.id))

        state.deleteAsset(asset.id)

        XCTAssertFalse(state.document?.assets.contains { $0.id == asset.id } ?? true)
        XCTAssertFalse(state.openTabs.contains { $0.kind == .asset(asset.id) })
        XCTAssertNotEqual(state.selectedTabID, removedTabID, "删除当前标签后不能把 selectedTabID 留在已删除的标签上")
        XCTAssertNotNil(state.currentTab)
        XCTAssertEqual(state.currentTab?.kind, .project)
    }

    func testDeleteCurrentProjectMovesPackageToTrashAndRemovesRecent() throws {
        try XCTSkipUnless(FileManager.default.fileExists(atPath: exampleURL.path), "示例项目不存在。")
        let state = try makeState()
        let copy = try makeExampleCopy()
        state.openProject(at: copy)

        XCTAssertTrue(state.settings.recentProjects.contains(copy.path))
        let trashedURL = try XCTUnwrap(state.deleteCurrentProject())
        defer { try? FileManager.default.removeItem(at: trashedURL) }

        XCTAssertNil(state.document)
        XCTAssertTrue(state.openTabs.isEmpty)
        XCTAssertNil(state.selectedTabID)
        XCTAssertFalse(FileManager.default.fileExists(atPath: copy.path))
        XCTAssertFalse(state.settings.recentProjects.contains(copy.path))
        XCTAssertTrue(FileManager.default.fileExists(atPath: trashedURL.path))
    }

    func testRecentProjectsCanBeRemovedIndividuallyAndCleared() throws {
        let state = try makeState()
        var settings = state.settings
        settings.recentProjects = ["/tmp/a.udaink", "/tmp/b.udaink", "/tmp/c.udaink"]
        state.settings = settings

        state.removeRecentProject("/tmp/b.udaink")
        XCTAssertEqual(state.settings.recentProjects, ["/tmp/a.udaink", "/tmp/c.udaink"])
        XCTAssertEqual(state.settingsStore.load().recentProjects, ["/tmp/a.udaink", "/tmp/c.udaink"])

        state.removeRecentProject("/tmp/missing.udaink")
        XCTAssertEqual(state.settings.recentProjects, ["/tmp/a.udaink", "/tmp/c.udaink"])

        state.clearRecentProjects()
        XCTAssertTrue(state.settings.recentProjects.isEmpty)
        XCTAssertTrue(state.settingsStore.load().recentProjects.isEmpty)
    }

    func testNewVolumeAndPartDefaultsAndNumberingModes() throws {
        let directory = URL(fileURLWithPath: NSTemporaryDirectory())
            .appendingPathComponent("UDaInkPromptStructure-\(UUID().uuidString)", isDirectory: true)
        temporaryDirectories.append(directory)
        let url = directory.appendingPathComponent("structure.udaink", isDirectory: true)
        _ = try UDaProjectStore.create(at: url, title: "结构测试", genre: "仙侠")

        let state = try makeState()
        state.openProject(at: url)
        var document = try XCTUnwrap(state.document)
        let volumeID = try XCTUnwrap(document.project.volumes.first?.id)
        XCTAssertEqual(document.project.numberingMode, .hierarchical)
        XCTAssertEqual(document.project.volumes[0].parts.count, 1)
        XCTAssertEqual(document.project.volumes[0].title, "")
        XCTAssertEqual(document.project.volumes[0].parts[0].title, "")
        XCTAssertEqual(document.project.volumes[0].parts[0].chapters[0].title, "")
        XCTAssertEqual(state.numbering?.displayTitle(for: document.project.volumes[0]), "第1卷")
        XCTAssertEqual(state.numbering?.displayTitle(for: document.project.volumes[0].parts[0]), "第1篇")
        XCTAssertEqual(state.numbering?.displayTitle(for: document.project.volumes[0].parts[0].chapters[0]), "第1章")

        state.addPart(to: volumeID)
        document = try XCTUnwrap(state.document)
        XCTAssertEqual(document.project.volumes[0].parts.count, 2)
        let secondPart = document.project.volumes[0].parts[1]
        XCTAssertEqual(secondPart.title, "")
        XCTAssertEqual(secondPart.chapters.count, 1)
        XCTAssertEqual(state.numbering?.displayTitle(for: secondPart), "第2篇")
        XCTAssertEqual(state.numbering?.displayTitle(for: secondPart.chapters[0]), "第1章")

        state.addChapter(to: secondPart.id)
        document = try XCTUnwrap(state.document)
        XCTAssertEqual(document.project.volumes[0].parts[1].chapters.count, 2)
        XCTAssertEqual(state.numbering?.displayTitle(for: document.project.volumes[0].parts[1].chapters[1]), "第2章")
        XCTAssertEqual(document.project.volumes[0].allChapters.map { state.numbering!.chapterNumber(for: $0)! }, [1, 1, 2])

        state.setNumberingMode(.unified)
        document = try XCTUnwrap(state.document)
        XCTAssertEqual(state.numbering?.partNumber(for: document.project.volumes[0].parts[0]), 1)
        XCTAssertEqual(state.numbering?.partNumber(for: document.project.volumes[0].parts[1]), 2)
        XCTAssertEqual(document.project.volumes[0].allChapters.map { state.numbering!.chapterNumber(for: $0)! }, [1, 2, 3])

        state.mutateDocument { doc in
            doc.project.volumes[0].parts[1].prompt = "本篇规则：{{part.displayTitle}}"
        }
        let context = UDaGenerationContext(
            taskKind: .partOutline,
            target: .partOutline(secondPart.id),
            suggestedTitle: "第2篇"
        )
        let composed = try XCTUnwrap(state.composition(for: context, instruction: "写出门派大比"))
        XCTAssertTrue(composed.systemPrompt.contains("本篇规则：第2篇"), "篇提示词层应包含统一编号后的篇显示名")

        state.setPartNumbered(secondPart.id, false)
        document = try XCTUnwrap(state.document)
        XCTAssertNil(state.numbering?.partNumber(for: document.project.volumes[0].parts[1]))
        XCTAssertNil(state.numbering?.chapterNumber(for: document.project.volumes[0].parts[1].chapters[0]))
        XCTAssertNil(state.numbering?.chapterNumber(for: document.project.volumes[0].parts[1].chapters[1]))
    }
}
