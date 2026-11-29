import Foundation

/// 通用 WebDAV 备份目的地。坚果云只是默认服务器地址，不写死任何专属协议。
public final class UDaWebDAVBackupProvider: UDaBackupProvider {
    public let displayName = "WebDAV"

    private let settings: UDaWebDAVSettings
    private let password: String
    private let session: URLSession
    private let serverURL: URL
    private let basePathComponents: [String]

    public init(
        settings: UDaWebDAVSettings,
        password: String,
        session: URLSession? = nil
    ) throws {
        let trimmedURL = settings.serverURL.trimmingCharacters(in: .whitespacesAndNewlines)
        var raw = trimmedURL
        if !raw.lowercased().hasPrefix("http://") && !raw.lowercased().hasPrefix("https://") {
            raw = "https://" + raw
        }
        guard var components = URLComponents(string: raw), components.host != nil else {
            throw UDaBackupProviderError.invalidURL(settings.serverURL)
        }
        if components.path.isEmpty {
            components.path = "/"
        }
        guard let url = components.url else {
            throw UDaBackupProviderError.invalidURL(settings.serverURL)
        }
        self.settings = settings
        self.password = password
        self.serverURL = url
        self.basePathComponents = settings.basePath
            .split(separator: "/")
            .map { String($0).trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
        let configuration = URLSessionConfiguration.ephemeral
        configuration.timeoutIntervalForRequest = 30
        configuration.timeoutIntervalForResource = 120
        configuration.waitsForConnectivity = false
        self.session = session ?? URLSession(configuration: configuration)
    }

    // MARK: - 地址

    private func url(byAppending components: [String], to base: URL) -> URL {
        components.reduce(base) { $0.appendingPathComponent($1) }
    }

    private var rootURL: URL {
        url(byAppending: basePathComponents.isEmpty ? [UDaBackupNaming.rootFolderName] : basePathComponents, to: serverURL)
    }

    private func projectDirectory(for project: UDaProject) -> URL {
        rootURL.appendingPathComponent(UDaBackupNaming.projectFolder(for: project), isDirectory: true)
    }

    // MARK: - 协议实现

    public func testConnection() async throws {
        let (_, response) = try await send(method: "PROPFIND", url: serverURL, headers: ["Depth": "0"])
        guard [200, 207].contains(response.statusCode) else {
            throw UDaBackupProviderError.httpStatus(response.statusCode, "请检查服务器地址。")
        }
    }

    public func uploadBackup(fileURL: URL, project: UDaProject, fileName: String) async throws {
        try await ensureBaseDirectories()
        let directory = projectDirectory(for: project)
        try await ensureDirectory(directory)
        let destination = directory.appendingPathComponent(fileName)
        let data = try Data(contentsOf: fileURL)
        let (_, response) = try await send(
            method: "PUT",
            url: destination,
            headers: ["Content-Type": "application/octet-stream"],
            body: data
        )
        guard [200, 201, 204].contains(response.statusCode) else {
            throw UDaBackupProviderError.httpStatus(response.statusCode, "上传备份失败。")
        }
    }

    public func listBackups(for project: UDaProject) async throws -> [UDaRemoteBackup] {
        let directory = projectDirectory(for: project)
        let response: (Data, HTTPURLResponse)
        do {
            response = try await send(
                method: "PROPFIND",
                url: directory,
                headers: ["Depth": "1", "Content-Type": "application/xml; charset=utf-8"],
                body: Data("""
                <?xml version="1.0" encoding="utf-8"?>
                <d:propfind xmlns:d="DAV:">
                  <d:prop>
                    <d:resourcetype/>
                    <d:getcontentlength/>
                    <d:getlastmodified/>
                  </d:prop>
                </d:propfind>
                """.utf8)
            )
        } catch let error as UDaBackupProviderError {
            if case .httpStatus(let code, _) = error, code == 404 {
                return []
            }
            throw error
        }
        guard response.1.statusCode == 207 || response.1.statusCode == 200 else {
            throw UDaBackupProviderError.httpStatus(response.1.statusCode, "读取备份列表失败。")
        }
        let parser = WebDAVMultistatusParser()
        let xmlParser = XMLParser(data: response.0)
        xmlParser.shouldProcessNamespaces = true
        xmlParser.delegate = parser
        guard xmlParser.parse() else {
            throw UDaBackupProviderError.invalidResponse("无法解析 WebDAV 备份列表。")
        }
        return parser.items.compactMap { item -> UDaRemoteBackup? in
            guard !item.isDirectory,
                  let name = item.fileName,
                  UDaBackupNaming.isBackupFile(name),
                  let absolute = absoluteURL(for: item.href)
            else { return nil }
            let fallbackDate = UDaBackupNaming.date(fromBackupFileName: name) ?? .distantPast
            return UDaRemoteBackup(
                id: absolute.absoluteString,
                fileName: name,
                modifiedAt: item.modifiedAt ?? fallbackDate,
                byteSize: item.byteSize ?? 0
            )
        }
    }

    public func download(_ backup: UDaRemoteBackup, to destinationURL: URL) async throws {
        guard let url = URL(string: backup.id) else {
            throw UDaBackupProviderError.invalidURL(backup.id)
        }
        let (data, response) = try await send(method: "GET", url: url)
        guard response.statusCode == 200 else {
            throw UDaBackupProviderError.httpStatus(response.statusCode, "下载备份失败。")
        }
        let fileManager = FileManager.default
        try fileManager.createDirectory(
            at: destinationURL.deletingLastPathComponent(),
            withIntermediateDirectories: true
        )
        try data.write(to: destinationURL, options: .atomic)
    }

    public func delete(_ backup: UDaRemoteBackup) async throws {
        guard let url = URL(string: backup.id) else {
            throw UDaBackupProviderError.invalidURL(backup.id)
        }
        let (_, response) = try await send(method: "DELETE", url: url)
        guard [200, 202, 204, 404].contains(response.statusCode) else {
            throw UDaBackupProviderError.httpStatus(response.statusCode, "删除旧备份失败。")
        }
    }

    // MARK: - WebDAV 目录与请求

    private func ensureBaseDirectories() async throws {
        var current = serverURL
        for component in basePathComponents.isEmpty ? [UDaBackupNaming.rootFolderName] : basePathComponents {
            current = current.appendingPathComponent(component)
            try await ensureDirectory(current)
        }
    }

    private func ensureDirectory(_ url: URL) async throws {
        let (_, response) = try await send(method: "MKCOL", url: url)
        if [200, 201, 204, 405].contains(response.statusCode) { return }
        if response.statusCode == 409 {
            throw UDaBackupProviderError.invalidResponse("WebDAV 上级目录不存在：\(url.path)")
        }
        throw UDaBackupProviderError.httpStatus(response.statusCode, "创建备份目录失败。")
    }

    private func send(
        method: String,
        url: URL,
        headers: [String: String] = [:],
        body: Data? = nil
    ) async throws -> (Data, HTTPURLResponse) {
        guard !password.isEmpty else { throw UDaBackupProviderError.noPassword }
        var request = URLRequest(url: url)
        request.httpMethod = method
        request.timeoutInterval = 30
        request.cachePolicy = .reloadIgnoringLocalCacheData
        let login = "\(settings.username):\(password)"
        request.setValue("Basic \(Data(login.utf8).base64EncodedString())", forHTTPHeaderField: "Authorization")
        for (key, value) in headers {
            request.setValue(value, forHTTPHeaderField: key)
        }
        request.httpBody = body
        if body != nil {
            request.setValue("\(body!.count)", forHTTPHeaderField: "Content-Length")
        }
        let (data, response) = try await session.data(for: request)
        guard let http = response as? HTTPURLResponse else {
            throw UDaBackupProviderError.invalidResponse("不是 HTTP 响应。")
        }
        return (data, http)
    }

    private func absoluteURL(for href: String) -> URL? {
        let decoded = href.trimmingCharacters(in: .whitespacesAndNewlines)
        if let url = URL(string: decoded), url.scheme != nil {
            return url
        }
        return URL(string: decoded, relativeTo: serverURL)?.absoluteURL
    }
}

// MARK: - PROPFIND XML 解析

final class WebDAVMultistatusParser: NSObject, XMLParserDelegate {
    struct Item {
        var href: String = ""
        var isDirectory = false
        var byteSize: Int64?
        var modifiedAt: Date?
        var fileName: String? {
            let trimmed = href.trimmingCharacters(in: CharacterSet(charactersIn: "/"))
            guard let last = trimmed.split(separator: "/").last else { return nil }
            return String(last).removingPercentEncoding ?? String(last)
        }
    }

    private(set) var items: [Item] = []
    private var current: Item?
    private var currentElement = ""
    private var buffer = ""

    func parser(
        _ parser: XMLParser,
        didStartElement elementName: String,
        namespaceURI: String?,
        qualifiedName qName: String?,
        attributes attributeDict: [String: String] = [:]
    ) {
        currentElement = elementName
        buffer = ""
        if elementName == "response" {
            current = Item()
        } else if elementName == "collection", current != nil {
            current?.isDirectory = true
        }
    }

    func parser(_ parser: XMLParser, foundCharacters string: String) {
        buffer += string
    }

    func parser(
        _ parser: XMLParser,
        didEndElement elementName: String,
        namespaceURI: String?,
        qualifiedName qName: String?
    ) {
        guard let item = current else { return }
        switch elementName {
        case "href":
            if item.href.isEmpty { current?.href = buffer.trimmingCharacters(in: .whitespacesAndNewlines) }
        case "getcontentlength":
            current?.byteSize = Int64(buffer.trimmingCharacters(in: .whitespacesAndNewlines))
        case "getlastmodified":
            current?.modifiedAt = WebDAVDateParser.parse(buffer.trimmingCharacters(in: .whitespacesAndNewlines))
        case "response":
            items.append(item)
            current = nil
        default:
            break
        }
        buffer = ""
        currentElement = ""
    }
}

enum WebDAVDateParser {
    static func parse(_ value: String) -> Date? {
        guard !value.isEmpty else { return nil }
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = TimeZone(secondsFromGMT: 0)
        formatter.dateFormat = "EEE, dd MMM yyyy HH:mm:ss z"
        return formatter.date(from: value)
    }
}
