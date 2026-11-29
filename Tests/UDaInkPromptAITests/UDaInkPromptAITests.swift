import XCTest
import UDaInkPromptCore
@testable import UDaInkPromptAI

final class UDaSSEParserTests: XCTestCase {
    func testParsesDeltaContent() {
        var parser = UDaSSEStreamParser()
        let line1 = "data: {\"choices\":[{\"delta\":{\"content\":\"你\"}}]}"
        let line2 = "data: {\"choices\":[{\"delta\":{\"content\":\"好\"}}]}"
        XCTAssertEqual(parser.consume(line: line1), "你")
        XCTAssertEqual(parser.consume(line: line2), "好")
        XCTAssertEqual(parser.consume(line: "data: [DONE]"), nil)
        XCTAssertTrue(parser.isFinished)
    }

    func testIgnoresNonDataLinesAndEmptyKeepAlive() {
        var parser = UDaSSEStreamParser()
        XCTAssertNil(parser.consume(line: ": keep-alive"))
        XCTAssertNil(parser.consume(line: ""))
        XCTAssertNil(parser.consume(line: "event: message"))
    }

    func testDecodesAPIError() {
        var parser = UDaSSEStreamParser()
        let line = "data: {\"error\":{\"message\":\"余额不足\"}}"
        XCTAssertNil(parser.consume(line: line))
        XCTAssertEqual(parser.errorMessage, "余额不足")
    }
}

final class UDaEndpointTests: XCTestCase {
    func testEndpointNormalization() {
        XCTAssertEqual(
            UDaOpenAIClient.endpointURL(baseURL: "https://api.deepseek.com/v1")?.absoluteString,
            "https://api.deepseek.com/v1/chat/completions"
        )
        XCTAssertEqual(
            UDaOpenAIClient.endpointURL(baseURL: "https://api.deepseek.com/v1/")?.absoluteString,
            "https://api.deepseek.com/v1/chat/completions"
        )
        XCTAssertEqual(
            UDaOpenAIClient.endpointURL(baseURL: "https://example.com/v1/chat/completions")?.absoluteString,
            "https://example.com/v1/chat/completions"
        )
        XCTAssertNil(UDaOpenAIClient.endpointURL(baseURL: "   "))
    }
}

final class UDaRoleplayEngineTests: XCTestCase {
    private func makeCharacters() -> [UDaAsset] {
        [
            UDaAsset(title: "林惊鸿", kind: .character, content: "少年剑客", character: UDaCharacterProfile(displayName: "林惊鸿")),
            UDaAsset(title: "沈砚", kind: .character, content: "冷面师兄", character: UDaCharacterProfile(displayName: "沈砚"))
        ]
    }

    func testSpeakerRotation() {
        let characters = makeCharacters()
        var session = UDaRoleplaySession(title: "测试", scene: "山门")
        session.characterAssetIDs = characters.map(\.id)

        XCTAssertEqual(UDaRoleplayEngine.nextSpeaker(session: session, characterAssets: characters), .director)

        session.transcript.append(UDaTranscriptEntry(kind: .director, speakerName: "导演", text: "夜色沉沉。"))
        XCTAssertEqual(
            UDaRoleplayEngine.nextSpeaker(session: session, characterAssets: characters),
            .character(characters[0].id)
        )

        session.transcript.append(UDaTranscriptEntry(kind: .character, speakerName: "林惊鸿", text: "师兄。", characterAssetID: characters[0].id))
        XCTAssertEqual(
            UDaRoleplayEngine.nextSpeaker(session: session, characterAssets: characters),
            .character(characters[1].id)
        )

        session.transcript.append(UDaTranscriptEntry(kind: .character, speakerName: "沈砚", text: "嗯。", characterAssetID: characters[1].id))
        XCTAssertEqual(UDaRoleplayEngine.nextSpeaker(session: session, characterAssets: characters), .director)
    }

    func testPrepareStepBuildsCharacterPrompt() {
        let characters = makeCharacters()
        var session = UDaRoleplaySession(title: "夜谈", scene: "青云山，月下。")
        session.characterAssetIDs = characters.map(\.id)
        session.transcript = [UDaTranscriptEntry(kind: .director, speakerName: "导演", text: "山风掠过。")]

        var project = UDaProject(title: "书", genre: "仙侠", globalPrompt: "全局规则")
        project.taskTemplates = UDaTaskDefaults.templates()
        let document = UDaProjectDocument(project: project, assets: characters)

        let step = UDaRoleplayEngine.prepareStep(session: session, document: document, defaultModelID: nil)
        XCTAssertEqual(step?.speaker, .character(characters[0].id))
        XCTAssertEqual(step?.displayName, "林惊鸿")
        XCTAssertTrue(step?.userPrompt.contains("林惊鸿") == true)
        XCTAssertTrue(step?.userPrompt.contains("少年剑客") == true)
        XCTAssertTrue(step?.userPrompt.contains("山风掠过") == true)
        XCTAssertTrue(step?.systemPrompt.contains("全局规则") == true)
    }
}

final class UDaLiveDeepSeekTests: XCTestCase {
    func testLiveChatIfKeyProvided() async throws {
        guard let key = ProcessInfo.processInfo.environment["UDAIN_LIVE_API_KEY"], !key.isEmpty else {
            throw XCTSkip("未提供 UDAIN_LIVE_API_KEY，跳过真实联调。")
        }
        let provider = UDaProviderConfig(name: "DeepSeek Live", baseURL: "https://api.deepseek.com/v1")
        let model = UDaModelProfile(
            name: "DeepSeek Flash Live",
            providerID: provider.id,
            model: "deepseek-flash",
            temperature: 0.3,
            maxTokens: 512
        )
        let messages: [UDaChatMessage] = [
            .system("你是一个只输出 JSON 的助手。"),
            .user("请输出 {\"ok\":true}，不要任何解释。")
        ]
        let text = try await UDaOpenAIClient.chat(
            provider: provider,
            model: model,
            messages: messages,
            apiKey: key,
            stream: false
        )
        XCTAssertFalse(text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
        print("LIVE OUTPUT: \(text)")
    }

    func testLiveStreamIfKeyProvided() async throws {
        guard let key = ProcessInfo.processInfo.environment["UDAIN_LIVE_API_KEY"], !key.isEmpty else {
            throw XCTSkip("未提供 UDAIN_LIVE_API_KEY，跳过真实联调。")
        }
        let provider = UDaProviderConfig(name: "DeepSeek Live", baseURL: "https://api.deepseek.com/v1")
        let model = UDaModelProfile(
            name: "DeepSeek Flash Live",
            providerID: provider.id,
            model: "deepseek-flash",
            temperature: 0.3,
            maxTokens: 256
        )
        let text = try await UDaOpenAIClient.chat(
            provider: provider,
            model: model,
            messages: [.user("用一句中文回答：什么是剑？")],
            apiKey: key,
            stream: true
        )
        XCTAssertFalse(text.isEmpty)
        print("LIVE STREAM OUTPUT: \(text)")
    }
}
