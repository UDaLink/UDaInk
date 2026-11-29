import Foundation
import UDaInkPromptCore

/// 把「模型档案 + 服务商 + 提示词」组合成一次真实调用。
/// API Key 从 Keychain 读取；本地服务（如 Ollama）没有 Key 时照常请求。
public enum UDaGenerationService {
    public static func run(
        model: UDaModelProfile,
        provider: UDaProviderConfig,
        systemPrompt: String,
        userPrompt: String,
        stream: Bool = true,
        onDelta: (@Sendable (String) -> Void)? = nil
    ) async throws -> String {
        var messages: [UDaChatMessage] = []
        let trimmedSystem = systemPrompt.trimmingCharacters(in: .whitespacesAndNewlines)
        if !trimmedSystem.isEmpty {
            messages.append(.system(trimmedSystem))
        }
        messages.append(.user(userPrompt))
        let key = UDaKeychain.key(for: provider.id)
        return try await UDaOpenAIClient.chat(
            provider: provider,
            model: model,
            messages: messages,
            apiKey: key,
            stream: stream,
            onDelta: onDelta
        )
    }

    public static func run(
        modelID: UUID,
        settings: UDaAppSettings,
        systemPrompt: String,
        userPrompt: String,
        stream: Bool = true,
        onDelta: (@Sendable (String) -> Void)? = nil
    ) async throws -> String {
        guard let model = settings.model(with: modelID) else {
            throw UDaAIError.invalidURL("未找到模型档案 \(modelID.uuidString)")
        }
        guard let provider = settings.provider(for: model) else {
            throw UDaAIError.invalidURL("模型「\(model.name)」未绑定服务商")
        }
        return try await run(
            model: model,
            provider: provider,
            systemPrompt: systemPrompt,
            userPrompt: userPrompt,
            stream: stream,
            onDelta: onDelta
        )
    }
}
