import SwiftUI
import UDaInkPromptCore

public struct UDaEditorAreaView: View {
    @EnvironmentObject private var app: UDaAppState

    public init() {}

    public var body: some View {
        VStack(spacing: 0) {
            tabStrip
            Divider()
            content
        }
        .background(UDaTheme.paper)
    }

    private var tabStrip: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 6) {
                ForEach(app.openTabs) { tab in
                    tabChip(tab)
                }
                if app.openTabs.isEmpty {
                    Text("左侧选择卷、章、资产或演绎室")
                        .font(.system(size: 11))
                        .foregroundStyle(.secondary)
                        .padding(.vertical, 8)
                }
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 6)
        }
        .background(UDaTheme.panel.opacity(0.45))
    }

    private func tabChip(_ tab: UDaTab) -> some View {
        let selected = app.selectedTabID == tab.id
        return HStack(spacing: 5) {
            Text(kindLabel(tab.kind))
                .font(.system(size: 9, weight: .medium))
                .foregroundStyle(selected ? UDaTheme.accent : .secondary)
                .padding(.horizontal, 4)
                .padding(.vertical, 1)
                .background((selected ? UDaTheme.accent : Color.secondary).opacity(0.12), in: Capsule())

            Text(app.title(for: tab.kind))
                .font(.system(size: 11, weight: selected ? .semibold : .regular))
                .lineLimit(1)
                .frame(maxWidth: 190, alignment: .leading)

            Button {
                app.closeTab(tab.id)
            } label: {
                Image(systemName: "xmark")
                    .font(.system(size: 8, weight: .bold))
                    .foregroundStyle(.secondary)
            }
            .buttonStyle(.plain)
            .help("关闭标签")
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 4)
        .background(
            RoundedRectangle(cornerRadius: 6)
                .fill(selected ? UDaTheme.accentSoft : Color.clear)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 6)
                .strokeBorder(selected ? UDaTheme.accent.opacity(0.25) : Color.clear, lineWidth: 1)
        )
        .contentShape(Rectangle())
        .onTapGesture { app.selectedTabID = tab.id }
    }

    private func kindLabel(_ kind: UDaTab.Kind) -> String {
        switch kind {
        case .project: return "项目"
        case .taskTemplates: return "模板"
        case .volume: return "卷"
        case .part: return "篇"
        case .chapter: return "章"
        case .asset: return "资产"
        case .session: return "演绎"
        }
    }

    @ViewBuilder
    private var content: some View {
        if let tab = app.currentTab {
            switch tab.kind {
            case .project:
                UDaProjectOverviewView()
            case .taskTemplates:
                UDaTaskTemplatesView()
            case .chapter(let id):
                UDaChapterEditorView(chapterID: id)
                    .id(id)
            case .volume(let id):
                UDaVolumeEditorView(volumeID: id)
                    .id(id)
            case .part(let id):
                UDaPartEditorView(partID: id)
                    .id(id)
            case .asset(let id):
                UDaAssetEditorView(assetID: id)
                    .id(id)
            case .session(let id):
                UDaAgentRoomView(sessionID: id)
                    .id(id)
            }
        } else {
            ContentUnavailableView {
                Label("没有打开的标签", systemImage: "sidebar.left")
            } description: {
                Text("从左侧项目树打开一本书的卷、篇、章、资产或演绎室。")
            }
        }
    }
}

// MARK: - 插入资产引用

public struct UDaAssetInsertMenu: View {
    @EnvironmentObject private var app: UDaAppState
    private var label: String

    public init(label: String = "插入资产引用") {
        self.label = label
    }

    public var body: some View {
        Menu {
            let assets = app.document?.assets ?? []
            if assets.isEmpty {
                Text("资产库为空")
            } else {
                ForEach(assets) { asset in
                    Button("\(asset.title)（\(asset.category)）") {
                        UDaEditorBridge.insertAtCursor("{{asset:\(asset.title)}}")
                    }
                }
            }
        } label: {
            Label(label, systemImage: "text.insert")
        }
        .menuStyle(.borderlessButton)
        .fixedSize()
    }
}

// MARK: - 分栏与目录组件

private struct UDaSplitPane<Top: View, Bottom: View>: View {
    @Binding var ratio: Double
    private let topContent: Top
    private let bottomContent: Bottom
    @State private var dragStartRatio: Double?

    init(
        ratio: Binding<Double>,
        @ViewBuilder top: () -> Top,
        @ViewBuilder bottom: () -> Bottom
    ) {
        self._ratio = ratio
        self.topContent = top()
        self.bottomContent = bottom()
    }

    var body: some View {
        GeometryReader { geometry in
            let dividerHeight: CGFloat = 10
            let availableHeight = max(1, geometry.size.height - dividerHeight)
            let minRatio = min(0.45, Double(90 / availableHeight))
            let maxRatio = 1.0 - minRatio
            let effectiveRatio = min(max(ratio, minRatio), maxRatio)

            VStack(spacing: 0) {
                topContent
                    .frame(height: availableHeight * CGFloat(effectiveRatio))
                divider(
                    availableHeight: availableHeight,
                    minRatio: minRatio,
                    maxRatio: maxRatio,
                    currentRatio: effectiveRatio
                )
                bottomContent
                    .frame(maxHeight: .infinity)
            }
        }
    }

    private func divider(
        availableHeight: CGFloat,
        minRatio: Double,
        maxRatio: Double,
        currentRatio: Double
    ) -> some View {
        ZStack {
            Rectangle()
                .fill(UDaTheme.hairline)
                .frame(height: 1)
            Capsule()
                .fill(Color.secondary.opacity(0.42))
                .frame(width: 52, height: 6)
                .overlay(
                    Capsule().strokeBorder(UDaTheme.hairline, lineWidth: 1)
                )
        }
        .frame(height: 10)
        .contentShape(Rectangle())
        .gesture(
            DragGesture(minimumDistance: 1)
                .onChanged { value in
                    if dragStartRatio == nil {
                        dragStartRatio = currentRatio
                    }
                    let base = dragStartRatio ?? currentRatio
                    let delta = Double(value.translation.height) / Double(availableHeight)
                    ratio = min(max(base + delta, minRatio), maxRatio)
                }
                .onEnded { _ in
                    dragStartRatio = nil
                }
        )
    }
}

private struct UDaPaneHeader<Actions: View>: View {
    private let title: String
    private let detail: String?
    private let actions: Actions

    init(
        _ title: String,
        detail: String? = nil,
        @ViewBuilder actions: () -> Actions
    ) {
        self.title = title
        self.detail = detail
        self.actions = actions()
    }

    var body: some View {
        HStack(spacing: 8) {
            Text(title)
                .font(.system(size: 11, weight: .semibold))
            if let detail {
                Text(detail)
                    .font(.system(size: 9, design: .monospaced))
                    .foregroundStyle(.secondary)
            }
            Spacer(minLength: 8)
            actions
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 7)
        .background(UDaTheme.panel.opacity(0.35))
    }
}

private struct UDaTextPane: View {
    let title: String
    @Binding var text: String
    let placeholder: String
    let fontSize: CGFloat
    let generateTitle: String
    let generateAction: () -> Void

    private var characterCount: Int {
        text.filter { !$0.isWhitespace }.count
    }

    var body: some View {
        VStack(spacing: 0) {
            UDaPaneHeader(title, detail: "\(characterCount) 字") {
                UDaAssetInsertMenu(label: "插入引用")
                    .font(.system(size: 9))
                Button(action: generateAction) {
                    Label(generateTitle, systemImage: "sparkles")
                        .font(.system(size: 10))
                }
                .buttonStyle(.bordered)
                .controlSize(.small)
            }
            Divider()
            ZStack(alignment: .topLeading) {
                UDaTextEditor(text: $text, fontSize: fontSize)
                if text.isEmpty {
                    Text(placeholder)
                        .font(.system(size: 11))
                        .foregroundStyle(.tertiary)
                        .padding(.top, 18)
                        .padding(.leading, 18)
                        .allowsHitTesting(false)
                }
            }
        }
    }
}

private struct UDaCatalogRow: View {
    let number: String
    @Binding var title: String
    @Binding var summary: String
    let titlePlaceholder: String
    let summaryPlaceholder: String
    let open: () -> Void

    var body: some View {
        HStack(alignment: .center, spacing: 12) {
            Button(action: open) {
                Text(number.isEmpty ? "—" : number)
                    .font(.system(size: 10, weight: .medium, design: .monospaced))
                    .foregroundStyle(.secondary)
                    .frame(width: 44, alignment: .leading)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .help("打开")

            TextField(titlePlaceholder, text: $title)
                .textFieldStyle(.plain)
                .font(.system(size: 12, weight: .medium))
                .lineLimit(1)
                .frame(width: 160, alignment: .leading)

            TextField(summaryPlaceholder, text: $summary)
                .textFieldStyle(.plain)
                .font(.system(size: 10))
                .foregroundStyle(.secondary)
                .lineLimit(1)
                .frame(maxWidth: .infinity, alignment: .leading)

            Button(action: open) {
                Image(systemName: "arrow.up.right.square")
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)
            }
            .buttonStyle(.plain)
            .help("打开")
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 7)
        .overlay(alignment: .bottom) {
            Divider()
                .padding(.leading, 70)
        }
    }
}

private struct UDaCatalogPane<Content: View>: View {
    private let title: String
    private let countText: String
    private let generateTitle: String
    private let generateAction: () -> Void
    private let content: Content

    init(
        title: String,
        countText: String,
        generateTitle: String,
        generateAction: @escaping () -> Void,
        @ViewBuilder content: () -> Content
    ) {
        self.title = title
        self.countText = countText
        self.generateTitle = generateTitle
        self.generateAction = generateAction
        self.content = content()
    }

    var body: some View {
        VStack(spacing: 0) {
            UDaPaneHeader(title, detail: countText) {
                Button(action: generateAction) {
                    Label(generateTitle, systemImage: "list.number")
                        .font(.system(size: 10))
                }
                .buttonStyle(.bordered)
                .controlSize(.small)
            }
            Divider()
            ScrollView {
                LazyVStack(spacing: 0) {
                    content
                }
            }
            .background(UDaTheme.paper)
        }
    }
}

private struct UDaCatalogEmptyView: View {
    let text: String

    var body: some View {
        Text(text)
            .font(.system(size: 10))
            .foregroundStyle(.secondary)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(16)
    }
}

// MARK: - 章节编辑器

public struct UDaChapterEditorView: View {
    @EnvironmentObject private var app: UDaAppState
    @AppStorage("uda.editor.chapterSplitRatio") private var splitRatio: Double = 0.4
    private let chapterID: UUID

    public init(chapterID: UUID) {
        self.chapterID = chapterID
    }

    public var body: some View {
        if let chapter = app.document?.chapter(with: chapterID) {
            VStack(spacing: 0) {
                header(chapter)
                Divider()
                UDaSplitPane(ratio: $splitRatio) {
                    outlinePane(chapter)
                } bottom: {
                    contentPane(chapter)
                }
            }
        } else {
            ContentUnavailableView("章节已不存在", systemImage: "doc.questionmark")
        }
    }

    private func outlinePane(_ chapter: UDaChapter) -> some View {
        UDaTextPane(
            title: "章大纲",
            text: app.chapterBinding(chapterID, \.outline),
            placeholder: "写本章大纲…",
            fontSize: 14,
            generateTitle: "生成章大纲"
        ) {
            app.presentGeneration(
                task: .chapterOutline,
                target: .chapterOutline(chapterID),
                suggestedTitle: app.numbering?.displayTitle(for: chapter) ?? chapter.title
            )
        }
    }

    private func contentPane(_ chapter: UDaChapter) -> some View {
        UDaTextPane(
            title: "正文",
            text: app.chapterBinding(chapterID, \.content),
            placeholder: "开始写正文…",
            fontSize: 16,
            generateTitle: "生成正文"
        ) {
            app.presentGeneration(
                task: .prose,
                target: .chapterContent(chapterID),
                suggestedTitle: app.numbering?.displayTitle(for: chapter) ?? chapter.title
            )
        }
    }

    private func header(_ chapter: UDaChapter) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            if let number = app.numbering?.numberLabel(for: chapter) {
                Text(number)
                    .font(.system(size: 24, weight: .semibold, design: .serif))
            }
            TextField("章节标题", text: app.chapterBinding(chapterID, \.title))
                .textFieldStyle(.plain)
                .font(.system(size: 24, weight: .semibold, design: .serif))
            Spacer()
            if chapter.status == .done {
                UDaTag("已完成", tint: .green)
            }
            Picker("", selection: app.chapterStatusBinding(chapterID)) {
                ForEach(UDaChapterStatus.allCases, id: \.self) { status in
                    Text(status.displayName).tag(status)
                }
            }
            .labelsHidden()
            .frame(width: 92)
            .controlSize(.small)
            Toggle("计入序号", isOn: Binding(
                get: { chapter.isNumbered },
                set: { app.setChapterNumbered(chapterID, $0) }
            ))
            .toggleStyle(.checkbox)
            .font(.system(size: 9))
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 12)
        .background(UDaTheme.paper)
    }
}

// MARK: - 卷编辑器

public struct UDaVolumeEditorView: View {
    @EnvironmentObject private var app: UDaAppState
    @AppStorage("uda.editor.volumeSplitRatio") private var splitRatio: Double = 0.4
    private let volumeID: UUID

    public init(volumeID: UUID) {
        self.volumeID = volumeID
    }

    public var body: some View {
        if let volume = app.document?.volume(with: volumeID) {
            VStack(spacing: 0) {
                header(volume)
                Divider()
                UDaSplitPane(ratio: $splitRatio) {
                    outlinePane(volume)
                } bottom: {
                    partCatalogPane(volume)
                }
            }
        } else {
            ContentUnavailableView("卷已不存在", systemImage: "square.stack.3d.up.slash")
        }
    }

    private func outlinePane(_ volume: UDaVolume) -> some View {
        UDaTextPane(
            title: "卷大纲",
            text: app.volumeBinding(volumeID, \.outline),
            placeholder: "写卷大纲…",
            fontSize: 14,
            generateTitle: "生成卷大纲"
        ) {
            app.presentGeneration(
                task: .volumeOutline,
                target: .volumeOutline(volumeID),
                suggestedTitle: app.numbering?.displayTitle(for: volume) ?? volume.title
            )
        }
    }

    private func partCatalogPane(_ volume: UDaVolume) -> some View {
        UDaCatalogPane(
            title: "篇目录",
            countText: "\(volume.parts.count) 篇",
            generateTitle: "生成篇目录",
            generateAction: {
                app.presentGeneration(
                    task: .partDirectory,
                    target: .volumePartDirectory(volumeID),
                    suggestedTitle: app.numbering?.displayTitle(for: volume) ?? volume.title
                )
            }
        ) {
            if volume.parts.isEmpty {
                UDaCatalogEmptyView(text: "还没有篇。点右上角“生成篇目录”，或用左侧加号新建。")
            } else {
                ForEach(volume.parts) { part in
                    UDaCatalogRow(
                        number: app.numbering?.numberLabel(for: part) ?? "",
                        title: app.partBinding(part.id, \.title),
                        summary: app.partBinding(part.id, \.summary),
                        titlePlaceholder: "篇名",
                        summaryPlaceholder: "写一句话篇简介…",
                        open: { app.openTab(.part(part.id)) }
                    )
                }
            }
        }
    }

    private func header(_ volume: UDaVolume) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            if let number = app.numbering?.numberLabel(for: volume) {
                Text(number)
                    .font(.system(size: 24, weight: .semibold, design: .serif))
            }
            TextField("卷标题", text: app.volumeBinding(volumeID, \.title))
                .textFieldStyle(.plain)
                .font(.system(size: 24, weight: .semibold, design: .serif))
            Spacer()
            Text("\(volume.parts.count) 篇 · \(volume.allChapters.count) 章")
                .font(.system(size: 10, design: .monospaced))
                .foregroundStyle(.secondary)
            Toggle("计入序号", isOn: Binding(
                get: { volume.isNumbered },
                set: { app.setVolumeNumbered(volumeID, $0) }
            ))
            .toggleStyle(.checkbox)
            .font(.system(size: 9))
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 12)
        .background(UDaTheme.paper)
    }
}

// MARK: - 篇编辑器

public struct UDaPartEditorView: View {
    @EnvironmentObject private var app: UDaAppState
    @AppStorage("uda.editor.partSplitRatio") private var splitRatio: Double = 0.4
    private let partID: UUID

    public init(partID: UUID) {
        self.partID = partID
    }

    public var body: some View {
        if let part = app.document?.part(with: partID) {
            VStack(spacing: 0) {
                header(part)
                Divider()
                UDaSplitPane(ratio: $splitRatio) {
                    outlinePane(part)
                } bottom: {
                    chapterCatalogPane(part)
                }
            }
        } else {
            ContentUnavailableView("篇已不存在", systemImage: "bookmark.slash")
        }
    }

    private func outlinePane(_ part: UDaPart) -> some View {
        UDaTextPane(
            title: "篇大纲",
            text: app.partBinding(partID, \.outline),
            placeholder: "写篇大纲…",
            fontSize: 14,
            generateTitle: "生成篇大纲"
        ) {
            app.presentGeneration(
                task: .partOutline,
                target: .partOutline(partID),
                suggestedTitle: app.numbering?.displayTitle(for: part) ?? part.title
            )
        }
    }

    private func chapterCatalogPane(_ part: UDaPart) -> some View {
        UDaCatalogPane(
            title: "章目录",
            countText: "\(part.chapters.count) 章",
            generateTitle: "生成本篇章节目录",
            generateAction: {
                app.presentGeneration(
                    task: .chapterCatalog,
                    target: .partCatalog(partID),
                    suggestedTitle: app.numbering?.displayTitle(for: part) ?? part.title
                )
            }
        ) {
            if part.chapters.isEmpty {
                UDaCatalogEmptyView(text: "还没有章节。点右上角“生成本篇章节目录”，或用左侧加号新建。")
            } else {
                ForEach(part.chapters) { chapter in
                    UDaCatalogRow(
                        number: app.numbering?.numberLabel(for: chapter) ?? "",
                        title: app.chapterBinding(chapter.id, \.title),
                        summary: app.chapterBinding(chapter.id, \.summary),
                        titlePlaceholder: "章名",
                        summaryPlaceholder: "写一句话章简介…",
                        open: { app.openTab(.chapter(chapter.id)) }
                    )
                }
            }
        }
    }

    private func header(_ part: UDaPart) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            if let number = app.numbering?.numberLabel(for: part) {
                Text(number)
                    .font(.system(size: 24, weight: .semibold, design: .serif))
            }
            TextField("篇标题", text: app.partBinding(partID, \.title))
                .textFieldStyle(.plain)
                .font(.system(size: 24, weight: .semibold, design: .serif))
            Spacer()
            Text("\(part.chapters.count) 章")
                .font(.system(size: 10, design: .monospaced))
                .foregroundStyle(.secondary)
            Toggle("计入序号", isOn: Binding(
                get: { part.isNumbered },
                set: { app.setPartNumbered(partID, $0) }
            ))
            .toggleStyle(.checkbox)
            .font(.system(size: 9))
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 12)
        .background(UDaTheme.paper)
    }
}

// MARK: - 资产编辑器

public struct UDaAssetEditorView: View {
    @EnvironmentObject private var app: UDaAppState
    private let assetID: UUID
    @State private var showingVersions = false

    public init(assetID: UUID) {
        self.assetID = assetID
    }

    public var body: some View {
        if let asset = app.document?.asset(with: assetID) {
            VStack(spacing: 0) {
                header(asset)
                Divider()
                UDaTextEditor(text: app.assetBinding(assetID, \.content), isEditable: !asset.isFrozen, fontSize: 14)
                Divider()
                footer(asset)
            }
        } else {
            ContentUnavailableView("资产已不存在", systemImage: "text.quote")
        }
    }

    private func header(_ asset: UDaAsset) -> some View {
        VStack(alignment: .leading, spacing: 9) {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                TextField("资产标题", text: app.assetBinding(assetID, \.title))
                    .textFieldStyle(.plain)
                    .font(.system(size: 22, weight: .semibold, design: .serif))
                if asset.isFrozen {
                    Label("已固化", systemImage: "lock.fill")
                        .font(.system(size: 10, weight: .medium))
                        .foregroundStyle(.orange)
                }
                Spacer()
                UDaTag(asset.kind.displayName, tint: asset.kind == .character ? .purple : UDaTheme.accent)
            }

            HStack(spacing: 10) {
                TextField("分类", text: app.assetBinding(assetID, \.category))
                    .textFieldStyle(.roundedBorder)
                    .frame(width: 140)
                    .controlSize(.small)

                Picker("", selection: Binding(
                    get: { asset.kind },
                    set: { app.setAssetKind(assetID, kind: $0) }
                )) {
                    ForEach(UDaAssetKind.allCases, id: \.self) { kind in
                        Text(kind.displayName).tag(kind)
                    }
                }
                .labelsHidden()
                .frame(width: 110)
                .controlSize(.small)

                if asset.kind == .character {
                    TextField("显示名", text: Binding(
                        get: { asset.character?.displayName ?? asset.title },
                        set: { app.setCharacterDisplayName(assetID, name: $0) }
                    ))
                    .textFieldStyle(.roundedBorder)
                    .frame(width: 130)
                    .controlSize(.small)

                    Text("模型")
                        .font(.system(size: 10))
                        .foregroundStyle(.secondary)
                    UDaModelPicker(
                        selection: Binding(
                            get: { asset.character?.modelProfileID },
                            set: { app.setCharacterModel(assetID, profileID: $0) }
                        ),
                        followLabel: "跟随应用默认",
                        compact: true
                    )
                    .frame(maxWidth: 200)
                }

                Spacer()
            }

            if asset.isFrozen {
                HStack(spacing: 6) {
                    Image(systemName: "lock.shield")
                    Text("内容已锁定：AI 与编辑器都不能改写，解锁后才能修改。")
                        .font(.system(size: 11))
                    Spacer()
                    Button("解锁编辑") { app.unlockAsset(assetID) }
                        .controlSize(.small)
                }
                .padding(8)
                .background(Color.orange.opacity(0.1), in: RoundedRectangle(cornerRadius: 7))
                .foregroundStyle(.orange)
            }
        }
        .padding(.horizontal, 20)
        .padding(.top, 14)
        .padding(.bottom, 9)
    }

    private func footer(_ asset: UDaAsset) -> some View {
        VStack(spacing: 6) {
            if showingVersions {
                UDaHairline()
                VStack(alignment: .leading, spacing: 4) {
                    HStack {
                        UDaSectionTitle("历史版本")
                        Spacer()
                        Text("\(asset.versions.count) 个快照")
                            .font(.system(size: 10))
                            .foregroundStyle(.secondary)
                    }
                    ForEach(asset.versions.reversed()) { version in
                        HStack(spacing: 8) {
                            Image(systemName: "clock.arrow.circlepath")
                                .foregroundStyle(.secondary)
                            Text(version.savedAt.formatted(date: .abbreviated, time: .shortened))
                                .font(.system(size: 10, design: .monospaced))
                            Text(version.note)
                                .font(.system(size: 10))
                                .foregroundStyle(.secondary)
                            Spacer()
                            Button("恢复") { app.restoreAsset(assetID, versionID: version.id) }
                                .controlSize(.small)
                                .disabled(asset.isFrozen)
                        }
                        .padding(.vertical, 2)
                    }
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 8)
            }

            HStack(spacing: 10) {
                Button {
                    showingVersions.toggle()
                } label: {
                    Label(showingVersions ? "收起版本" : "历史版本", systemImage: "clock.arrow.circlepath")
                }
                .buttonStyle(.borderless)
                .disabled(asset.versions.isEmpty)

                Text("被引用 \(referenceCount(asset)) 次")
                    .font(.system(size: 10))
                    .foregroundStyle(.secondary)

                Spacer()

                Button {
                    let pasteboard = NSPasteboard.general
                    pasteboard.clearContents()
                    pasteboard.setString("{{asset:\(asset.title)}}", forType: .string)
                } label: {
                    Label("复制引用语法", systemImage: "doc.on.doc")
                }
                .buttonStyle(.borderless)

                if asset.isFrozen {
                    Button {
                        app.unlockAsset(assetID)
                    } label: {
                        Label("解锁", systemImage: "lock.open")
                    }
                    .buttonStyle(.bordered)
                } else {
                    Button {
                        app.freezeAsset(assetID)
                    } label: {
                        Label("固化锁定", systemImage: "lock")
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(.orange)
                }

                Button {
                    app.presentGeneration(
                        task: .assetDraft,
                        target: .asset(assetID),
                        suggestedTitle: asset.title,
                        presetInstruction: "请在保留现有设定核心的前提下重写这条资产，使表述更清晰、具体、可执行。\n当前内容：\n\(asset.content)"
                    )
                } label: {
                    Label("AI 重写", systemImage: "sparkles")
                }
                .buttonStyle(.bordered)
                .disabled(asset.isFrozen)
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 8)
        }
        .background(UDaTheme.panel.opacity(0.55))
    }

    private func referenceCount(_ asset: UDaAsset) -> Int {
        guard let document = app.document else { return 0 }
        return UDaAssetService.referenceCount(of: asset, in: document)
    }
}
