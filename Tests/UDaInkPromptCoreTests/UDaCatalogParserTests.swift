import XCTest
@testable import UDaInkPromptCore

final class UDaCatalogParserTests: XCTestCase {
    func testPipeStyle() {
        let text = """
        1|初入宗门|少年拜入青云宗
        2|风起云涌|内门选拔开始
        3|剑试|主角初露锋芒
        """
        let entries = UDaCatalogParser.parse(text)
        XCTAssertEqual(entries.count, 3)
        XCTAssertEqual(entries[0].title, "初入宗门")
        XCTAssertEqual(entries[0].summary, "少年拜入青云宗")
        XCTAssertEqual(entries[2].index, 3)
    }

    func testDotStyleAndChineseStyle() {
        let text = """
        1. 山门风雪：少年踏上青云山
        2、旧友重逢：师徒二人相见
        第三章 试剑大会：群英汇聚
        """
        let entries = UDaCatalogParser.parse(text)
        XCTAssertEqual(entries.count, 3)
        XCTAssertEqual(entries[0].title, "山门风雪")
        XCTAssertEqual(entries[1].title, "旧友重逢")
        XCTAssertEqual(entries[2].title, "试剑大会")
    }

    func testPartUnit() {
        let text = """
        第1篇|山门篇|少年入门，初识青云
        第2篇|试炼篇|外门大比，锋芒初露
        """
        let entries = UDaCatalogParser.parse(text, unit: "篇")
        XCTAssertEqual(entries.count, 2)
        XCTAssertEqual(entries[0].index, 1)
        XCTAssertEqual(entries[0].title, "山门篇")
        XCTAssertEqual(entries[0].summary, "少年入门，初识青云")
        XCTAssertEqual(entries[1].title, "试炼篇")
    }

    func testFallbackLines() {
        let entries = UDaCatalogParser.parse("序章\n第一章\n第二章")
        XCTAssertEqual(entries.count, 3)
        XCTAssertEqual(entries[0].title, "序章")
    }
}
