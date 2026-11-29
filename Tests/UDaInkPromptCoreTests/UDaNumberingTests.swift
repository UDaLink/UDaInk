import XCTest
@testable import UDaInkPromptCore

final class UDaNumberingTests: XCTestCase {
    private struct Fixture {
        var project: UDaProject
        var volume1: UDaVolume
        var volume2: UDaVolume
        var volume3: UDaVolume
        var volume4: UDaVolume
        var partA: UDaPart
        var partB: UDaPart
        var partC: UDaPart
        var partD: UDaPart
        var partE: UDaPart
        var partF: UDaPart
        var chapters: [String: UDaChapter]
    }

    private func makeFixture(mode: UDaNumberingMode) -> Fixture {
        var chapters: [String: UDaChapter] = [:]
        func chapter(_ key: String, _ title: String, numbered: Bool = true) -> UDaChapter {
            let value = UDaChapter(title: title, isNumbered: numbered)
            chapters[key] = value
            return value
        }

        let a1 = chapter("a1", "启程")
        let a2 = chapter("a2", "入山")
        let b1 = chapter("b1", "支线一")
        let b2 = chapter("b2", "支线二")
        let c1 = chapter("c1", "试炼")
        let c2 = chapter("c2", "闲笔", numbered: false)
        let c3 = chapter("c3", "出山")
        let d1 = chapter("d1", "渡江")
        let d2 = chapter("d2", "登岸")
        let e1 = chapter("e1", "隐卷章")
        let f1 = chapter("f1", "收束")

        let partA = UDaPart(title: "", chapters: [a1, a2])
        let partB = UDaPart(title: "支线篇", chapters: [b1, b2], isNumbered: false)
        let partC = UDaPart(title: "第三篇", chapters: [c1, c2, c3])
        let partD = UDaPart(title: "第四篇", chapters: [d1, d2])
        let partE = UDaPart(title: "第五篇", chapters: [e1])
        let partF = UDaPart(title: "第六篇", chapters: [f1])

        let volume1 = UDaVolume(title: "山门", parts: [partA, partB, partC])
        let volume2 = UDaVolume(title: "江湖", parts: [partD])
        let volume3 = UDaVolume(title: "隐卷", parts: [partE], isNumbered: false)
        let volume4 = UDaVolume(title: "归途", parts: [partF])

        let project = UDaProject(
            title: "编号测试",
            genre: "仙侠",
            volumes: [volume1, volume2, volume3, volume4],
            numberingMode: mode
        )
        return Fixture(
            project: project,
            volume1: volume1,
            volume2: volume2,
            volume3: volume3,
            volume4: volume4,
            partA: partA,
            partB: partB,
            partC: partC,
            partD: partD,
            partE: partE,
            partF: partF,
            chapters: chapters
        )
    }

    func testHierarchicalNumberingSkipsWholeSubtreesAndRestartsLocally() {
        let f = makeFixture(mode: .hierarchical)
        let numbering = UDaNumbering.assignments(for: f.project)

        XCTAssertEqual(numbering.volumeNumber(for: f.volume1), 1)
        XCTAssertEqual(numbering.volumeNumber(for: f.volume2), 2)
        XCTAssertNil(numbering.volumeNumber(for: f.volume3))
        XCTAssertEqual(numbering.volumeNumber(for: f.volume4), 3)

        XCTAssertEqual(numbering.partNumber(for: f.partA), 1)
        XCTAssertNil(numbering.partNumber(for: f.partB))
        XCTAssertEqual(numbering.partNumber(for: f.partC), 2)
        XCTAssertEqual(numbering.partNumber(for: f.partD), 1)
        XCTAssertNil(numbering.partNumber(for: f.partE))
        XCTAssertEqual(numbering.partNumber(for: f.partF), 1)

        XCTAssertEqual(numbering.chapterNumber(for: f.chapters["a1"]!), 1)
        XCTAssertEqual(numbering.chapterNumber(for: f.chapters["a2"]!), 2)
        XCTAssertNil(numbering.chapterNumber(for: f.chapters["b1"]!))
        XCTAssertNil(numbering.chapterNumber(for: f.chapters["b2"]!))
        XCTAssertEqual(numbering.chapterNumber(for: f.chapters["c1"]!), 1)
        XCTAssertNil(numbering.chapterNumber(for: f.chapters["c2"]!))
        XCTAssertEqual(numbering.chapterNumber(for: f.chapters["c3"]!), 2)
        XCTAssertEqual(numbering.chapterNumber(for: f.chapters["d1"]!), 1)
        XCTAssertEqual(numbering.chapterNumber(for: f.chapters["d2"]!), 2)
        XCTAssertNil(numbering.chapterNumber(for: f.chapters["e1"]!))
        XCTAssertEqual(numbering.chapterNumber(for: f.chapters["f1"]!), 1)
    }

    func testUnifiedNumberingUsesThreeIndependentGlobalCounters() {
        let f = makeFixture(mode: .unified)
        let numbering = UDaNumbering.assignments(for: f.project)

        XCTAssertEqual(numbering.volumeNumber(for: f.volume1), 1)
        XCTAssertEqual(numbering.volumeNumber(for: f.volume2), 2)
        XCTAssertNil(numbering.volumeNumber(for: f.volume3))
        XCTAssertEqual(numbering.volumeNumber(for: f.volume4), 3)

        XCTAssertEqual(numbering.partNumber(for: f.partA), 1)
        XCTAssertNil(numbering.partNumber(for: f.partB))
        XCTAssertEqual(numbering.partNumber(for: f.partC), 2)
        XCTAssertEqual(numbering.partNumber(for: f.partD), 3)
        XCTAssertNil(numbering.partNumber(for: f.partE))
        XCTAssertEqual(numbering.partNumber(for: f.partF), 4)

        XCTAssertEqual(numbering.chapterNumber(for: f.chapters["a1"]!), 1)
        XCTAssertEqual(numbering.chapterNumber(for: f.chapters["a2"]!), 2)
        XCTAssertNil(numbering.chapterNumber(for: f.chapters["b1"]!))
        XCTAssertNil(numbering.chapterNumber(for: f.chapters["b2"]!))
        XCTAssertEqual(numbering.chapterNumber(for: f.chapters["c1"]!), 3)
        XCTAssertNil(numbering.chapterNumber(for: f.chapters["c2"]!))
        XCTAssertEqual(numbering.chapterNumber(for: f.chapters["c3"]!), 4)
        XCTAssertEqual(numbering.chapterNumber(for: f.chapters["d1"]!), 5)
        XCTAssertEqual(numbering.chapterNumber(for: f.chapters["d2"]!), 6)
        XCTAssertNil(numbering.chapterNumber(for: f.chapters["e1"]!))
        XCTAssertEqual(numbering.chapterNumber(for: f.chapters["f1"]!), 7)
    }

    func testDisplayTitleCombinesNumberAndCustomTitle() {
        let f = makeFixture(mode: .hierarchical)
        let numbering = UDaNumbering.assignments(for: f.project)

        XCTAssertEqual(numbering.displayTitle(for: f.volume1), "第1卷 · 山门")
        XCTAssertEqual(numbering.displayTitle(for: f.partA), "第1篇")
        XCTAssertEqual(numbering.displayTitle(for: f.partB), "支线篇")
        XCTAssertEqual(numbering.displayTitle(for: f.chapters["a1"]!), "第1章 · 启程")

        let untitled = UDaChapter(title: "   ")
        XCTAssertEqual(numbering.displayTitle(for: untitled), "未命名章")
        XCTAssertEqual(numbering.numberLabel(for: untitled), nil)
    }

    func testParentUnnumberedSuppressesAllDescendantNumbers() {
        var f = makeFixture(mode: .unified)
        f.project.volumes[0].isNumbered = false
        let numbering = UDaNumbering.assignments(for: f.project)

        XCTAssertNil(numbering.volumeNumber(for: f.volume1))
        XCTAssertNil(numbering.partNumber(for: f.partA))
        XCTAssertNil(numbering.chapterNumber(for: f.chapters["a1"]!))
        XCTAssertEqual(numbering.volumeNumber(for: f.volume2), 1)
        XCTAssertEqual(numbering.partNumber(for: f.partD), 1)
        XCTAssertEqual(numbering.chapterNumber(for: f.chapters["d1"]!), 1)
    }

    func testPromptVariablesUseComputedNumberingAndEmptyIndexWhenExcluded() {
        let f = makeFixture(mode: .unified)
        let chapter = f.chapters["c1"]!
        let context = UDaPromptContext(
            project: f.project,
            volume: f.volume1,
            part: f.partC,
            chapter: chapter
        )
        let variables = UDaPromptComposer.baseVariables(context: context)
        XCTAssertEqual(variables["volume.index"], "1")
        XCTAssertEqual(variables["part.index"], "2")
        XCTAssertEqual(variables["chapter.index"], "3")
        XCTAssertEqual(variables["chapter.displayTitle"], "第3章 · 试炼")

        var excluded = f.project
        excluded.volumes[0].parts[1].isNumbered = false
        let excludedChapter = excluded.volumes[0].parts[1].chapters[0]
        let excludedContext = UDaPromptContext(
            project: excluded,
            volume: excluded.volumes[0],
            part: excluded.volumes[0].parts[1],
            chapter: excludedChapter
        )
        let excludedVariables = UDaPromptComposer.baseVariables(context: excludedContext)
        XCTAssertEqual(excludedVariables["part.index"], "")
        XCTAssertEqual(excludedVariables["chapter.index"], "")
        XCTAssertEqual(excludedVariables["chapter.displayTitle"], "支线一")
    }
}
