import XCTest
@testable import UDaInkPromptCore

final class UDaPromptComposerTests: XCTestCase {
    private func makeProject() -> UDaProject {
        UDaProject(
            title: "测试书",
            author: "作者",
            genre: "仙侠",
            globalPrompt: "全局规则",
            taskTemplates: UDaTaskDefaults.templates(),
            volumes: [
                UDaVolume(
                    title: "第一卷",
                    prompt: "卷规则",
                    chapters: [
                        UDaChapter(title: "第一章", outline: "章大纲", prompt: "章规则")
                    ]
                )
            ]
        )
    }

    func testLayerOrderAndToggles() {
        let project = makeProject()
        let volume = project.volumes[0]
        let chapter = volume.chapters[0]
        let template = project.taskTemplates.first { $0.kind == .prose }!
        let context = UDaPromptContext(
            project: project,
            volume: volume,
            chapter: chapter,
            assets: [],
            extraVariables: ["user.input": "3000"]
        )

        let composed = UDaPromptComposer.compose(
            templateText: template.prompt,
            context: context
        )

        let system = composed.systemPrompt
        let globalRange = system.range(of: "全局规则")
        let volumeRange = system.range(of: "卷规则")
        let chapterRange = system.range(of: "章规则")
        XCTAssertNotNil(globalRange)
        XCTAssertNotNil(volumeRange)
        XCTAssertNotNil(chapterRange)
        if let globalRange, let volumeRange, let chapterRange {
            XCTAssertLessThan(globalRange.lowerBound, volumeRange.lowerBound)
            XCTAssertLessThan(volumeRange.lowerBound, chapterRange.lowerBound)
        }
        XCTAssertTrue(composed.userPrompt.contains("3000"))

        let partial = UDaPromptComposer.compose(
            templateText: template.prompt,
            context: context,
            includeGlobal: true,
            includeVolume: false,
            includeChapter: true
        )
        XCTAssertFalse(partial.systemPrompt.contains("卷规则"))
        XCTAssertTrue(partial.systemPrompt.contains("章规则"))
    }

    func testAutoContextIsPrependedToUserPrompt() {
        let project = makeProject()
        let template = project.taskTemplates.first { $0.kind == .prose }!
        let context = UDaPromptContext(
            project: project,
            volume: project.volumes[0],
            chapter: project.volumes[0].chapters[0]
        )

        let composed = UDaPromptComposer.compose(
            templateText: template.prompt,
            context: context,
            autoContext: "【本章大纲】\n章大纲内容"
        )

        XCTAssertTrue(composed.userPrompt.hasPrefix("【本章大纲】"))
        XCTAssertTrue(composed.userPrompt.contains("章大纲内容"))
        XCTAssertTrue(composed.userPrompt.contains("根据卷大纲、篇大纲、本章大纲"))
        XCTAssertLessThan(
            composed.userPrompt.range(of: "章大纲内容")!.lowerBound,
            composed.userPrompt.range(of: "根据卷大纲、篇大纲、本章大纲")!.lowerBound
        )
    }

    func testAssetReferenceResolution() {
        let project = makeProject()
        var global = project.globalPrompt
        global += "\n必须遵守{{asset:境界体系}}"
        var chapter = project.volumes[0].chapters[0]
        chapter.prompt = "参考 {{asset:\(chapter.title)}} 与 {{asset:缺失设定}}"

        var projectWithRefs = project
        projectWithRefs.globalPrompt = global

        let asset = UDaAsset(title: "境界体系", category: "世界观", content: "炼气 → 筑基 → 金丹")
        let chapterAsset = UDaAsset(title: "第一章", category: "其他", content: "章节资产内容")
        let template = project.taskTemplates.first { $0.kind == .prose }!
        let context = UDaPromptContext(
            project: projectWithRefs,
            volume: projectWithRefs.volumes[0],
            chapter: chapter,
            assets: [asset, chapterAsset]
        )

        let composed = UDaPromptComposer.compose(templateText: template.prompt, context: context)
        XCTAssertTrue(composed.systemPrompt.contains("炼气 → 筑基 → 金丹"))
        XCTAssertTrue(composed.systemPrompt.contains("章节资产内容"))
        XCTAssertTrue(composed.systemPrompt.contains("【缺失资产：缺失设定】"))
        XCTAssertEqual(composed.resolvedAssets.count, 2)
        XCTAssertEqual(composed.missingReferences, ["缺失设定"])
        XCTAssertFalse(composed.systemPrompt.contains("{{asset:"))
    }

    func testExplicitAssetsAreAppendedOnce() {
        let project = makeProject()
        let asset = UDaAsset(title: "主角人设", category: "人物", content: "少年剑客")
        let context = UDaPromptContext(
            project: project,
            volume: project.volumes[0],
            chapter: project.volumes[0].chapters[0],
            assets: [asset],
            explicitAssets: [asset]
        )
        let composed = UDaPromptComposer.compose(templateText: "写作", context: context)
        let occurrences = composed.systemPrompt.components(separatedBy: "少年剑客").count - 1
        XCTAssertEqual(occurrences, 1)
        XCTAssertEqual(composed.resolvedAssets.count, 1)
    }

    func testVariablesRendering() {
        let project = makeProject()
        let volume = project.volumes[0]
        let chapter = volume.chapters[0]
        let context = UDaPromptContext(project: project, volume: volume, chapter: chapter)
        let output = UDaPromptComposer.replaceVariables(
            in: "{{book.title}}/{{book.genre}}/{{volume.index}}/{{chapter.index}}/{{chapter.title}}",
            variables: UDaPromptComposer.baseVariables(context: context)
        )
        XCTAssertEqual(output, "测试书/仙侠/1/1/第一章")
    }

    func testExtractAssetReferences() {
        let text = "{{asset:A}} 和 {{asset:B C}} 与 {{book.title}}"
        XCTAssertEqual(UDaPromptComposer.extractAssetReferences(from: text), ["A", "B C"])
    }

    func testPartLayerOrderAndToggle() {
        var project = makeProject()
        project.volumes[0].parts[0].outline = "篇大纲"
        project.volumes[0].parts[0].prompt = "篇规则"
        let volume = project.volumes[0]
        let part = volume.parts[0]
        let chapter = part.chapters[0]
        let template = project.taskTemplates.first { $0.kind == .prose }!
        let context = UDaPromptContext(
            project: project,
            volume: volume,
            part: part,
            chapter: chapter,
            assets: []
        )

        let composed = UDaPromptComposer.compose(templateText: template.prompt, context: context)
        let system = composed.systemPrompt
        let volumeRange = system.range(of: "卷规则")!
        let partRange = system.range(of: "篇规则")!
        let chapterRange = system.range(of: "章规则")!
        XCTAssertLessThan(volumeRange.lowerBound, partRange.lowerBound)
        XCTAssertLessThan(partRange.lowerBound, chapterRange.lowerBound)

        let withoutPart = UDaPromptComposer.compose(
            templateText: template.prompt,
            context: context,
            includePart: false
        )
        XCTAssertFalse(withoutPart.systemPrompt.contains("篇规则"))
        XCTAssertTrue(withoutPart.systemPrompt.contains("卷规则"))
        XCTAssertTrue(withoutPart.systemPrompt.contains("章规则"))
    }

}
