import SwiftUI
import AppKit
import UDaInkPromptCore
import UDaInkPromptAI

public struct UDaSettingsView: View {
    @EnvironmentObject private var app: UDaAppState

    @State private var draft = UDaAppSettings()
    @State private var selectedProviderID: UUID?
    @State private var apiKeyInput = ""
    @State private var keyStatus = ""
    @State private var testStatus = ""
    @State private var testing = false
    @State private var loaded = false
    @State private var showingDeleteProvider = false

    public init() {}

    public var body: some View {
        TabView {
            modelSettings
                .tabItem { Label("模型服务", systemImage: "cpu") }
            UDaBackupSettingsView()
                .tabItem { Label("备份与同步", systemImage: "externaldrive.badge.icloud") }
            aboutView
                .tabItem { Label("关于", systemImage: "info.circle") }
        }
        .frame(width: 820, height: 560)
        .onAppear { loadDraft() }
    }

    // MARK: - 模型设置

    private var modelSettings: some View {
        VStack(spacing: 0) {
            HStack(spacing: 0) {
                providerList
                    .frame(width: 230)
                Divider()
                providerDetail
            }
            Divider()
            bottomBar
        }
    }

    private var providerList: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack {
                UDaSectionTitle("服务商")
                Spacer()
                Menu {
                    Button("DeepSeek 预设") { addPreset(.deepSeek) }
                    Button("OpenAI 预设") { addPreset(.openAI) }
                    Button("Ollama 本地预设") { addPreset(.ollama) }
                    Divider()
                    Button("空白自定义") { addPreset(.custom) }
                } label: {
                    Image(systemName: "plus")
                        .font(.system(size: 10, weight: .bold))
                }
                .menuStyle(.borderlessButton)
                .fixedSize()
            }
            .padding(12)

            ScrollView {
                VStack(spacing: 2) {
                    ForEach(draft.providers) { provider in
                        Button {
                            selectedProviderID = provider.id
                            loadKey(for: provider)
                        } label: {
                            HStack(spacing: 7) {
                                Image(systemName: "server.rack")
                                    .font(.system(size: 10))
                                    .foregroundStyle(selectedProviderID == provider.id ? UDaTheme.accent : .secondary)
                                VStack(alignment: .leading, spacing: 1) {
                                    Text(provider.name)
                                        .font(.system(size: 11, weight: .medium))
                                        .lineLimit(1)
                                    Text(provider.baseURL)
                                        .font(.system(size: 8))
                                        .foregroundStyle(.secondary)
                                        .lineLimit(1)
                                        .truncationMode(.middle)
                                }
                                Spacer()
                            }
                            .padding(.horizontal, 10)
                            .padding(.vertical, 5)
                            .contentShape(Rectangle())
                            .background(
                                RoundedRectangle(cornerRadius: 5)
                                    .fill(selectedProviderID == provider.id ? UDaTheme.accentSoft : Color.clear)
                            )
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.horizontal, 6)
            }

            Divider()
            if let provider = selectedProvider {
                Button(role: .destructive) {
                    showingDeleteProvider = true
                } label: {
                    Label("删除当前服务商", systemImage: "trash")
                        .font(.system(size: 10))
                }
                .buttonStyle(.borderless)
                .padding(10)
                .confirmationDialog("删除「\(provider.name)」及其全部模型？", isPresented: $showingDeleteProvider) {
                    Button("删除", role: .destructive) { deleteProvider(provider) }
                    Button("取消", role: .cancel) {}
                }
            }
        }
        .background(UDaTheme.panel.opacity(0.25))
    }

    private var providerDetail: some View {
        Group {
            if let provider = selectedProvider {
                ScrollView {
                    VStack(alignment: .leading, spacing: 14) {
                        HStack {
                            Text(provider.name)
                                .font(.system(size: 16, weight: .semibold))
                            Spacer()
                            if testing {
                                ProgressView().controlSize(.small)
                            }
                            Button("测试连接") { testConnection(provider) }
                                .controlSize(.small)
                                .disabled(testing)
                        }

                        VStack(alignment: .leading, spacing: 4) {
                            label("服务商名称")
                            TextField("名称", text: providerBinding(provider.id, \.name))
                                .textFieldStyle(.roundedBorder)
                            label("Base URL（OpenAI 兼容，通常以 /v1 结尾）")
                            TextField("https://…/v1", text: providerBinding(provider.id, \.baseURL))
                                .textFieldStyle(.roundedBorder)
                                .font(.system(size: 11, design: .monospaced))
                            label("API Key（保存在 macOS 钥匙串，不写入项目）")
                            HStack {
                                SecureField("sk-…", text: $apiKeyInput)
                                    .textFieldStyle(.roundedBorder)
                                    .font(.system(size: 11, design: .monospaced))
                                Button("保存密钥") { saveKey(for: provider) }
                                    .controlSize(.small)
                                Button("清除") {
                                    UDaKeychain.deleteKey(for: provider.id)
                                    apiKeyInput = ""
                                    keyStatus = "未设置"
                                }
                                .controlSize(.small)
                            }
                            HStack(spacing: 8) {
                                Text(keyStatus).font(.system(size: 9)).foregroundStyle(.secondary)
                                Text(testStatus).font(.system(size: 9)).foregroundStyle(.secondary)
                            }
                        }

                        UDaHairline()

                        HStack {
                            UDaSectionTitle("该服务商下的模型")
                            Spacer()
                            Button {
                                addModel(to: provider)
                            } label: {
                                Label("添加模型", systemImage: "plus")
                                    .font(.system(size: 10))
                            }
                            .controlSize(.small)
                        }

                        let models = draft.models.filter { $0.providerID == provider.id }
                        if models.isEmpty {
                            Text("还没有模型。添加一个后即可在生成面板里勾选。")
                                .font(.system(size: 10))
                                .foregroundStyle(.secondary)
                        } else {
                            VStack(spacing: 8) {
                                ForEach(models) { model in
                                    modelCard(model)
                                }
                            }
                        }
                    }
                    .padding(16)
                }
            } else {
                ContentUnavailableView {
                    Label("选择或添加服务商", systemImage: "server.rack")
                } description: {
                    Text("一个服务商可以挂多个模型，密钥按服务商保存一次。")
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(UDaTheme.paper)
    }

    private func modelCard(_ model: UDaModelProfile) -> some View {
        VStack(alignment: .leading, spacing: 7) {
            HStack(spacing: 8) {
                TextField("显示名", text: modelStringBinding(model.id, \.name))
                    .textFieldStyle(.roundedBorder)
                    .frame(width: 180)
                TextField("模型 ID", text: modelStringBinding(model.id, \.model))
                    .textFieldStyle(.roundedBorder)
                    .font(.system(size: 10, design: .monospaced))
                Spacer()
                Button {
                    removeModel(model)
                } label: {
                    Image(systemName: "trash")
                        .font(.system(size: 9))
                }
                .buttonStyle(.borderless)
            }

            HStack(spacing: 12) {
                HStack(spacing: 5) {
                    Text("温度")
                        .font(.system(size: 9))
                        .foregroundStyle(.secondary)
                    Slider(
                        value: Binding(
                            get: { draft.models.first(where: { $0.id == model.id })?.temperature ?? 0.8 },
                            set: { newValue in updateModel(model.id) { $0.temperature = newValue } }
                        ),
                        in: 0...2,
                        step: 0.1
                    )
                    .frame(width: 120)
                    Text(String(format: "%.1f", draft.models.first(where: { $0.id == model.id })?.temperature ?? 0.8))
                        .font(.system(size: 9, design: .monospaced))
                        .foregroundStyle(.secondary)
                        .frame(width: 26)
                }
                HStack(spacing: 5) {
                    Text("最大输出")
                        .font(.system(size: 9))
                        .foregroundStyle(.secondary)
                    TextField("8192", text: Binding(
                        get: { String(draft.models.first(where: { $0.id == model.id })?.maxTokens ?? 8192) },
                        set: { text in
                            if let value = Int(text), value > 0 {
                                updateModel(model.id) { $0.maxTokens = min(value, 200_000) }
                            }
                        }
                    ))
                    .textFieldStyle(.roundedBorder)
                    .frame(width: 76)
                    .font(.system(size: 10, design: .monospaced))
                }
                Spacer()
                if draft.defaultModelID == model.id {
                    UDaTag("应用默认", tint: .green)
                } else {
                    Button("设为默认") {
                        draft.defaultModelID = model.id
                    }
                    .controlSize(.small)
                    .buttonStyle(.borderless)
                }
            }
        }
        .padding(9)
        .background(UDaTheme.panel.opacity(0.35), in: RoundedRectangle(cornerRadius: 8))
    }

    private var bottomBar: some View {
        HStack(spacing: 10) {
            Text("默认模型")
                .font(.system(size: 10))
                .foregroundStyle(.secondary)
            Picker("", selection: $draft.defaultModelID) {
                Text("未设置").tag(Optional<UUID>.none)
                ForEach(draft.models) { model in
                    Text(model.name).tag(Optional(model.id))
                }
            }
            .labelsHidden()
            .frame(width: 200)
            .controlSize(.small)

            Spacer()

            Button("重新载入") {
                loadDraft(force: true)
            }
            .controlSize(.small)

            Button("应用") {
                app.applySettings(draft)
            }
            .buttonStyle(.borderedProminent)
            .tint(UDaTheme.accent)
            .controlSize(.small)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
        .background(UDaTheme.panel.opacity(0.5))
    }

    // MARK: - 关于

    private var aboutView: some View {
        VStack(spacing: 14) {
            Spacer()
            Image(systemName: "text.book.closed.fill")
                .font(.system(size: 42))
                .foregroundStyle(UDaTheme.accent)
            Text("UDaInkPrompt")
                .font(.system(size: 26, weight: .semibold, design: .serif))
            Text("吾道墨引 · 提示词驱动的 AI 小说工作台")
                .font(.system(size: 12))
                .foregroundStyle(.secondary)
            Text("v1.1.0 · MIT License · 本地优先 · 加密备份")
                .font(.system(size: 10, design: .monospaced))
                .foregroundStyle(.tertiary)
            Text("提示词资产固化 · 分层提示词 · 多模型并行 · 演绎室")
                .font(.system(size: 11))
                .foregroundStyle(.secondary)
            Spacer()
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(UDaTheme.paper)
    }

    // MARK: - 逻辑

    private func loadDraft(force: Bool = false) {
        if loaded && !force { return }
        draft = app.settings
        loaded = true
        if selectedProviderID == nil || !draft.providers.contains(where: { $0.id == selectedProviderID }) {
            selectedProviderID = draft.providers.first?.id
        }
        if let provider = selectedProvider {
            loadKey(for: provider)
        }
    }

    private var selectedProvider: UDaProviderConfig? {
        guard let selectedProviderID else { return nil }
        return draft.providers.first { $0.id == selectedProviderID }
    }

    private func loadKey(for provider: UDaProviderConfig) {
        apiKeyInput = UDaKeychain.key(for: provider.id) ?? ""
        keyStatus = apiKeyInput.isEmpty ? "未设置" : "已保存"
        testStatus = ""
    }

    private func saveKey(for provider: UDaProviderConfig) {
        do {
            try UDaKeychain.setKey(apiKeyInput.trimmingCharacters(in: .whitespacesAndNewlines), for: provider.id)
            keyStatus = apiKeyInput.isEmpty ? "已清除" : "已保存"
        } catch {
            keyStatus = error.localizedDescription
        }
    }

    private func providerBinding(_ id: UUID, _ keyPath: WritableKeyPath<UDaProviderConfig, String>) -> Binding<String> {
        Binding(
            get: { draft.providers.first(where: { $0.id == id })?[keyPath: keyPath] ?? "" },
            set: { value in
                if let index = draft.providers.firstIndex(where: { $0.id == id }) {
                    draft.providers[index][keyPath: keyPath] = value
                }
            }
        )
    }

    private func modelStringBinding(_ id: UUID, _ keyPath: WritableKeyPath<UDaModelProfile, String>) -> Binding<String> {
        Binding(
            get: { draft.models.first(where: { $0.id == id })?[keyPath: keyPath] ?? "" },
            set: { value in updateModel(id) { $0[keyPath: keyPath] = value } }
        )
    }

    private func updateModel(_ id: UUID, _ body: (inout UDaModelProfile) -> Void) {
        guard let index = draft.models.firstIndex(where: { $0.id == id }) else { return }
        body(&draft.models[index])
    }

    private enum PresetKind {
        case deepSeek, openAI, ollama, custom
    }

    private func addPreset(_ kind: PresetKind) {
        let provider: UDaProviderConfig
        var models: [UDaModelProfile] = []
        switch kind {
        case .deepSeek:
            provider = UDaProviderConfig(name: "DeepSeek", baseURL: "https://api.deepseek.com/v1")
            models = [
                UDaModelProfile(name: "DeepSeek Flash", providerID: provider.id, model: "deepseek-flash"),
                UDaModelProfile(name: "DeepSeek V4 Pro", providerID: provider.id, model: "deepseek-v4-pro", temperature: 0.7)
            ]
        case .openAI:
            provider = UDaProviderConfig(name: "OpenAI", baseURL: "https://api.openai.com/v1")
            models = [UDaModelProfile(name: "OpenAI 主模型", providerID: provider.id, model: "gpt-4o-mini")]
        case .ollama:
            provider = UDaProviderConfig(name: "Ollama（本地）", baseURL: "http://localhost:11434/v1")
            models = [UDaModelProfile(name: "Ollama · llama3.1", providerID: provider.id, model: "llama3.1", maxTokens: 4096)]
        case .custom:
            provider = UDaProviderConfig(name: "自定义服务商", baseURL: "https://example.com/v1")
            models = [UDaModelProfile(name: "自定义模型", providerID: provider.id, model: "model-name")]
        }
        draft.providers.append(provider)
        draft.models.append(contentsOf: models)
        selectedProviderID = provider.id
        apiKeyInput = ""
        keyStatus = "未设置"
        if draft.defaultModelID == nil, let first = models.first {
            draft.defaultModelID = first.id
        }
    }

    private func addModel(to provider: UDaProviderConfig) {
        let model = UDaModelProfile(name: "新模型", providerID: provider.id, model: "model-name")
        draft.models.append(model)
        if draft.defaultModelID == nil {
            draft.defaultModelID = model.id
        }
    }

    private func removeModel(_ model: UDaModelProfile) {
        draft.models.removeAll { $0.id == model.id }
        if draft.defaultModelID == model.id {
            draft.defaultModelID = draft.models.first?.id
        }
    }

    private func deleteProvider(_ provider: UDaProviderConfig) {
        UDaKeychain.deleteKey(for: provider.id)
        draft.models.removeAll { $0.providerID == provider.id }
        draft.providers.removeAll { $0.id == provider.id }
        if let defaultID = draft.defaultModelID, !draft.models.contains(where: { $0.id == defaultID }) {
            draft.defaultModelID = draft.models.first?.id
        }
        selectedProviderID = draft.providers.first?.id
        if let next = selectedProvider {
            loadKey(for: next)
        }
    }

    private func testConnection(_ provider: UDaProviderConfig) {
        testing = true
        testStatus = "测试中…"
        let key = apiKeyInput
        Task {
            do {
                let models = try await UDaOpenAIClient.listModels(provider: provider, apiKey: key)
                testStatus = "连接成功，\(models.count) 个模型可用"
            } catch {
                testStatus = error.localizedDescription
            }
            testing = false
        }
    }

    private func label(_ text: String) -> some View {
        Text(text).font(.system(size: 9, weight: .medium)).foregroundStyle(.secondary)
    }
}
