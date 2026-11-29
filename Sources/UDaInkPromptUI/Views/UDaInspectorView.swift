import SwiftUI
import UDaInkPromptCore

private struct UDaRefRow: Identifiable {
    let ref: String
    let asset: UDaAsset?
    var id: String { ref }
}

public struct UDaInspectorView: View {
    @EnvironmentObject private var app: UDaAppState
    @State private var expandedPromptLayer: UDaTab.Kind?

    public init() {}

    public var body: some View {
        VStack(spacing: 0) {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    modelSection
                    promptLayerSection
                    referenceSection
                    generationSection
                    if let url = app.document?.url {
                        Divider()
                        VStack(alignment: .leading, spacing: 3) {
                            UDaSectionTitle("项目位置")
                            Text(url.path)
                                .font(.system(size: 9, design: .monospaced))
                                .foregroundStyle(.secondary)
                                .textSelection(.enabled)
                                .lineLimit(3)
                                .truncationMode(.middle)
                        }
                    }
                }
                .padding(14)
            }
        }
        .background(UDaTheme.panel.opacity(0.35))
    }

    // MARK: - 模型

    @ViewBuilder
    private var modelSection: some View {
        if let tab = app.currentTab, let document = app.document {
            VStack(alignment: .leading, spacing: 7) {
                UDaSectionTitle("模型路由")
                switch tab.kind {
                case .chapter(let id):
                    if let chapter = document.chapter(with: id) {
                        UDaModelPicker(
                            selection: Binding(
                                get: { chapter.modelProfileID },
                                set: { app.setChapterModel(id, profileID: $0) }
                            ),
                            followLabel: "跟随篇 / 卷 / 项目 / 应用默认"
                        )
                        let resolution = app.resolvedModelID(templateKind: .prose, chapterID: id, volumeID: nil)
                        routeText(resolution)
                    }
                case .part(let id):
                    if let part = document.part(with: id),
                       let volume = document.volumeContaining(partID: id) {
                        UDaModelPicker(
                            selection: Binding(
                                get: { part.modelProfileID },
                                set: { app.setPartModel(id, profileID: $0) }
                            ),
                            followLabel: "跟随卷 / 项目 / 应用默认"
                        )
                        let resolution = app.resolvedModelID(
                            templateKind: .partOutline,
                            chapterID: nil,
                            volumeID: volume.id,
                            partID: id
                        )
                        routeText(resolution)
                    }
                case .volume(let id):
                    if let volume = document.volume(with: id) {
                        UDaModelPicker(
                            selection: Binding(
                                get: { volume.modelProfileID },
                                set: { app.setVolumeModel(id, profileID: $0) }
                            ),
                            followLabel: "跟随项目 / 应用默认"
                        )
                        let resolution = app.resolvedModelID(templateKind: .volumeOutline, chapterID: nil, volumeID: id)
                        routeText(resolution)
                    }
                case .project:
                    UDaModelPicker(
                        selection: Binding(
                            get: { document.project.defaultModelProfileID },
                            set: { app.setProjectDefaultModel($0) }
                        ),
                        followLabel: "跟随应用默认"
                    )
                    Text("应用默认：\(app.modelName(app.settings.defaultModelID))")
                        .font(.system(size: 9))
                        .foregroundStyle(.secondary)
                case .asset(let id):
                    if let asset = document.asset(with: id), asset.kind == .character {
                        UDaModelPicker(
                            selection: Binding(
                                get: { asset.character?.modelProfileID },
                                set: { app.setCharacterModel(id, profileID: $0) }
                            ),
                            followLabel: "跟随应用默认"
                        )
                        Text("该角色在演绎室里默认使用此模型。")
                            .font(.system(size: 9))
                            .foregroundStyle(.secondary)
                    } else {
                        Text("设定资产不会单独调用模型；它整块注入到引用它的生成任务中。")
                            .font(.system(size: 10))
                            .foregroundStyle(.secondary)
                    }
                case .session(let id):
                    if let session = document.session(with: id) {
                        UDaModelPicker(
                            selection: Binding(
                                get: { session.directorProfileID },
                                set: { app.setSessionDirector(id, profileID: $0) }
                            ),
                            followLabel: "跟随应用默认"
                        )
                        Text("总控导演专用模型；角色模型在角色卡上设置。")
                            .font(.system(size: 9))
                            .foregroundStyle(.secondary)
                    }
                case .taskTemplates:
                    Text("每个任务模板可在模板卡片上单独指定模型；未指定时按章 → 篇 → 卷 → 项目 → 应用默认回退。")
                        .font(.system(size: 10))
                        .foregroundStyle(.secondary)
                }
            }
        }
    }

    private func routeText(_ resolution: UDaModelResolver.Resolution) -> some View {
        Text("当前生效：\(app.modelName(resolution.profileID))（来源：\(resolution.source)）")
            .font(.system(size: 9))
            .foregroundStyle(.secondary)
    }

    // MARK: - 提示词层

    private struct PromptLayerEntry: Identifiable {
        let kind: UDaTab.Kind
        let title: String
        let text: String
        let isCurrent: Bool

        var id: UDaTab.Kind { kind }
    }

    @ViewBuilder
    private var promptLayerSection: some View {
        let layers = promptLayers
        if !layers.isEmpty {
            VStack(alignment: .leading, spacing: 6) {
                HStack {
                    UDaSectionTitle("提示词层")
                    Spacer()
                    Text("点开就地编辑")
                        .font(.system(size: 8))
                        .foregroundStyle(.tertiary)
                }
                ForEach(layers) { layer in
                    promptLayerRow(layer)
                }
            }
            .onAppear {
                expandedPromptLayer = defaultPromptLayer
            }
            .onChange(of: app.currentTab?.kind) { _, kind in
                switch kind {
                case .volume, .part, .chapter:
                    expandedPromptLayer = kind
                default:
                    expandedPromptLayer = nil
                }
            }
        }
    }

    private var defaultPromptLayer: UDaTab.Kind? {
        switch app.currentTab?.kind {
        case .volume, .part, .chapter:
            return app.currentTab?.kind
        default:
            return nil
        }
    }

    private var promptLayers: [PromptLayerEntry] {
        guard let tab = app.currentTab, let document = app.document else { return [] }
        switch tab.kind {
        case .chapter(let id):
            guard let chapter = document.chapter(with: id),
                  let volume = document.volumeContaining(chapterID: id) else { return [] }
            var layers: [PromptLayerEntry] = [
                PromptLayerEntry(
                    kind: .project,
                    title: "全局",
                    text: document.project.globalPrompt,
                    isCurrent: false
                ),
                PromptLayerEntry(
                    kind: .volume(volume.id),
                    title: "卷",
                    text: volume.prompt,
                    isCurrent: false
                )
            ]
            if let part = document.partContaining(chapterID: id) {
                layers.append(PromptLayerEntry(
                    kind: .part(part.id),
                    title: "篇",
                    text: part.prompt,
                    isCurrent: false
                ))
            }
            layers.append(PromptLayerEntry(
                kind: .chapter(id),
                title: "本章",
                text: chapter.prompt,
                isCurrent: true
            ))
            return layers
        case .part(let id):
            guard let part = document.part(with: id),
                  let volume = document.volumeContaining(partID: id) else { return [] }
            return [
                PromptLayerEntry(
                    kind: .project,
                    title: "全局",
                    text: document.project.globalPrompt,
                    isCurrent: false
                ),
                PromptLayerEntry(
                    kind: .volume(volume.id),
                    title: "卷",
                    text: volume.prompt,
                    isCurrent: false
                ),
                PromptLayerEntry(
                    kind: .part(id),
                    title: "本篇",
                    text: part.prompt,
                    isCurrent: true
                )
            ]
        case .volume(let id):
            guard let volume = document.volume(with: id) else { return [] }
            return [
                PromptLayerEntry(
                    kind: .project,
                    title: "全局",
                    text: document.project.globalPrompt,
                    isCurrent: false
                ),
                PromptLayerEntry(
                    kind: .volume(id),
                    title: "本卷",
                    text: volume.prompt,
                    isCurrent: true
                )
            ]
        default:
            return []
        }
    }

    private func promptLayerRow(_ layer: PromptLayerEntry) -> some View {
        let expanded = expandedPromptLayer == layer.kind
        return VStack(alignment: .leading, spacing: 0) {
            Button {
                withAnimation(.easeInOut(duration: 0.16)) {
                    expandedPromptLayer = expanded ? nil : layer.kind
                }
            } label: {
                HStack(spacing: 6) {
                    Image(systemName: expanded ? "chevron.down" : "chevron.right")
                        .font(.system(size: 8, weight: .semibold))
                        .foregroundStyle(.secondary)
                        .frame(width: 10)
                    Image(systemName: "text.alignleft")
                        .font(.system(size: 9))
                        .foregroundStyle(.secondary)
                    Text(layer.title)
                        .font(.system(size: 10, weight: .medium))
                        .lineLimit(1)
                    if layer.isCurrent {
                        Text("当前")
                            .font(.system(size: 8, weight: .medium))
                            .foregroundStyle(UDaTheme.accent)
                            .padding(.horizontal, 5)
                            .padding(.vertical, 1)
                            .background(UDaTheme.accentSoft, in: Capsule())
                    }
                    Spacer()
                    Text("\(layer.text.count) 字")
                        .font(.system(size: 9, design: .monospaced))
                        .foregroundStyle(.secondary)
                }
                .padding(.vertical, 5)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)

            if expanded {
                VStack(alignment: .leading, spacing: 6) {
                    UDaTextEditor(text: promptBinding(for: layer.kind), fontSize: 12)
                        .frame(height: 170)
                        .background(UDaTheme.paper)
                        .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
                        .overlay(alignment: .topLeading) {
                            if layer.text.isEmpty {
                                Text("写这一层的提示词…")
                                    .font(.system(size: 11))
                                    .foregroundStyle(.tertiary)
                                    .padding(.top, 18)
                                    .padding(.leading, 18)
                                    .allowsHitTesting(false)
                            }
                        }
                        .overlay {
                            RoundedRectangle(cornerRadius: 6, style: .continuous)
                                .stroke(UDaTheme.hairline, lineWidth: 1)
                        }

                    HStack(spacing: 8) {
                        UDaAssetInsertMenu(label: "插入引用")
                            .font(.system(size: 9))
                        Spacer()
                        Text("\(layer.text.filter { !$0.isWhitespace }.count) 字")
                            .font(.system(size: 8, design: .monospaced))
                            .foregroundStyle(.secondary)
                    }

                    Text(promptVariableHint(for: layer.kind))
                        .font(.system(size: 8))
                        .foregroundStyle(.tertiary)
                        .lineLimit(2)
                        .truncationMode(.tail)
                        .help(promptVariableHint(for: layer.kind))
                }
                .padding(.leading, 16)
                .padding(.bottom, 5)
                .transition(.opacity.combined(with: .move(edge: .top)))
            }
        }
        .padding(.vertical, 1)
    }

    private func promptBinding(for kind: UDaTab.Kind) -> Binding<String> {
        switch kind {
        case .project:
            return app.projectBinding(\.globalPrompt)
        case .volume(let id):
            return app.volumeBinding(id, \.prompt)
        case .part(let id):
            return app.partBinding(id, \.prompt)
        case .chapter(let id):
            return app.chapterBinding(id, \.prompt)
        default:
            return .constant("")
        }
    }

    private func promptVariableHint(for kind: UDaTab.Kind) -> String {
        switch kind {
        case .project:
            return "变量：{{book.title}} {{book.author}} {{book.genre}} {{user.input}}；资产：{{asset:标题}}"
        case .volume:
            return "变量：{{book.title}} {{volume.index}} {{volume.displayTitle}} {{volume.outline}}；资产：{{asset:标题}}"
        case .part:
            return "变量：{{book.title}} {{volume.displayTitle}} {{part.index}} {{part.displayTitle}} {{volume.outline}} {{part.outline}}；资产：{{asset:标题}}"
        case .chapter:
            return "变量：{{book.title}} {{volume.displayTitle}} {{part.displayTitle}} {{chapter.index}} {{chapter.displayTitle}} {{volume.outline}} {{part.outline}} {{chapter.outline}} {{chapter.content}} {{previous.chapter.tail}} {{user.input}}；资产：{{asset:标题}}"
        default:
            return ""
        }
    }

    // MARK: - 引用

    @ViewBuilder
    private var referenceSection: some View {
        let rows = referenceRows
        if !rows.isEmpty || canReference {
            VStack(alignment: .leading, spacing: 6) {
                HStack {
                    UDaSectionTitle("资产引用")
                    Spacer()
                    Text("\(rows.count) 处")
                        .font(.system(size: 9, design: .monospaced))
                        .foregroundStyle(.secondary)
                }
                if rows.isEmpty {
                    Text("当前内容里还没有 {{asset:…}} 引用。")
                        .font(.system(size: 9))
                        .foregroundStyle(.secondary)
                } else {
                    ForEach(rows) { row in
                        HStack(spacing: 5) {
                            Image(systemName: row.asset == nil ? "exclamationmark.triangle.fill" : "link")
                                .font(.system(size: 9))
                                .foregroundStyle(row.asset == nil ? .orange : UDaTheme.accent)
                            if let asset = row.asset {
                                Button {
                                    app.openTab(.asset(asset.id))
                                } label: {
                                    Text("\(asset.title)")
                                        .font(.system(size: 10))
                                        .lineLimit(1)
                                }
                                .buttonStyle(.plain)
                                UDaTag(asset.category.isEmpty ? "未分类" : asset.category)
                            } else {
                                Text("缺失：\(row.ref)")
                                    .font(.system(size: 10))
                                    .foregroundStyle(.orange)
                            }
                            Spacer()
                        }
                    }
                }
                if canReference {
                    UDaAssetInsertMenu(label: "在当前编辑器插入引用")
                }
            }
        }
    }

    private var canReference: Bool {
        guard let tab = app.currentTab else { return false }
        switch tab.kind {
        case .chapter, .part, .volume, .project, .asset, .session: return true
        case .taskTemplates: return false
        }
    }

    private var referenceRows: [UDaRefRow] {
        guard let tab = app.currentTab, let document = app.document else { return [] }
        var texts: [String] = []
        switch tab.kind {
        case .chapter(let id):
            if let chapter = document.chapter(with: id) {
                texts = [chapter.summary, chapter.outline, chapter.prompt, chapter.content]
            }
        case .part(let id):
            if let part = document.part(with: id) {
                texts = [part.summary, part.outline, part.prompt]
            }
        case .volume(let id):
            if let volume = document.volume(with: id) {
                texts = [volume.outline, volume.prompt]
            }
        case .project:
            texts = [document.project.globalPrompt]
        case .asset(let id):
            if let asset = document.asset(with: id) { texts = [asset.content] }
        case .session(let id):
            if let session = document.session(with: id) { texts = [session.scene] }
        case .taskTemplates:
            texts = document.project.taskTemplates.map(\.prompt)
        }
        var seen = Set<String>()
        var rows: [UDaRefRow] = []
        for text in texts {
            for ref in UDaPromptComposer.extractAssetReferences(from: text) where !seen.contains(ref) {
                seen.insert(ref)
                rows.append(UDaRefRow(ref: ref, asset: UDaPromptComposer.resolveAsset(reference: ref, assets: document.assets)))
            }
        }
        return rows
    }

    // MARK: - 生成

    private var showsGenerationSection: Bool {
        switch app.currentTab?.kind {
        case .chapter, .volume, .part:
            return false
        default:
            return true
        }
    }

    @ViewBuilder
    private var generationSection: some View {
        if showsGenerationSection, let tab = app.currentTab, let document = app.document {
            VStack(alignment: .leading, spacing: 7) {
                UDaSectionTitle("AI 生成")
                switch tab.kind {
                case .chapter, .volume, .part:
                    EmptyView()
                case .project:
                    Button {
                        app.presentGeneration(
                            task: .assetDraft,
                            target: .newAsset(category: "AI 初稿"),
                            suggestedTitle: "世界观设定",
                            presetInstruction: "请生成一段完整的世界观总设定：时代背景、修炼体系、主要势力、禁忌与常用术语。"
                        )
                    } label: {
                        Label("生成世界观资产", systemImage: "sparkles")
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(UDaTheme.accent)
                    Button {
                        app.addAsset()
                    } label: {
                        Label("手动新建资产", systemImage: "plus")
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.bordered)
                case .asset(let id):
                    if let asset = document.asset(with: id) {
                        if asset.isFrozen {
                            Text("资产已固化，解锁后才能让 AI 重写。")
                                .font(.system(size: 10))
                                .foregroundStyle(.orange)
                        } else {
                            Button {
                                app.presentGeneration(
                                    task: .assetDraft,
                                    target: .asset(id),
                                    suggestedTitle: asset.title,
                                    presetInstruction: "在保留核心设定的前提下，把这条资产重写得更清晰、具体、可执行。\n当前内容：\n\(asset.content)"
                                )
                            } label: {
                                Label("AI 重写这条资产", systemImage: "sparkles")
                                    .frame(maxWidth: .infinity)
                            }
                            .buttonStyle(.borderedProminent)
                            .tint(UDaTheme.accent)
                        }
                    }
                case .session(let id):
                    if let session = document.session(with: id) {
                        Text("演绎室的下一步：\(app.nextRoleplaySpeakerName(sessionID: id))")
                            .font(.system(size: 10))
                            .foregroundStyle(.secondary)
                        Text("模型：导演走总控模型，角色走角色卡绑定的模型。")
                            .font(.system(size: 9))
                            .foregroundStyle(.tertiary)
                        if session.characterAssetIDs.isEmpty {
                            Text("先在编辑区添加至少一个角色。")
                                .font(.system(size: 9))
                                .foregroundStyle(.orange)
                        }
                    }
                case .taskTemplates:
                    Text("模板只是提示词骨架，真正的生成在章、卷、资产各自的编辑区发起，可选择多模型并行。")
                        .font(.system(size: 9))
                        .foregroundStyle(.secondary)
                }
            }
        }
    }
}
