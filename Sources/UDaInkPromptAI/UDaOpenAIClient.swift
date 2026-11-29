import Foundation
import UDaInkPromptCore

public struct UDaChatMessage: Codable, Equatable {
    public var role: String
    public var content: String

    public init(role: String, content: String) {
        self.role = role
        self.content = content
    }

    public static func system(_ text: String) -> UDaChatMessage { .init(role: "system", content: text) }
    public static func user(_ text: String) -> UDaChatMessage { .init(role: "user", content: text) }
}

public enum UDaAIError: LocalizedError {
    case invalidURL(String)
    case http(Int, String)
    case emptyResponse
    case decoding(String)

    public var errorDescription: String? {
        switch self {
        case .invalidURL(let value):
            return "接口地址无效：\(value)"
        case .http(let status, let message):
            let detail = message.isEmpty ? "无响应内容" : message
            return "接口返回 HTTP \(status)：\(detail)"
        case .emptyResponse:
            return "模型返回了空内容"
        case .decoding(let detail):
            return "响应解析失败：\(detail)"
        }
    }
}

/// SSE 增量解析器（独立出来便于单元测试）。
public struct UDaSSEStreamParser {
    public private(set) var isFinished = false
    public private(set) var errorMessage: String?

    public init() {}

    public mutating func consume(line: String) -> String? {
        let trimmed = line.trimmingCharacters(in: .whitespacesAndNewlines)
        guard trimmed.hasPrefix("data:") else { return nil }
        let payload = String(trimmed.dropFirst(5)).trimmingCharacters(in: .whitespacesAndNewlines)
        if payload.isEmpty { return nil }
        if payload == "[DONE]" {
            isFinished = true
            return nil
        }
        guard let data = payload.data(using: .utf8) else { return nil }
        do {
            let chunk = try JSONDecoder().decode(UDaStreamChunk.self, from: data)
            if let message = chunk.error?.message {
                errorMessage = message
                return nil
            }
            return chunk.choices?.first?.delta?.content
        } catch {
            return nil
        }
    }
}

struct UDaStreamChunk: Decodable {
    struct Choice: Decodable {
        struct Delta: Decodable {
            let content: String?
        }
        let delta: Delta?
    }
    struct APIError: Decodable {
        let message: String?
    }
    let choices: [Choice]?
    let error: APIError?
}

struct UDaChatCompletionResponse: Decodable {
    struct Choice: Decodable {
        struct Message: Decodable {
            let content: String?
        }
        let message: Message
    }
    struct APIError: Decodable {
        let message: String?
    }
    let choices: [Choice]?
    let error: APIError?
}

private struct UDaChatRequestPayload: Encodable {
    let model: String
    let messages: [UDaChatMessage]
    let temperature: Double
    let max_tokens: Int
    let stream: Bool
}

/// 统一 OpenAI 兼容协议的客户端。
/// 一套实现覆盖 OpenAI / DeepSeek / Kimi / 智谱 / 硅基流动 / Ollama 等。
public enum UDaOpenAIClient {
    private static let session: URLSession = {
        let configuration = URLSessionConfiguration.default
        configuration.timeoutIntervalForRequest = 240
        configuration.timeoutIntervalForResource = 900
        configuration.waitsForConnectivity = false
        return URLSession(configuration: configuration)
    }()

    public static func chat(
        provider: UDaProviderConfig,
        model: UDaModelProfile,
        messages: [UDaChatMessage],
        apiKey: String?,
        stream: Bool,
        onDelta: (@Sendable (String) -> Void)? = nil
    ) async throws -> String {
        guard let url = endpointURL(baseURL: provider.baseURL) else {
            throw UDaAIError.invalidURL(provider.baseURL)
        }

        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.timeoutInterval = 300
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        if stream {
            request.setValue("text/event-stream", forHTTPHeaderField: "Accept")
        }
        if let apiKey, !apiKey.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            request.setValue("Bearer \(apiKey)", forHTTPHeaderField: "Authorization")
        }

        let payload = UDaChatRequestPayload(
            model: model.model,
            messages: messages,
            temperature: model.temperature,
            max_tokens: model.maxTokens,
            stream: stream
        )
        request.httpBody = try JSONEncoder().encode(payload)

        if stream {
            return try await streamChat(request: request, onDelta: onDelta)
        }
        return try await completeChat(request: request)
    }

    public static func listModels(provider: UDaProviderConfig, apiKey: String?) async throws -> [String] {
        guard let base = normalizedBaseURL(provider.baseURL),
              let url = URL(string: base + "/models") else {
            throw UDaAIError.invalidURL(provider.baseURL)
        }
        var request = URLRequest(url: url)
        request.httpMethod = "GET"
        request.timeoutInterval = 30
        if let apiKey, !apiKey.isEmpty {
            request.setValue("Bearer \(apiKey)", forHTTPHeaderField: "Authorization")
        }
        let (data, response) = try await session.data(for: request)
        guard let http = response as? HTTPURLResponse else { throw UDaAIError.emptyResponse }
        guard (200..<300).contains(http.statusCode) else {
            throw UDaAIError.http(http.statusCode, String(data: data, encoding: .utf8) ?? "")
        }
        struct ModelList: Decodable {
            struct Item: Decodable { let id: String }
            let data: [Item]
        }
        let list = try JSONDecoder().decode(ModelList.self, from: data)
        return list.data.map(\.id)
    }

    // MARK: - 非流式

    private static func completeChat(request: URLRequest) async throws -> String {
        let (data, response) = try await session.data(for: request)
        guard let http = response as? HTTPURLResponse else { throw UDaAIError.emptyResponse }
        guard (200..<300).contains(http.statusCode) else {
            let body = String(data: data, encoding: .utf8) ?? ""
            throw UDaAIError.http(http.statusCode, trimmedErrorBody(body))
        }
        guard let decoded = try? JSONDecoder().decode(UDaChatCompletionResponse.self, from: data) else {
            throw UDaAIError.decoding(String(data: data, encoding: .utf8) ?? "unknown")
        }
        if let message = decoded.error?.message {
            throw UDaAIError.http(-1, message)
        }
        guard let content = decoded.choices?.first?.message.content else {
            throw UDaAIError.emptyResponse
        }
        return content
    }

    // MARK: - 流式

    private static func streamChat(
        request: URLRequest,
        onDelta: (@Sendable (String) -> Void)?
    ) async throws -> String {
        let (bytes, response) = try await session.bytes(for: request)
        guard let http = response as? HTTPURLResponse else { throw UDaAIError.emptyResponse }
        guard (200..<300).contains(http.statusCode) else {
            var body = ""
            for try await line in bytes.lines {
                body += line + "\n"
                if body.count > 2000 { break }
            }
            throw UDaAIError.http(http.statusCode, trimmedErrorBody(body))
        }

        var parser = UDaSSEStreamParser()
        var fullText = ""
        for try await line in bytes.lines {
            if let delta = parser.consume(line: line), !delta.isEmpty {
                fullText += delta
                onDelta?(delta)
            }
            if parser.isFinished { break }
        }
        if let message = parser.errorMessage {
            throw UDaAIError.http(-1, message)
        }
        guard !fullText.isEmpty else { throw UDaAIError.emptyResponse }
        return fullText
    }

    // MARK: - 工具

    public static func endpointURL(baseURL: String) -> URL? {
        guard let base = normalizedBaseURL(baseURL) else { return nil }
        if base.hasSuffix("/chat/completions") {
            return URL(string: base)
        }
        return URL(string: base + "/chat/completions")
    }

    private static func normalizedBaseURL(_ raw: String) -> String? {
        var base = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !base.isEmpty else { return nil }
        while base.hasSuffix("/") { base.removeLast() }
        guard URL(string: base) != nil else { return nil }
        return base
    }

    private static func trimmedErrorBody(_ body: String) -> String {
        let trimmed = body.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.isEmpty { return "" }
        if trimmed.count > 600 { return String(trimmed.prefix(600)) + "…" }
        return trimmed
    }
}
