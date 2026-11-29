import Foundation
import XCTest
@testable import UDaInkPromptCore

final class UDaProjectLocationsTests: XCTestCase {
    private var temporaryDirectories: [URL] = []

    override func tearDownWithError() throws {
        for url in temporaryDirectories {
            try? FileManager.default.removeItem(at: url)
        }
        temporaryDirectories.removeAll()
        try super.tearDownWithError()
    }

    func testDefaultProjectDirectoryAddsUDaInkLayerAndCreatesIt() throws {
        let documents = URL(fileURLWithPath: NSTemporaryDirectory())
            .appendingPathComponent("UDaProjectLocations-\(UUID().uuidString)", isDirectory: true)
        temporaryDirectories.append(documents)
        try FileManager.default.createDirectory(at: documents, withIntermediateDirectories: true)

        let directory = UDaProjectLocations.defaultProjectDirectory(documentsURL: documents)

        XCTAssertEqual(directory.lastPathComponent, "UDaInk")
        XCTAssertEqual(directory.deletingLastPathComponent().path, documents.path)
        XCTAssertTrue(FileManager.default.fileExists(atPath: directory.path))
    }

    func testExistingDefaultDirectoryIsReused() throws {
        let documents = URL(fileURLWithPath: NSTemporaryDirectory())
            .appendingPathComponent("UDaProjectLocations-\(UUID().uuidString)", isDirectory: true)
        temporaryDirectories.append(documents)
        let existing = documents.appendingPathComponent("UDaInk", isDirectory: true)
        try FileManager.default.createDirectory(at: existing, withIntermediateDirectories: true)
        let marker = existing.appendingPathComponent("keep.txt")
        try "keep".write(to: marker, atomically: true, encoding: .utf8)

        let directory = UDaProjectLocations.defaultProjectDirectory(documentsURL: documents)

        XCTAssertEqual(directory, existing)
        XCTAssertTrue(FileManager.default.fileExists(atPath: marker.path))
    }
}
