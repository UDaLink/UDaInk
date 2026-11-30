import SwiftUI
import AppKit
import UDaInkPromptCore

public struct UDaWorkbenchView: View {
    @EnvironmentObject private var app: UDaAppState
    @State private var showingNewProject = false
    @State private var showingRestore = false
    @State private var showingDeleteProject = false
    @State private var showingExport = false

    public init() {}

    public var body: some View {
        Group {
            if app.document == nil {
                UDaWelcomeView()
            } else {
                HSplitView {
                    UDaSidebarView()
                        .frame(minWidth: 230, idealWidth: 262, maxWidth: 360)
                    UDaEditorAreaView()
                        .frame(minWidth: 460, maxWidth: .infinity)
                    UDaInspectorView()
                        .frame(minWidth: 292, idealWidth: 332, maxWidth: 430)
                }
            }
        }
        .frame(minWidth: 1080, minHeight: 680)
        .toolbar { toolbarContent }
        .sheet(isPresented: $showingNewProject) {
            UDaNewProjectSheet().environmentObject(app)
        }
        .sheet(item: $app.generationContext) { context in
            UDaGenerationSheet(context: context).environmentObject(app)
        }
        .sheet(isPresented: $showingRestore) {
            UDaBackupRestoreSheet().environmentObject(app)
        }
        .sheet(isPresented: $showingExport) {
            UDaExportSheet().environmentObject(app)
        }
        .alert("出错了", isPresented: Binding(
            get: { app.errorMessage != nil },
            set: { if !$0 { app.errorMessage = nil } }
        )) {
            Button("好", role: .cancel) { app.errorMessage = nil }
        } message: {
            Text(app.errorMessage ?? "")
        }
        .alert("备份与恢复", isPresented: Binding(
            get: { app.backupNotice != nil },
            set: { if !$0 { app.backupNotice = nil } }
        )) {
            Button("好", role: .cancel) { app.backupNotice = nil }
        } message: {
            Text(app.backupNotice ?? "")
        }
        .alert("导出完成", isPresented: Binding(
            get: { app.exportNotice != nil },
            set: { if !$0 { app.exportNotice = nil } }
        )) {
            if app.exportFolderURL != nil {
                Button("在 Finder 中显示") {
                    if let folder = app.exportFolderURL {
                        NSWorkspace.shared.open(folder)
                    }
                    app.exportNotice = nil
                }
            }
            Button("好", role: .cancel) { app.exportNotice = nil }
        } message: {
            Text(app.exportNotice ?? "")
        }
        .alert("删除当前项目「\(app.document?.project.title ?? "当前项目")」？", isPresented: $showingDeleteProject) {
            Button("移到废纸篓", role: .destructive) {
                app.deleteCurrentProject()
            }
            Button("取消", role: .cancel) {}
        } message: {
            Text("整个 .udaink 项目文件夹会移到废纸篓，可从废纸篓恢复。云端备份不会删除。")
        }
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.willTerminateNotification)) { _ in
            app.saveNow()
        }
        .onReceive(NotificationCenter.default.publisher(for: .udaNewProjectRequested)) { _ in
            showingNewProject = true
        }
        .onReceive(NotificationCenter.default.publisher(for: .udaOpenProjectRequested)) { _ in
            if let url = UDaPanels.chooseProject() {
                app.saveNow()
                app.openProject(at: url)
            }
        }
        .onReceive(NotificationCenter.default.publisher(for: .udaSaveRequested)) { _ in
            app.saveNow()
        }
        .onReceive(NotificationCenter.default.publisher(for: .udaBackupRequested)) { _ in
            startBackup()
        }
        .onReceive(NotificationCenter.default.publisher(for: .udaRestoreRequested)) { _ in
            if app.document != nil { showingRestore = true }
        }
        .onReceive(NotificationCenter.default.publisher(for: .udaExportRequested)) { _ in
            if app.document != nil { showingExport = true }
        }
    }

    private func startBackup() {
        let config = app.settings.backupConfiguration
        guard config.isEnabled, config.hasDestinationAddress else {
            app.errorMessage = "请先在设置 → 备份与同步中启用备份并填写目的地。"
            return
        }
        Task { await app.backupCurrentProject() }
    }

    @ToolbarContentBuilder
    private var toolbarContent: some ToolbarContent {
        ToolbarItemGroup(placement: .navigation) {
            Button {
                showingNewProject = true
            } label: {
                Label("新建作品", systemImage: "doc.badge.plus")
            }
            .help("新建作品")

            Button {
                if let url = UDaPanels.chooseProject() {
                    app.saveNow()
                    app.openProject(at: url)
                }
            } label: {
                Label("打开项目", systemImage: "folder")
            }
            .help("打开项目")
        }

        ToolbarItem(placement: .principal) {
            if let document = app.document {
                VStack(spacing: 1) {
                    Text(document.project.title)
                        .font(.system(size: 13, weight: .semibold))
                    Text("\(document.project.genre) · \(app.saveState.label)")
                        .font(.system(size: 10))
                        .foregroundStyle(.secondary)
                }
            } else {
                Text("UDaInkPrompt")
                    .font(.system(size: 13, weight: .semibold))
            }
        }

        ToolbarItemGroup(placement: .primaryAction) {
            if app.document != nil {
                Button {
                    showingExport = true
                } label: {
                    Label("导出书稿", systemImage: "square.and.arrow.up")
                }
                .help("导出书稿 (⌘E)")

                Button {
                    app.saveNow()
                } label: {
                    Label("保存", systemImage: "square.and.arrow.down")
                }
                .help("立即保存 (⌘S)")

                Button {
                    startBackup()
                } label: {
                    Label("备份", systemImage: "externaldrive.badge.plus")
                }
                .help("立即备份当前项目")
                .disabled(app.isBackupRunning)

                Button {
                    showingRestore = true
                } label: {
                    Label("从云端恢复", systemImage: "arrow.down.circle")
                }
                .help("从当前项目的云端备份恢复")

                Menu {
                    Button("新建卷") { app.addVolume() }
                    Menu("新建篇") {
                        ForEach(app.document?.project.volumes ?? []) { volume in
                            Button(app.numbering?.displayTitle(for: volume) ?? volume.title) { app.addPart(to: volume.id) }
                        }
                    }
                    Menu("新建章节") {
                        ForEach(app.document?.project.volumes ?? []) { volume in
                            Menu(app.numbering?.displayTitle(for: volume) ?? volume.title) {
                                if volume.parts.isEmpty {
                                    Button("先新建一篇") { app.addPart(to: volume.id) }
                                } else {
                                    ForEach(volume.parts) { part in
                                        Button(app.numbering?.displayTitle(for: part) ?? part.title) { app.addChapter(to: part.id) }
                                    }
                                }
                            }
                        }
                    }
                    Divider()
                    Button("新建设定资产") { app.addAsset() }
                    Button("新建角色卡") { app.addAsset(title: "新角色", category: "人物", kind: .character) }
                    Divider()
                    Button("新建演绎室") { app.createSession() }
                    Button("任务模板") { app.openTab(.taskTemplates) }
                    Divider()
                    Button("关闭当前项目") { app.closeProject() }
                    Button("删除当前项目…", role: .destructive) {
                        showingDeleteProject = true
                    }
                } label: {
                    Label("更多", systemImage: "ellipsis.circle")
                }
            }
        }
    }
}

// MARK: - 侧边栏
public struct UDaSidebarView: View {
    @EnvironmentObject private var app: UDaAppState
    @State private var pendingDelete: PendingDelete?
    @State private var collapsedSections: Set<SidebarSection> = []
    @State private var collapsedVolumes: Set<UUID> = []
    @State private var collapsedParts: Set<UUID> = []

    private enum SidebarSection: String, CaseIterable, Hashable {
        case settings
        case assets
        case volumes
        case sessions
    }

    public init() {}

    private enum PendingDelete: Identifiable {
        case volume(UUID, String)
        case part(UUID, String)
        case chapter(UUID, String)
        case asset(UUID, String)
        case session(UUID, String)

        var id: String {
            switch self {
            case .volume(let id, _): return "v-\(id)"
            case .part(let id, _): return "p-\(id)"
            case .chapter(let id, _): return "c-\(id)"
            case .asset(let id, _): return "a-\(id)"
            case .session(let id, _): return "s-\(id)"
            }
        }

        var name: String {
            switch self {
            case .volume(_, let name), .part(_, let name), .chapter(_, let name), .asset(_, let name), .session(_, let name):
                return name
            }
        }
    }

    public var body: some View {
        VStack(spacing: 0) {
            sidebarToolbar
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    projectSection
                    assetsSection
                    volumesSection
                    sessionsSection
                }
                .padding(12)
            }
            Divider()
            footer
        }
        .background(UDaTheme.panel.opacity(0.35))
        .alert("确认删除「\(pendingDelete?.name ?? "")」？", isPresented: Binding(
            get: { pendingDelete != nil },
            set: { if !$0 { pendingDelete = nil } }
        )) {
            Button("删除", role: .destructive) {
                switch pendingDelete {
                case .volume(let id, _): app.deleteVolume(id)
                case .part(let id, _): app.deletePart(id)
                case .chapter(let id, _): app.deleteChapter(id)
                case .asset(let id, _): app.deleteAsset(id)
                case .session(let id, _): app.deleteSession(id)
                case .none: break
                }
                pendingDelete = nil
            }
            Button("取消", role: .cancel) { pendingDelete = nil }
        } message: {
            Text("删除后不可恢复（该内容下的章节/历史版本也会一并移除）。")
        }
    }

    private var sidebarToolbar: some View {
        HStack {
            Spacer()
            Button {
                toggleAllSections()
            } label: {
                HStack(spacing: 3) {
                    Image(systemName: allSectionsCollapsed ? "chevron.down" : "chevron.up")
                        .font(.system(size: 8, weight: .semibold))
                    Text(allSectionsCollapsed ? "全部展开" : "全部收起")
                        .font(.system(size: 9, weight: .medium))
                }
                .foregroundStyle(.secondary)
            }
            .buttonStyle(.plain)
            .help(allSectionsCollapsed ? "展开全部分组" : "收起全部分组")
            .accessibilityLabel(allSectionsCollapsed ? "展开全部分组" : "收起全部分组")
        }
        .padding(.horizontal, 12)
        .padding(.top, 8)
        .padding(.bottom, 2)
    }

    private var projectSection: some View {
        VStack(alignment: .leading, spacing: 3) {
            sectionHeader("设定", section: .settings)
            if isExpanded(.settings) {
                row(
                    icon: "book.closed",
                    title: "全书设定",
                    subtitle: app.document.map {
                        let volumes = $0.project.volumes
                        let parts = volumes.reduce(0) { $0 + $1.parts.count }
                        let chapters = volumes.reduce(0) { $0 + $1.allChapters.count }
                        return "\(volumes.count) 卷 · \(parts) 篇 · \(chapters) 章"
                    },
                    selected: app.currentTab?.kind == .project
                ) {
                    app.openTab(.project)
                }
                row(
                    icon: "text.badge.checkmark",
                    title: "任务模板",
                    subtitle: "\(app.document?.project.taskTemplates.count ?? 0) 个生成动作",
                    selected: app.currentTab?.kind == .taskTemplates
                ) {
                    app.openTab(.taskTemplates)
                }
            }
        }
    }

    private var volumesSection: some View {
        VStack(alignment: .leading, spacing: 3) {
            sectionHeader("正文", section: .volumes) {
                Button {
                    app.addVolume()
                } label: {
                    Image(systemName: "plus")
                        .font(.system(size: 10, weight: .bold))
                }
                .buttonStyle(.plain)
                .help("新建卷")
            }

            if isExpanded(.volumes) {
                ForEach(app.document?.project.volumes ?? []) { volume in
                    HStack(spacing: 4) {
                        disclosureButton(
                            isExpanded: !collapsedVolumes.contains(volume.id),
                            help: collapsedVolumes.contains(volume.id)
                                ? "展开\(app.numbering?.displayTitle(for: volume) ?? volume.title)"
                                : "收起\(app.numbering?.displayTitle(for: volume) ?? volume.title)"
                        ) {
                            toggleVolume(volume.id)
                        }
                        row(
                            icon: "square.stack.3d.up",
                            title: app.numbering?.displayTitle(for: volume) ?? volume.title,
                            subtitle: "\(volume.parts.count) 篇 · \(volume.allChapters.count) 章",
                            selected: app.currentTab?.kind == .volume(volume.id)
                        ) {
                            app.openTab(.volume(volume.id))
                        }
                        .contextMenu {
                            Button("打开卷") { app.openTab(.volume(volume.id)) }
                            Button("在本卷新建篇") { app.addPart(to: volume.id) }
                            Button(volume.isNumbered ? "本卷不计入序号（含下级）" : "恢复本卷计入序号") {
                                app.setVolumeNumbered(volume.id, !volume.isNumbered)
                            }
                            Divider()
                            Button("删除本卷", role: .destructive) {
                                pendingDelete = .volume(volume.id, app.numbering?.displayTitle(for: volume) ?? volume.title)
                            }
                        }

                        Button {
                            app.addPart(to: volume.id)
                        } label: {
                            Image(systemName: "plus.circle")
                                .font(.system(size: 11))
                                .foregroundStyle(.secondary)
                        }
                        .buttonStyle(.plain)
                        .help("在本卷新建篇")
                    }

                    if !collapsedVolumes.contains(volume.id) {
                        ForEach(volume.parts) { part in
                            HStack(spacing: 4) {
                                disclosureButton(
                                    isExpanded: !collapsedParts.contains(part.id),
                                    help: collapsedParts.contains(part.id)
                                        ? "展开\(app.numbering?.displayTitle(for: part) ?? part.title)"
                                        : "收起\(app.numbering?.displayTitle(for: part) ?? part.title)"
                                ) {
                                    togglePart(part.id)
                                }
                                row(
                                    icon: "bookmark",
                                    title: app.numbering?.displayTitle(for: part) ?? part.title,
                                    subtitle: "\(part.chapters.count) 章",
                                    selected: app.currentTab?.kind == .part(part.id)
                                ) {
                                    app.openTab(.part(part.id))
                                }
                                .contextMenu {
                                    Button("打开篇") { app.openTab(.part(part.id)) }
                                    Button("在本篇新建章节") { app.addChapter(to: part.id) }
                                    Button(part.isNumbered ? "本篇不计入序号（含本章及下级）" : "恢复本篇计入序号") {
                                        app.setPartNumbered(part.id, !part.isNumbered)
                                    }
                                    Divider()
                                    Button("删除本篇", role: .destructive) {
                                        pendingDelete = .part(part.id, app.numbering?.displayTitle(for: part) ?? part.title)
                                    }
                                }

                                Button {
                                    app.addChapter(to: part.id)
                                } label: {
                                    Image(systemName: "plus.circle")
                                        .font(.system(size: 11))
                                        .foregroundStyle(.secondary)
                                }
                                .buttonStyle(.plain)
                                .help("在本篇新建章节")
                            }
                            .padding(.leading, 12)

                            if !collapsedParts.contains(part.id) {
                                VStack(alignment: .leading, spacing: 3) {
                                    ForEach(part.chapters) { chapter in
                                        row(
                                            icon: chapter.status == .done ? "checkmark.circle.fill" : "doc.text",
                                            title: app.numbering?.displayTitle(for: chapter) ?? chapter.title,
                                            subtitle: chapter.content.isEmpty ? chapter.status.displayName : "\(chapter.content.count) 字",
                                            selected: app.currentTab?.kind == .chapter(chapter.id)
                                        ) {
                                            app.openTab(.chapter(chapter.id))
                                        }
                                        .contextMenu {
                                            Button("打开章节") { app.openTab(.chapter(chapter.id)) }
                                            Button(chapter.isNumbered ? "本章不计入序号" : "恢复本章计入序号") {
                                                app.setChapterNumbered(chapter.id, !chapter.isNumbered)
                                            }
                                            Divider()
                                            Button("删除本章", role: .destructive) {
                                                pendingDelete = .chapter(chapter.id, app.numbering?.displayTitle(for: chapter) ?? chapter.title)
                                            }
                                        }
                                    }
                                }
                                .padding(.leading, 36)
                                .offset(x: 12)
                            }
                        }
                    }
                }
            }
        }
    }

    private var assetsSection: some View {
        VStack(alignment: .leading, spacing: 3) {
            sectionHeader("提示词资产", section: .assets) {
                Menu {
                    Button("新建设定资产") { app.addAsset() }
                    Button("新建角色卡") {
                        app.addAsset(title: "新角色", category: "人物", kind: .character)
                    }
                    Divider()
                    Button("AI 生成资产初稿") {
                        app.presentGeneration(
                            task: .assetDraft,
                            target: .newAsset(category: "AI 初稿"),
                            suggestedTitle: "AI 资产",
                            presetInstruction: "请生成一条可直接用于小说创作的设定资产。"
                        )
                    }
                } label: {
                    Image(systemName: "plus")
                        .font(.system(size: 10, weight: .bold))
                }
                .menuStyle(.borderlessButton)
                .fixedSize()
                .help("新建资产")
            }

            if isExpanded(.assets) {
                let grouped = Dictionary(grouping: app.document?.assets ?? [], by: { $0.category.isEmpty ? "未分类" : $0.category })
                ForEach(grouped.keys.sorted(), id: \.self) { category in
                Text(category)
                    .font(.system(size: 10, weight: .medium))
                    .foregroundStyle(.tertiary)
                    .padding(.leading, 4)
                    .padding(.top, 2)

                ForEach(grouped[category] ?? []) { asset in
                    row(
                        icon: asset.kind == .character ? "person.crop.square" : (asset.isFrozen ? "lock.fill" : "text.quote"),
                        title: asset.title,
                        subtitle: "\(asset.kind.displayName) · \(asset.content.count) 字",
                        selected: app.currentTab?.kind == .asset(asset.id),
                        indent: 1
                    ) {
                        app.openTab(.asset(asset.id))
                    }
                    .contextMenu {
                        Button("打开资产") { app.openTab(.asset(asset.id)) }
                        Button(asset.isFrozen ? "已固化（只读）" : "固化锁定") {
                            if !asset.isFrozen { app.freezeAsset(asset.id) }
                        }
                        .disabled(asset.isFrozen)
                        Divider()
                        Button("删除资产", role: .destructive) {
                            pendingDelete = .asset(asset.id, asset.title)
                        }
                    }
                }
                }
            }
        }
    }

    private var sessionsSection: some View {
        VStack(alignment: .leading, spacing: 3) {
            sectionHeader("演绎室", section: .sessions) {
                Button {
                    app.createSession()
                } label: {
                    Image(systemName: "plus")
                        .font(.system(size: 10, weight: .bold))
                }
                .buttonStyle(.plain)
                .help("新建演绎室")
            }
            if isExpanded(.sessions) {
                ForEach(app.document?.sessions ?? []) { session in
                row(
                    icon: "theatermasks",
                    title: session.title,
                    subtitle: "\(session.characterAssetIDs.count) 角色 · \(session.transcript.count) 条",
                    selected: app.currentTab?.kind == .session(session.id)
                ) {
                    app.openTab(.session(session.id))
                }
                .contextMenu {
                    Button("打开演绎室") { app.openTab(.session(session.id)) }
                    Divider()
                    Button("删除演绎室", role: .destructive) {
                        pendingDelete = .session(session.id, session.title)
                    }
                }
                }
            }
        }
    }

    private func disclosureButton(
        isExpanded: Bool,
        help: String,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            Image(systemName: isExpanded ? "chevron.down" : "chevron.right")
                .font(.system(size: 8, weight: .semibold))
                .foregroundStyle(.secondary)
                .frame(width: 10)
        }
        .buttonStyle(.plain)
        .help(help)
        .accessibilityLabel(help)
    }

    private func toggleVolume(_ id: UUID) {
        if collapsedVolumes.contains(id) {
            collapsedVolumes.remove(id)
        } else {
            collapsedVolumes.insert(id)
        }
    }

    private func togglePart(_ id: UUID) {
        if collapsedParts.contains(id) {
            collapsedParts.remove(id)
        } else {
            collapsedParts.insert(id)
        }
    }

    private var allSectionsCollapsed: Bool {
        SidebarSection.allCases.allSatisfy { collapsedSections.contains($0) }
    }

    private func isExpanded(_ section: SidebarSection) -> Bool {
        !collapsedSections.contains(section)
    }

    private func toggleSection(_ section: SidebarSection) {
        if collapsedSections.contains(section) {
            collapsedSections.remove(section)
        } else {
            collapsedSections.insert(section)
        }
    }

    private func toggleAllSections() {
        if allSectionsCollapsed {
            collapsedSections.removeAll()
        } else {
            collapsedSections = Set(SidebarSection.allCases)
        }
    }

    private func sectionHeader(_ title: String, section: SidebarSection) -> some View {
        sectionHeader(title, section: section) { EmptyView() }
    }

    private func sectionHeader<Actions: View>(
        _ title: String,
        section: SidebarSection,
        @ViewBuilder actions: () -> Actions
    ) -> some View {
        HStack(spacing: 4) {
            Button {
                toggleSection(section)
            } label: {
                HStack(spacing: 4) {
                    Image(systemName: isExpanded(section) ? "chevron.down" : "chevron.right")
                        .font(.system(size: 8, weight: .semibold))
                        .foregroundStyle(.secondary)
                        .frame(width: 10)
                    UDaSectionTitle(title)
                }
            }
            .buttonStyle(.plain)
            .help(isExpanded(section) ? "收起\(title)" : "展开\(title)")
            .accessibilityLabel(isExpanded(section) ? "收起\(title)" : "展开\(title)")
            Spacer()
            actions()
        }
    }

    private var footer: some View {
        HStack(spacing: 6) {
            Circle()
                .fill(saveColor)
                .frame(width: 6, height: 6)
            Text(app.saveState.label)
                .font(.system(size: 10))
                .foregroundStyle(.secondary)
            Spacer()
            if let url = app.document?.url {
                Text(url.lastPathComponent)
                    .font(.system(size: 10))
                    .foregroundStyle(.tertiary)
                    .lineLimit(1)
                    .truncationMode(.middle)
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 7)
        .background(UDaTheme.panel.opacity(0.5))
    }

    private var saveColor: Color {
        switch app.saveState {
        case .saved: return .green
        case .saving: return .orange
        case .unsaved: return .red
        }
    }

    @ViewBuilder
    private func row(
        icon: String,
        title: String,
        subtitle: String?,
        selected: Bool,
        indent: Int = 0,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            HStack(spacing: 7) {
                Image(systemName: icon)
                    .font(.system(size: 11))
                    .foregroundStyle(selected ? UDaTheme.accent : .secondary)
                    .frame(width: 15)
                Text(title)
                    .font(.system(size: 12, weight: selected ? .semibold : .regular))
                    .lineLimit(1)
                    .truncationMode(.tail)
                    .layoutPriority(2)
                if let subtitle {
                    Spacer(minLength: 6)
                    Text(subtitle)
                        .font(.system(size: 9))
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                        .fixedSize(horizontal: true, vertical: false)
                        .layoutPriority(1)
                } else {
                    Spacer(minLength: 0)
                }
            }
            .padding(.leading, CGFloat(6 + indent * 12))
            .padding(.trailing, 6)
            .padding(.vertical, 3)
            .contentShape(Rectangle())
            .background(
                RoundedRectangle(cornerRadius: 5)
                    .fill(selected ? UDaTheme.accentSoft : Color.clear)
            )
        }
        .buttonStyle(.plain)
    }
}
