import XCTest
import UDaInkPromptCore

final class UDaTaskContextBuilderTests: XCTestCase {
    private func makeContext() -> UDaPromptContext {
        let chapter = UDaChapter(
            title: "第一章 · 山门风雪",
            outline: "林惊鸿抵达青云山，初遇沈砚，并在雪夜守山门。"
        )
        let volume = UDaVolume(
            title: "第一卷 · 山门风雪",
            outline: "林惊鸿入青云宗，雪夜守山门。",
            parts: [
                UDaPart(
                    title: "第1篇",
                    outline: "本篇核心：入门试炼。",
                    chapters: [chapter]
                )
            ]
        )
        let character = UDaAsset(
            title: "林惊鸿",
            category: "人物",
            kind: .character,
            content: "少年剑客，灵根斑驳。",
            character: UDaCharacterProfile(displayName: "林惊鸿")
        )
        let sect = UDaAsset(
            title: "青云宗",
            category: "势力",
            content: "东境第一剑宗。"
        )
        let unrelated = UDaAsset(
            title: "无关设定",
            category: "杂项",
            content: "不应该被注入。"
        )
        let project = UDaProject(
            title: "青云问道",
            author: "示例作者",
            genre: "仙侠",
            volumes: [volume]
        )
        let context = UDaPromptContext(
            project: project,
            volume: volume,
            part: volume.parts[0],
            chapter: chapter,
            previousChapterTail: "山门前的石灯亮着。",
            assets: [character, sect, unrelated]
        )
        return context
    }

    func testProseContextIncludesOutlinesAndMatchedAssets() {
        let context = makeContext()
        let block = UDaTaskContextBuilder.build(task: .prose, context: context)

        XCTAssertTrue(block.prompt.contains("本卷大纲"))
        XCTAssertTrue(block.prompt.contains("林惊鸿入青云宗"))
        XCTAssertTrue(block.prompt.contains("本篇大纲"))
        XCTAssertTrue(block.prompt.contains("入门试炼"))
        XCTAssertTrue(block.prompt.contains("本章大纲"))
        XCTAssertTrue(block.prompt.contains("初遇沈砚"))
        XCTAssertTrue(block.prompt.contains("上一章结尾"))
        XCTAssertTrue(block.prompt.contains("不要向用户索要大纲、人物或设定资料"))
        XCTAssertEqual(Set(block.matchedAssets.map(\.title)), Set(["林惊鸿", "青云宗"]))
    }

    func testChapterCatalogContextUsesVolumeAndPart() {
        let part = UDaPart(title: "第1篇", outline: "本篇核心冲突：外门大比。")
        let volume = UDaVolume(title: "第一卷", outline: "本卷核心冲突：入门资格。", parts: [part])
        let project = UDaProject(title: "青云问道", volumes: [volume])
        let context = UDaPromptContext(project: project, volume: volume, part: part, assets: [])
        let block = UDaTaskContextBuilder.build(task: .chapterCatalog, context: context)

        XCTAssertTrue(block.prompt.contains("本卷大纲"))
        XCTAssertTrue(block.prompt.contains("入门资格"))
        XCTAssertTrue(block.prompt.contains("本篇大纲"))
        XCTAssertTrue(block.prompt.contains("外门大比"))
        XCTAssertFalse(block.prompt.contains("本章大纲"))
        XCTAssertFalse(block.prompt.contains("写作约束"))
    }

    func testPartDirectoryHasNoAutoContext() {
        let context = makeContext()
        let block = UDaTaskContextBuilder.build(task: .partDirectory, context: context)
        XCTAssertTrue(block.isEmpty, "篇目录模板自己引用卷大纲，不应重复拼接上下文")
    }

    func testAssetDraftHasNoAutoContext() {
        let context = makeContext()
        let block = UDaTaskContextBuilder.build(task: .assetDraft, context: context)
        XCTAssertTrue(block.isEmpty)
    }
}
