import XCTest
import CryptoKit
@testable import UDaInkPromptCore

final class UDaBackupTests: XCTestCase {
    private var tempRoot: URL!

    override func setUpWithError() throws {
        tempRoot = FileManager.default.temporaryDirectory
            .appendingPathComponent("UDaBackupTests-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: tempRoot, withIntermediateDirectories: true)
    }

    override func tearDownWithError() throws {
        if let tempRoot {
            try? FileManager.default.removeItem(at: tempRoot)
        }
    }

    func testCryptoRoundTripAndWrongKey() throws {
        let key = SymmetricKey(size: .bits256)
        let plaintext = Data("一个加密备份的测试内容".utf8)
        let envelope = try UDaBackupCrypto.encryptData(plaintext, key: key)
        XCTAssertEqual(try UDaBackupCrypto.decryptData(envelope, key: key), plaintext)
        XCTAssertThrowsError(try UDaBackupCrypto.decryptData(envelope, key: SymmetricKey(size: .bits256)))
        XCTAssertFalse(envelope.isEmpty)
        XCTAssertEqual(envelope.prefix(UDaBackupCrypto.magic.count), UDaBackupCrypto.magic)
    }

    func testLocalProviderRetentionKeepsNewest() async throws {
        let projectURL = tempRoot.appendingPathComponent("保留测试.udaink")
        let document = try UDaProjectStore.create(at: projectURL, title: "保留测试", author: "作者", genre: "仙侠")
        let syncFolder = tempRoot.appendingPathComponent("Sync", isDirectory: true)
        let provider = try UDaLocalFolderBackupProvider(folderPath: syncFolder.path)
        var config = UDaBackupSettings(
            isEnabled: true,
            destination: .localFolder,
            localFolderPath: syncFolder.path,
            autoBackupOnLaunch: true,
            retentionCount: 2
        )
        config.isEnabled = true
        let key = SymmetricKey(size: .bits256)

        for index in 0..<4 {
            _ = try await UDaBackupService.createBackup(
                projectURL: projectURL,
                project: document.project,
                config: config,
                provider: provider,
                key: key,
                now: Date(timeIntervalSince1970: 1_700_000_000 + Double(index))
            )
        }

        let backups = try await provider.listBackups(for: document.project)
        XCTAssertEqual(backups.count, 2)
        XCTAssertTrue(backups.allSatisfy { $0.fileName.hasSuffix(".udainkbackup") })
    }

    func testBackupRestoresNewCopy() async throws {
        let projectURL = tempRoot.appendingPathComponent("恢复测试.udaink")
        var document = try UDaProjectStore.create(at: projectURL, title: "恢复测试", author: "作者", genre: "仙侠")
        document.project.volumes[0].parts[0].chapters[0].content = "这是备份里的正文。"
        try UDaProjectStore.save(document, to: projectURL)

        let syncFolder = tempRoot.appendingPathComponent("Sync", isDirectory: true)
        let provider = try UDaLocalFolderBackupProvider(folderPath: syncFolder.path)
        let config = UDaBackupSettings(
            isEnabled: true,
            destination: .localFolder,
            localFolderPath: syncFolder.path,
            retentionCount: 30
        )
        let key = SymmetricKey(size: .bits256)
        _ = try await UDaBackupService.createBackup(
            projectURL: projectURL,
            project: document.project,
            config: config,
            provider: provider,
            key: key
        )
        let backups = try await provider.listBackups(for: document.project)
        let backup = try XCTUnwrap(backups.first)

        let parent = tempRoot.appendingPathComponent("Restored", isDirectory: true)
        let result = try await UDaBackupService.restore(
            backup: backup,
            currentProject: document.project,
            currentProjectURL: projectURL,
            provider: provider,
            key: key,
            mode: .newCopy,
            destinationParent: parent
        )

        XCTAssertTrue(result.projectURL.lastPathComponent.contains("恢复"))
        let restored = try UDaProjectStore.load(from: result.projectURL)
        XCTAssertEqual(restored.project.id, document.project.id)
        XCTAssertEqual(restored.project.volumes[0].parts[0].chapters[0].content, "这是备份里的正文。")
    }

    func testBackupOverwriteRestoresOldContent() async throws {
        let projectURL = tempRoot.appendingPathComponent("覆盖测试.udaink")
        var document = try UDaProjectStore.create(at: projectURL, title: "覆盖测试", author: "作者", genre: "仙侠")
        document.project.volumes[0].parts[0].chapters[0].content = "旧内容。"
        try UDaProjectStore.save(document, to: projectURL)

        let syncFolder = tempRoot.appendingPathComponent("Sync", isDirectory: true)
        let provider = try UDaLocalFolderBackupProvider(folderPath: syncFolder.path)
        let config = UDaBackupSettings(
            isEnabled: true,
            destination: .localFolder,
            localFolderPath: syncFolder.path,
            retentionCount: 30
        )
        let key = SymmetricKey(size: .bits256)
        _ = try await UDaBackupService.createBackup(
            projectURL: projectURL,
            project: document.project,
            config: config,
            provider: provider,
            key: key
        )
        let backups = try await provider.listBackups(for: document.project)
        let backup = try XCTUnwrap(backups.first)

        document.project.volumes[0].parts[0].chapters[0].content = "新内容。"
        try UDaProjectStore.save(document, to: projectURL)

        _ = try await UDaBackupService.restore(
            backup: backup,
            currentProject: document.project,
            currentProjectURL: projectURL,
            provider: provider,
            key: key,
            mode: .overwrite,
            destinationParent: tempRoot
        )
        let restored = try UDaProjectStore.load(from: projectURL)
        XCTAssertEqual(restored.project.volumes[0].parts[0].chapters[0].content, "旧内容。")
    }

    func testWebDAVMultistatusParser() throws {
        let xml = """
        <?xml version="1.0" encoding="utf-8"?>
        <d:multistatus xmlns:d="DAV:">
          <d:response>
            <d:href>/dav/UDaInkPrompt%20Backups/project-test/</d:href>
            <d:propstat><d:prop><d:resourcetype><d:collection/></d:resourcetype></d:prop></d:propstat>
          </d:response>
          <d:response>
            <d:href>/dav/UDaInkPrompt%20Backups/project-test/20260101-120000_书.udainkbackup</d:href>
            <d:propstat><d:prop>
              <d:getcontentlength>1234</d:getcontentlength>
              <d:getlastmodified>Wed, 21 Oct 2015 07:28:00 GMT</d:getlastmodified>
            </d:prop></d:propstat>
          </d:response>
        </d:multistatus>
        """
        let parser = WebDAVMultistatusParser()
        let xmlParser = XMLParser(data: Data(xml.utf8))
        xmlParser.shouldProcessNamespaces = true
        xmlParser.delegate = parser
        XCTAssertTrue(xmlParser.parse())
        XCTAssertEqual(parser.items.count, 2)
        XCTAssertTrue(parser.items[0].isDirectory)
        XCTAssertEqual(parser.items[1].byteSize, 1234)
        XCTAssertEqual(parser.items[1].fileName, "20260101-120000_书.udainkbackup")
        XCTAssertNotNil(parser.items[1].modifiedAt)
    }

    func testLegacySettingsWithoutBackupFieldsDecode() throws {
        let json = """
        {"providers":[],"models":[],"defaultModelID":null,"recentProjects":[]}
        """
        let data = Data(json.utf8)
        let settings = try JSONDecoder().decode(UDaAppSettings.self, from: data)
        XCTAssertNil(settings.backup)
        XCTAssertNil(settings.smtp)
        XCTAssertFalse(settings.backupConfiguration.isEnabled)
    }

    func testRecoveryKeyEncodeDecodeAndQR() throws {
        let key = UDaBackupRecoveryKey.makeNew()
        let encoded = UDaBackupRecoveryKey.encode(key)
        XCTAssertTrue(encoded.hasPrefix(UDaBackupRecoveryKey.prefix))
        let decoded = try UDaBackupRecoveryKey.decode(encoded)
        XCTAssertEqual(
            UDaBackupRecoveryKey.encode(decoded),
            encoded
        )
        XCTAssertThrowsError(try UDaBackupRecoveryKey.decode("not-a-key"))
        let png = try XCTUnwrap(UDaBackupQRCode.pngData(for: encoded))
        XCTAssertTrue(png.starts(with: [0x89, 0x50, 0x4E, 0x47]))
    }

    func testLegacySMTPWithoutDeliveryMethodInfersSMTP() throws {
        let json = """
        {"host":"smtp.163.com","port":465,"username":"writer@163.com","senderAddress":"writer@163.com","recipientAddress":"writer@163.com","encryption":"ssl"}
        """
        let settings = try JSONDecoder().decode(UDaSMTPMailSettings.self, from: Data(json.utf8))
        XCTAssertEqual(settings.deliveryMethod, .smtp)
        XCTAssertTrue(settings.isConfigured)
    }

    func testEmptySMTPConfigUsesSystemClient() throws {
        let settings = UDaSMTPMailSettings()
        XCTAssertEqual(settings.deliveryMethod, .systemClient)
        XCTAssertFalse(settings.isConfiguredForDelivery)
        var withRecipient = settings
        withRecipient.recipientAddress = "writer@example.com"
        XCTAssertTrue(withRecipient.isConfiguredForDelivery)
    }

    func testSMTPProviderPresetMatchesEmailDomain() {
        XCTAssertEqual(UDaSMTPProviderPreset.matching(email: "writer@qq.com")?.id, "qq")
        XCTAssertEqual(UDaSMTPProviderPreset.matching(email: "writer@163.com")?.host, "smtp.163.com")
        XCTAssertEqual(UDaSMTPProviderPreset.matching(email: "writer@gmail.com")?.port, 587)
        XCTAssertEqual(UDaSMTPProviderPreset.matching(email: "writer@gmail.com")?.encryption, .startTLS)
        XCTAssertEqual(UDaSMTPProviderPreset.matching(email: "writer@outlook.com")?.host, "smtp-mail.outlook.com")
        XCTAssertEqual(UDaSMTPProviderPreset.matching(email: "writer@icloud.com")?.host, "smtp.mail.me.com")
        XCTAssertNil(UDaSMTPProviderPreset.matching(email: "writer@example.com"))
        XCTAssertNil(UDaSMTPProviderPreset.matching(email: "not-an-email"))
    }

    func testSMTPMailSettingsRoundTripKeepsDeliveryMethod() throws {
        let original = UDaSMTPMailSettings(
            host: "smtp.gmail.com",
            port: 587,
            username: "writer@gmail.com",
            senderAddress: "writer@gmail.com",
            recipientAddress: "writer@gmail.com",
            encryption: .startTLS,
            deliveryMethod: .smtp
        )
        let data = try JSONEncoder().encode(original)
        let decoded = try JSONDecoder().decode(UDaSMTPMailSettings.self, from: data)
        XCTAssertEqual(decoded, original)
    }

    func testRecoveryKeyMailContentHasBodyAndAttachments() throws {
        let key = UDaBackupRecoveryKey.encode(UDaBackupRecoveryKey.makeNew())
        let mail = UDaRecoveryKeyMailContent.make(key: key)
        XCTAssertTrue(mail.body.contains(key))
        XCTAssertEqual(mail.subject, "UDaInkPrompt 备份恢复密钥")
        XCTAssertEqual(mail.attachments.count, 2)
        XCTAssertTrue(mail.attachments[0].fileName.hasSuffix(".txt"))
        XCTAssertTrue(mail.attachments[1].fileName.hasSuffix(".png"))
        XCTAssertTrue(mail.attachments[1].data.starts(with: [0x89, 0x50, 0x4E, 0x47]))
    }

    func testSMTPMimeContainsAttachments() throws {
        let settings = UDaSMTPMailSettings(
            host: "smtp.example.com",
            port: 465,
            username: "writer@example.com",
            senderAddress: "writer@example.com",
            recipientAddress: "writer@example.com"
        )
        let attachment = UDaMailAttachment(
            fileName: "恢复密钥.txt",
            mimeType: "text/plain",
            data: Data("secret".utf8)
        )
        let message = UDaSMTPMIMEBuilder.build(
            settings: settings,
            subject: "恢复密钥",
            body: "正文",
            attachments: [attachment]
        )
        XCTAssertTrue(message.contains("multipart/mixed"))
        XCTAssertTrue(message.contains("Content-Disposition: attachment"))
        XCTAssertTrue(message.contains("=?UTF-8?B?"))
        XCTAssertTrue(message.contains("subject") || message.contains("Subject: "))
    }
}

final class UDaMockURLProtocol: URLProtocol {
    static var handler: ((URLRequest) -> (Int, [String: String], Data))?

    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }

    override func startLoading() {
        guard let handler = Self.handler, let url = request.url else {
            client?.urlProtocol(self, didFailWithError: URLError(.badURL))
            return
        }
        let (status, headers, data) = handler(request)
        let response = HTTPURLResponse(
            url: url,
            statusCode: status,
            httpVersion: "HTTP/1.1",
            headerFields: headers
        )!
        client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
        client?.urlProtocol(self, didLoad: data)
        client?.urlProtocolDidFinishLoading(self)
    }

    override func stopLoading() {}
}

extension UDaBackupTests {
    func testWebDAVProviderRoundTripWithHTTPStub() async throws {
        let projectURL = tempRoot.appendingPathComponent("WebDAV测试.udaink")
        let document = try UDaProjectStore.create(at: projectURL, title: "WebDAV测试", author: "作者", genre: "仙侠")
        let fileName = "20260101-120000_WebDAV测试.udainkbackup"
        let payload = Data("encrypted-payload".utf8)
        var seenMethods: [String] = []

        UDaMockURLProtocol.handler = { request in
            seenMethods.append(request.httpMethod ?? "")
            XCTAssertEqual(request.value(forHTTPHeaderField: "Authorization"), "Basic dTpw")
            let path = request.url?.path ?? ""
            if request.httpMethod == "PROPFIND" {
                let xml = """
                <?xml version="1.0" encoding="utf-8"?>
                <d:multistatus xmlns:d="DAV:">
                  <d:response>
                    <d:href>/dav/Backups/project-\(document.project.id.uuidString.lowercased())/\(fileName)</d:href>
                    <d:propstat><d:prop>
                      <d:getcontentlength>\(payload.count)</d:getcontentlength>
                      <d:getlastmodified>Wed, 21 Oct 2015 07:28:00 GMT</d:getlastmodified>
                    </d:prop></d:propstat>
                  </d:response>
                </d:multistatus>
                """
                return (207, [:], Data(xml.utf8))
            }
            if request.httpMethod == "MKCOL" { return (201, [:], Data()) }
            if request.httpMethod == "PUT", path.hasSuffix(fileName) { return (201, [:], Data()) }
            if request.httpMethod == "GET", path.hasSuffix(fileName) { return (200, [:], payload) }
            if request.httpMethod == "DELETE" { return (204, [:], Data()) }
            return (404, [:], Data())
        }
        defer { UDaMockURLProtocol.handler = nil }

        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [UDaMockURLProtocol.self]
        let session = URLSession(configuration: configuration)
        let settings = UDaWebDAVSettings(
            serverURL: "https://dav.test/dav/",
            username: "u",
            basePath: "Backups"
        )
        let provider = try UDaWebDAVBackupProvider(settings: settings, password: "p", session: session)

        try await provider.testConnection()
        let uploadURL = tempRoot.appendingPathComponent("upload.bin")
        try payload.write(to: uploadURL)
        try await provider.uploadBackup(fileURL: uploadURL, project: document.project, fileName: fileName)

        let list = try await provider.listBackups(for: document.project)
        XCTAssertEqual(list.count, 1)
        XCTAssertEqual(list.first?.fileName, fileName)

        let downloaded = tempRoot.appendingPathComponent("downloaded.bin")
        try await provider.download(try XCTUnwrap(list.first), to: downloaded)
        XCTAssertEqual(try Data(contentsOf: downloaded), payload)

        try await provider.delete(try XCTUnwrap(list.first))
        XCTAssertTrue(seenMethods.contains("PUT"))
        XCTAssertTrue(seenMethods.contains("GET"))
        XCTAssertTrue(seenMethods.contains("DELETE"))
    }
}
