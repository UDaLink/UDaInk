import XCTest
@testable import UDaInkPromptCore

final class UDaAssetServiceTests: XCTestCase {
    func testFreezeCreatesVersionAndLocksContent() {
        var asset = UDaAsset(title: "境界体系", content: "炼气→筑基")
        XCTAssertFalse(asset.isFrozen)

        let version = UDaAssetService.freeze(&asset, note: "确认设定")
        XCTAssertTrue(asset.isFrozen)
        XCTAssertEqual(asset.versions.count, 1)
        XCTAssertEqual(version?.content, "炼气→筑基")
        XCTAssertEqual(asset.versions.first?.note, "确认设定")

        XCTAssertFalse(UDaAssetService.updateContent(&asset, newContent: "被 AI 篡改"))
        XCTAssertEqual(asset.content, "炼气→筑基")
    }

    func testUnlockAllowsEditAndSecondFreezeSnapshots() {
        var asset = UDaAsset(title: "主角", content: "版本一")
        UDaAssetService.freeze(&asset)
        UDaAssetService.unlock(&asset)
        XCTAssertFalse(asset.isFrozen)
        XCTAssertTrue(UDaAssetService.updateContent(&asset, newContent: "版本二"))
        XCTAssertEqual(asset.content, "版本二")

        UDaAssetService.freeze(&asset, note: "第二版")
        XCTAssertEqual(asset.versions.count, 2)
        XCTAssertEqual(asset.versions.last?.content, "版本二")
        XCTAssertTrue(asset.isFrozen)
    }

    func testRestoreVersionIsBlockedWhileFrozen() {
        var asset = UDaAsset(title: "境界", content: "旧内容")
        UDaAssetService.freeze(&asset)
        let versionID = asset.versions[0].id
        XCTAssertFalse(UDaAssetService.restore(&asset, versionID: versionID))

        UDaAssetService.unlock(&asset)
        XCTAssertTrue(UDaAssetService.restore(&asset, versionID: versionID))
        XCTAssertEqual(asset.content, "旧内容")
    }
}
