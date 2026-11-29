import SwiftUI
import AppKit
import UDaInkPromptCore
import UDaInkPromptAI

@MainActor
final class UDaGenerationRunner: ObservableObject {
    enum State: Equatable {
        case idle
        case running
        case done
        case failed(String)
    }

    struct Item: Identifiable {
        let modelID: UUID
        let name: String
        let providerName: String
        var text: String = ""
        var state: State = .idle
        var id: UUID { modelID }
    }

    @Published var items: [Item] = []
    private var tasks: [Task<Void, Never>] = []
    private var token = UUID()

    var isRunning: Bool {
        items.contains { $0.state == .running }
    }

    func start(
        modelIDs: [UUID],
        settings: UDaAppSettings,
        systemPrompt: String,
        userPrompt: String
    ) {
        cancel()
        let newToken = UUID()
        token = newToken
        items = modelIDs.compactMap { id in
            guard let model = settings.models.first(where: { $0.id == id }) else { return nil }
            let providerName = settings.provider(for: model)?.name ?? "未知服务商"
            return Item(modelID: id, name: model.name, providerName: providerName, state: .running)
        }
        tasks = modelIDs.map { id in
            Task { [weak self] in
                guard let self else { return }
                do {
                    let text = try await UDaGenerationService.run(
                        modelID: id,
                        settings: settings,
                        systemPrompt: systemPrompt,
                        userPrompt: userPrompt,
                        stream: true
                    ) { [weak self] delta in
                        DispatchQueue.main.async {
                            guard let self else { return }
                            MainActor.assumeIsolated {
                                guard self.token == newToken else { return }
                                self.append(delta, modelID: id)
                            }
                        }
                    }
                    guard self.token == newToken else { return }
                    self.finish(modelID: id, text: text)
                } catch {
                    guard self.token == newToken else { return }
                    self.fail(modelID: id, message: error.localizedDescription)
                }
            }
        }
    }

    func cancel() {
        token = UUID()
        tasks.forEach { $0.cancel() }
        tasks = []
        for index in items.indices where items[index].state == .running {
            items[index].state = .idle
        }
    }

    private func append(_ delta: String, modelID: UUID) {
        guard let index = items.firstIndex(where: { $0.modelID == modelID }) else { return }
        items[index].text += delta
    }

    private func finish(modelID: UUID, text: String) {
        guard let index = items.firstIndex(where: { $0.modelID == modelID }) else { return }
        if items[index].text.isEmpty {
            items[index].text = text
        }
        items[index].state = .done
    }

    private func fail(modelID: UUID, message: String) {
        guard let index = items.firstIndex(where: { $0.modelID == modelID }) else { return }
        items[index].state = .failed(message)
    }
}

public struct UDaGenerationSheet: View {
    @EnvironmentObject private var app: UDaAppState
    @Environment(\.dismiss) private var dismiss

    private let context: UDaGenerationContext
    @StateObject private var runner = UDaGenerationRunner()

    @State private var instruction: String
    @State private var selectedModelIDs: Set<UUID> = []
    @State private var includeGlobal = true
    @State private var includeVolume = true
    @State private var includePart = true
    @State private var includeChapter = true
    @State private var showPreview = false
    @State private var didBootstrap = false
    @State private var pendingReplaceItem: UDaGenerationRunner.Item?
    @State private var pendingReplaceMessage = ""
    @State private var showingReplaceConfirm = false

    public init(context: UDaGenerationContext) {
        self.context = context
        _instruction = State(initialValue: context.presetInstruction)
    }

    public var body: some View {
        VStack(spacing: 0) {
            header
            Divider()
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    modelSection
                    instructionSection
                    layerSection
                    previewSection
                }
                .padding(16)
            }
            .frame(maxHeight: 300)
            Divider()
            resultsSection
            Divider()
            footer
        }
        .frame(width: 1000, height: 780)
        .onAppear(perform: bootstrap)
        .alert("确认替换目录？", isPresented: $showingReplaceConfirm) {
            Button("取消", role: .cancel) {
                pendingReplaceItem = nil
            }
            Button("替换", role: .destructive) {
                if let item = pendingReplaceItem {
                    adopt(item, mode: .replace)
                }
                pendingReplaceItem = nil
            }
        } message: {
            Text(pendingReplaceMessage)
        }
    }

    // MARK: - 头部

    private var header: some View {
        HStack(alignment: .firstTextBaseline) {
            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 8) {
                    Text(context.taskKind.displayName)
                        .font(.system(size: 18, weight: .semibold))
                    UDaTag("多模型并行", tint: .purple)
                    if runner.isRunning {
                        ProgressView().controlSize(.small)
                    }
                }
                Text(targetLabel)
                    .font(.system(size: 10))
                    .foregroundStyle(.secondary)
            }
            Spacer()
            Button {
                runner.cancel()
                dismiss()
            } label: {
                Image(systemName: "xmark.circle.fill")
                    .font(.system(size: 16))
                    .foregroundStyle(.secondary)
            }
            .buttonStyle(.plain)
        }
        .padding(.horizontal, 18)
        .padding(.vertical, 12)
    }

    // MARK: - 模型

    private var modelSection: some View {
        VStack(alignment: .leading, spacing: 7) {
            HStack {
                UDaSectionTitle("参与生成的模型")
                Spacer()
                if let resolutionText {
                    Text(resolutionText)
                        .font(.system(size: 9))
                        .foregroundStyle(.secondary)
                }
                Text("已选 \(selectedModelIDs.count)")
                    .font(.system(size: 9, design: .monospaced))
                    .foregroundStyle(.secondary)
            }

            if app.settings.models.isEmpty {
                HStack {
                    Text("还没有模型档案。")
                    SettingsLink { Text("打开设置添加") }
                }
                .font(.system(size: 11))
                .foregroundStyle(.secondary)
            } else {
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 210), spacing: 8)], spacing: 8) {
                    ForEach(app.settings.models) { model in
                        modelToggle(model)
                    }
                }
            }
        }
    }

    private func modelToggle(_ model: UDaModelProfile) -> some View {
        let selected = selectedModelIDs.contains(model.id)
        let provider = app.settings.provider(for: model)
        return Button {
            if selected { selectedModelIDs.remove(model.id) } else { selectedModelIDs.insert(model.id) }
        } label: {
            HStack(spacing: 7) {
                Image(systemName: selected ? "checkmark.circle.fill" : "circle")
                    .foregroundStyle(selected ? UDaTheme.accent : Color.secondary)
                VStack(alignment: .leading, spacing: 1) {
                    Text(model.name)
                        .font(.system(size: 11, weight: .medium))
                        .lineLimit(1)
                    Text(provider?.name ?? "未知服务商")
                        .font(.system(size: 9))
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
                Spacer(minLength: 0)
            }
            .padding(8)
            .contentShape(Rectangle())
            .background(
                RoundedRectangle(cornerRadius: 7)
                    .fill(selected ? UDaTheme.accentSoft : UDaTheme.panel.opacity(0.35))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 7)
                    .strokeBorder(selected ? UDaTheme.accent.opacity(0.35) : UDaTheme.hairline, lineWidth: 1)
            )
        }
        .buttonStyle(.plain)
    }

    // MARK: - 补充要求

    private var instructionSection: some View {
        VStack(alignment: .leading, spacing: 5) {
            HStack {
                UDaSectionTitle("补充要求")
                Spacer()
                Text("会作为 {{user.input}} 注入任务模板")
                    .font(.system(size: 9))
                    .foregroundStyle(.tertiary)
            }
            ZStack(alignment: .topLeading) {
                UDaTextEditor(text: $instruction, fontSize: 12)
                    .frame(height: 66)
                    .background(UDaTheme.paper, in: RoundedRectangle(cornerRadius: 7))
                    .overlay(
                        RoundedRectangle(cornerRadius: 7)
                            .strokeBorder(UDaTheme.hairline, lineWidth: 1)
                    )
                if instruction.isEmpty {
                    Text("例如：本章约 3000 字，节奏加快，结尾留钩子")
                        .font(.system(size: 11))
                        .foregroundStyle(.tertiary)
                        .padding(.horizontal, 22)
                        .padding(.vertical, 12)
                        .allowsHitTesting(false)
                }
            }
        }
    }

    private var isDirectoryTask: Bool {
        switch context.target {
        case .volumePartDirectory, .partCatalog: return true
        default: return false
        }
    }

    private var layerNote: String {
        switch context.target {
        case .volumePartDirectory:
            return "本卷大纲会自动带入；只生成篇目录，不生成章节。"
        case .partCatalog:
            return "本卷、本篇大纲会自动带入；只生成章节目录，不生成正文。"
        case .chapterContent:
            return "卷、篇、章大纲会自动按层级带入；引用资产按原文注入；大纲中出现的人物/设定也会自动匹配。"
        default:
            return "对应层级提示词与引用资产会自动带入；大纲中出现的人物/设定也会自动匹配。"
        }
    }

    private var footerNote: String {
        isDirectoryTask
            ? "采用后写入对应目录，可随时撤销修改。"
            : "采用后写入正文 / 大纲 / 资产，可随时撤销修改。"
    }

    // MARK: - 分层开关

    private var layerSection: some View {
        VStack(alignment: .leading, spacing: 6) {
            UDaSectionTitle("注入的提示词层")
            HStack(spacing: 18) {
                Toggle("全局提示词", isOn: $includeGlobal)
                if hasVolume {
                    Toggle("卷提示词", isOn: $includeVolume)
                } else {
                    Toggle("卷提示词", isOn: .constant(false)).disabled(true)
                }
                if hasPart {
                    Toggle("篇提示词", isOn: $includePart)
                } else {
                    Toggle("篇提示词", isOn: .constant(false)).disabled(true)
                }
                if hasChapter {
                    Toggle("章提示词", isOn: $includeChapter)
                } else {
                    Toggle("章提示词", isOn: .constant(false)).disabled(true)
                }
            }
            .toggleStyle(.checkbox)
            .font(.system(size: 11))
            Text(layerNote)
                .font(.system(size: 9))
                .foregroundStyle(.tertiary)
        }
    }

    // MARK: - 预览

    private func assetSummary(for composed: UDaComposedPrompt) -> String {
        let titles = composed.resolvedAssets.map(\.title)
        if titles.isEmpty {
            return "已注入资产：无（本卷/本篇/本章大纲已在 User 提示词中）"
        }
        return "已注入资产：\(titles.joined(separator: "、"))"
    }

    private var previewSection: some View {
        DisclosureGroup(isExpanded: $showPreview) {
            VStack(alignment: .leading, spacing: 8) {
                if let composed {
                    if !composed.missingReferences.isEmpty {
                        Text("缺失引用：\(composed.missingReferences.joined(separator: "、"))")
                            .font(.system(size: 10))
                            .foregroundStyle(.orange)
                    }
                    Text(assetSummary(for: composed))
                        .font(.system(size: 9))
                        .foregroundStyle(.secondary)
                    previewBlock("System", composed.systemPrompt)
                    previewBlock("User", composed.userPrompt)
                } else {
                    Text("无法组装提示词（缺少任务模板）。")
                        .font(.system(size: 10))
                        .foregroundStyle(.orange)
                }
            }
            .padding(.top, 6)
        } label: {
            HStack {
                Text("提示词预览")
                    .font(.system(size: 11, weight: .medium))
                if let composed {
                    Text(composed.resolvedAssets.isEmpty ? "提示词已按当前任务拼装" : "\(composed.resolvedAssets.count) 个匹配资产")
                        .font(.system(size: 9, design: .monospaced))
                        .foregroundStyle(.secondary)
                }
            }
        }
    }

    private func previewBlock(_ title: String, _ text: String) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(title).font(.system(size: 9, weight: .semibold)).foregroundStyle(.secondary)
            ScrollView {
                Text(text.isEmpty ? "（空）" : text)
                    .font(.system(size: 10, design: .monospaced))
                    .textSelection(.enabled)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            .frame(height: 100)
            .padding(6)
            .background(UDaTheme.panel.opacity(0.5), in: RoundedRectangle(cornerRadius: 5))
        }
    }

    // MARK: - 结果

    private var resultsSection: some View {
        Group {
            if runner.items.isEmpty {
                VStack(spacing: 8) {
                    Image(systemName: "square.split.2x1")
                        .font(.system(size: 26))
                        .foregroundStyle(.tertiary)
                    Text("选择一个或多个模型，开始生成后这里会并排出稿。")
                        .font(.system(size: 11))
                        .foregroundStyle(.secondary)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(UDaTheme.paper)
            } else {
                ScrollView(.horizontal, showsIndicators: true) {
                    HStack(alignment: .top, spacing: 10) {
                        ForEach(runner.items) { item in
                            resultColumn(item)
                        }
                    }
                    .padding(12)
                }
                .background(UDaTheme.paper)
            }
        }
        .frame(minHeight: 260)
    }

    private func resultColumn(_ item: UDaGenerationRunner.Item) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 6) {
                Circle()
                    .fill(stateColor(item.state))
                    .frame(width: 7, height: 7)
                Text(item.name)
                    .font(.system(size: 11, weight: .semibold))
                    .lineLimit(1)
                Spacer()
                Text(item.providerName)
                    .font(.system(size: 9))
                    .foregroundStyle(.secondary)
            }
            .padding(10)

            Divider()

            ScrollView {
                Group {
                    switch item.state {
                    case .idle:
                        Text(item.text.isEmpty ? "已停止" : item.text)
                    case .running:
                        Text(item.text.isEmpty ? "正在生成…" : item.text)
                    case .done:
                        Text(item.text)
                    case .failed(let message):
                        VStack(alignment: .leading, spacing: 6) {
                            Text("生成失败").font(.system(size: 11, weight: .semibold)).foregroundStyle(.red)
                            Text(message).font(.system(size: 10)).foregroundStyle(.red.opacity(0.8))
                        }
                    }
                }
                .font(.system(size: 12))
                .textSelection(.enabled)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(10)
            }

            Divider()
            adoptButtons(item)
                .padding(8)
        }
        .frame(width: 330)
        .frame(maxHeight: .infinity)
        .background(UDaTheme.panel.opacity(0.28), in: RoundedRectangle(cornerRadius: 9))
        .overlay(
            RoundedRectangle(cornerRadius: 9)
                .strokeBorder(UDaTheme.hairline, lineWidth: 1)
        )
    }

    @ViewBuilder
    private func adoptButtons(_ item: UDaGenerationRunner.Item) -> some View {
        let disabled = item.state != .done || item.text.isEmpty || runner.isRunning
        switch context.target {
        case .newAsset:
            Button("创建为资产") { adopt(item, mode: .replace) }
                .buttonStyle(.borderedProminent)
                .tint(UDaTheme.accent)
                .disabled(disabled)
        case .asset:
            Button("覆盖资产") { adopt(item, mode: .replace) }
                .buttonStyle(.borderedProminent)
                .tint(UDaTheme.accent)
                .disabled(disabled)
        case .volumeOutline:
            Button("采用为卷大纲") { adopt(item, mode: .replace) }
                .buttonStyle(.borderedProminent)
                .tint(UDaTheme.accent)
                .disabled(disabled)
        case .partOutline:
            Button("采用为篇大纲") { adopt(item, mode: .replace) }
                .buttonStyle(.borderedProminent)
                .tint(UDaTheme.accent)
                .disabled(disabled)
        case .chapterOutline:
            Button("采用为章大纲") { adopt(item, mode: .replace) }
                .buttonStyle(.borderedProminent)
                .tint(UDaTheme.accent)
                .disabled(disabled)
        case .volumePartDirectory:
            HStack(spacing: 6) {
                Button("替换全卷篇目") { requestAdopt(item, mode: .replace) }
                    .buttonStyle(.borderedProminent)
                    .tint(UDaTheme.accent)
                Button("追加到本卷") { requestAdopt(item, mode: .append) }
                    .buttonStyle(.bordered)
            }
            .disabled(disabled)
        case .partCatalog:
            HStack(spacing: 6) {
                Button("替换本篇章节") { requestAdopt(item, mode: .replace) }
                    .buttonStyle(.borderedProminent)
                    .tint(UDaTheme.accent)
                Button("追加到本篇") { requestAdopt(item, mode: .append) }
                    .buttonStyle(.bordered)
            }
            .disabled(disabled)
        case .chapterContent:
            HStack(spacing: 6) {
                Button("替换正文") { adopt(item, mode: .replace) }
                    .buttonStyle(.borderedProminent)
                    .tint(UDaTheme.accent)
                Button("追加正文") { adopt(item, mode: .append) }
                    .buttonStyle(.bordered)
            }
            .disabled(disabled)
        }
    }

    private func stateColor(_ state: UDaGenerationRunner.State) -> Color {
        switch state {
        case .idle: return .secondary
        case .running: return .orange
        case .done: return .green
        case .failed: return .red
        }
    }

    // MARK: - 底部

    private var footer: some View {
        HStack(spacing: 10) {
            Text(footerNote)
                .font(.system(size: 10))
                .foregroundStyle(.secondary)
            Spacer()
            Button("关闭") {
                runner.cancel()
                dismiss()
            }
            if runner.isRunning {
                Button("停止") { runner.cancel() }
                    .buttonStyle(.bordered)
            } else {
                Button {
                    run()
                } label: {
                    Label("开始生成", systemImage: "sparkles")
                }
                .buttonStyle(.borderedProminent)
                .tint(UDaTheme.accent)
                .disabled(selectedModelIDs.isEmpty || composed == nil)
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 10)
        .background(UDaTheme.panel.opacity(0.55))
    }

    // MARK: - 逻辑

    private var hasVolume: Bool {
        context.target.volumeID != nil || context.target.partID != nil || context.target.chapterID != nil
    }

    private var hasPart: Bool {
        if context.target.partID != nil { return true }
        if let chapterID = context.target.chapterID, let document = app.document {
            return document.partContaining(chapterID: chapterID) != nil
        }
        return false
    }

    private var hasChapter: Bool {
        context.target.chapterID != nil
    }

    private var targetLabel: String {
        guard let document = app.document else { return "" }
        switch context.target {
        case .newAsset(let category):
            return "新建资产 · \(category)"
        case .asset(let id):
            return "资产：\(document.asset(with: id)?.title ?? "未知")"
        case .volumeOutline(let id):
            guard let volume = document.volume(with: id) else { return "卷大纲：未知" }
            return "卷大纲：\(app.numbering?.displayTitle(for: volume) ?? volume.title)"
        case .volumePartDirectory(let id):
            guard let volume = document.volume(with: id) else { return "篇目录：未知" }
            return "篇目录：\(app.numbering?.displayTitle(for: volume) ?? volume.title)"
        case .partOutline(let id):
            guard let part = document.part(with: id) else { return "篇大纲：未知" }
            return "篇大纲：\(app.numbering?.displayTitle(for: part) ?? part.title)"
        case .partCatalog(let id):
            guard let part = document.part(with: id) else { return "本篇章节目录：未知" }
            return "本篇章节目录：\(app.numbering?.displayTitle(for: part) ?? part.title)"
        case .chapterOutline(let id):
            guard let chapter = document.chapter(with: id) else { return "章大纲：未知" }
            return "章大纲：\(app.numbering?.displayTitle(for: chapter) ?? chapter.title)"
        case .chapterContent(let id):
            guard let chapter = document.chapter(with: id) else { return "正文：未知" }
            return "正文：\(app.numbering?.displayTitle(for: chapter) ?? chapter.title)"
        }
    }

    private var composed: UDaComposedPrompt? {
        app.composition(
            for: context,
            instruction: instruction,
            includeGlobal: includeGlobal,
            includeVolume: includeVolume,
            includePart: includePart,
            includeChapter: includeChapter
        )
    }

    private var resolutionText: String? {
        let resolution = app.resolvedModelID(
            templateKind: context.taskKind,
            chapterID: context.target.chapterID,
            volumeID: context.target.volumeID,
            partID: context.target.partID
        )
        guard let id = resolution.profileID else { return "路由：未设置" }
        return "路由：\(app.modelName(id))（\(resolution.source)）"
    }

    private func bootstrap() {
        guard !didBootstrap else { return }
        didBootstrap = true
        let resolution = app.resolvedModelID(
            templateKind: context.taskKind,
            chapterID: context.target.chapterID,
            volumeID: context.target.volumeID,
            partID: context.target.partID
        )
        if let id = resolution.profileID, app.settings.models.contains(where: { $0.id == id }) {
            selectedModelIDs = [id]
        } else if let fallback = app.settings.defaultModelID {
            selectedModelIDs = [fallback]
        }
    }

    private func run() {
        guard let composed else { return }
        let orderedIDs = app.settings.models
            .filter { selectedModelIDs.contains($0.id) }
            .map(\.id)
        runner.start(
            modelIDs: orderedIDs,
            settings: app.settings,
            systemPrompt: composed.systemPrompt,
            userPrompt: composed.userPrompt
        )
    }

    private func requestAdopt(_ item: UDaGenerationRunner.Item, mode: UDaAdoptMode) {
        guard mode == .replace else {
            adopt(item, mode: mode)
            return
        }
        switch context.target {
        case .volumePartDirectory:
            pendingReplaceMessage = "这会删除该卷现有的全部篇及其章节，且不可撤销。确定替换吗？"
        case .partCatalog:
            pendingReplaceMessage = "这会删除本篇现有的全部章节，且不可撤销。确定替换吗？"
        default:
            adopt(item, mode: mode)
            return
        }
        pendingReplaceItem = item
        showingReplaceConfirm = true
    }

    private func adopt(_ item: UDaGenerationRunner.Item, mode: UDaAdoptMode) {
        app.adoptGeneration(text: item.text, context: context, mode: mode)
        if app.errorMessage == nil {
            dismiss()
        }
    }
}
