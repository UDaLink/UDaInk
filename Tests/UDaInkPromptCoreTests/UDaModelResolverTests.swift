import XCTest
@testable import UDaInkPromptCore

final class UDaModelResolverTests: XCTestCase {
    func testResolutionPriority() {
        let app = UUID()
        let projectDefault = UUID()
        let volume = UUID()
        let chapter = UUID()
        let template = UUID()

        var project = UDaProject(title: "书")
        project.defaultModelProfileID = projectDefault
        var vol = UDaVolume(title: "卷一")
        vol.modelProfileID = volume
        var chap = UDaChapter(title: "第一章")
        chap.modelProfileID = chapter
        var tpl = UDaTaskTemplate(kind: .prose, name: "正文", prompt: "")
        tpl.modelProfileID = template

        let result = UDaModelResolver.resolve(
            template: tpl,
            chapter: chap,
            volume: vol,
            project: project,
            appDefault: app
        )
        XCTAssertEqual(result.profileID, template)
        XCTAssertEqual(result.source, "任务模板")
    }

    func testFallbackChain() {
        var project = UDaProject(title: "书")
        project.defaultModelProfileID = UUID()
        let projectID = project.defaultModelProfileID
        let app = UUID()
        let volume = UDaVolume(title: "卷一")
        let chapter = UDaChapter(title: "第一章")

        let result = UDaModelResolver.resolve(
            template: nil,
            chapter: chapter,
            volume: volume,
            project: project,
            appDefault: app
        )
        XCTAssertEqual(result.profileID, projectID)
        XCTAssertEqual(result.source, "项目默认")

        project.defaultModelProfileID = nil
        let fallback = UDaModelResolver.resolve(
            template: nil,
            chapter: chapter,
            volume: volume,
            project: project,
            appDefault: app
        )
        XCTAssertEqual(fallback.profileID, app)
        XCTAssertEqual(fallback.source, "应用默认")
    }

    func testPartWinsOverVolumeAndLosesToChapter() {
        let partID = UUID()
        let chapterID = UUID()
        let volumeID = UUID()
        var vol = UDaVolume(title: "卷一")
        vol.modelProfileID = volumeID
        var part = UDaPart(title: "第1篇")
        part.modelProfileID = partID
        var chap = UDaChapter(title: "第一章")

        let project = UDaProject(title: "书")
        let result = UDaModelResolver.resolve(
            template: nil,
            chapter: chap,
            part: part,
            volume: vol,
            project: project,
            appDefault: nil
        )
        XCTAssertEqual(result.profileID, partID)
        XCTAssertEqual(result.source, "本篇")

        chap.modelProfileID = chapterID
        let chapterResult = UDaModelResolver.resolve(
            template: nil,
            chapter: chap,
            part: part,
            volume: vol,
            project: project,
            appDefault: nil
        )
        XCTAssertEqual(chapterResult.profileID, chapterID)
        XCTAssertEqual(chapterResult.source, "本章")
    }

}
