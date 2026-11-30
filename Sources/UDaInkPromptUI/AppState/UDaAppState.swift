import SwiftUI
import AppKit
import UDaInkPromptCore
import UDaInkPromptAI

public enum UDaSaveState: Equatable {
    case saved
    case saving
    case unsaved

    public var label: String {
        switch self {
        case .saved: return "已保存"
        case .saving: return "保存中…"
        case .unsaved: return "未保存"
        }
    }
}

public struct UDaTab: Identifiable, Equatable {
    public enum Kind: Equatable, Hashable {
        case project
        case taskTemplates
        case volume(UUID)
        case part(UUID)
        case chapter(UUID)
        case asset(UUID)
        case session(UUID)
    }

    public var id: UUID
    public var kind: Kind

    public init(id: UUID = UUID(), kind: Kind) {
        self.id = id
        self.kind = kind
    }
}

public enum UDaGenerationTarget: Equatable {
    case newAsset(category: String)
    case asset(UUID)
    case volumeOutline(UUID)
    case volumePartDirectory(UUID)
    case partOutline(UUID)
    case partCatalog(UUID)
    case chapterOutline(UUID)
    case chapterContent(UUID)

    public var chapterID: UUID? {
        switch self {
        case .chapterOutline(let id), .chapterContent(let id): return id
        default: return nil
        }
    }

    public var volumeID: UUID? {
        switch self {
        case .volumeOutline(let id), .volumePartDirectory(let id): return id
        default: return nil
        }
    }

    public var partID: UUID? {
        switch self {
        case .partOutline(let id), .partCatalog(let id): return id
        default: return nil
        }
    }
}

public struct UDaGenerationContext: Identifiable {
    public var id = UUID()
    public var taskKind: UDaTaskKind
    public var target: UDaGenerationTarget
    public var suggestedTitle: String
    public var presetInstruction: String

    public init(
        taskKind: UDaTaskKind,
        target: UDaGenerationTarget,
        suggestedTitle: String,
        presetInstruction: String = ""
    ) {
        self.taskKind = taskKind
        self.target = target
        self.suggestedTitle = suggestedTitle
        self.presetInstruction = presetInstruction
    }
}

public enum UDaAdoptMode {
    case replace
    case append
}

@MainActor
public final class UDaAppState: ObservableObject {
    @Published public var document: UDaProjectDocument?
    @Published public var settings: UDaAppSettings
    @Published public var openTabs: [UDaTab] = []
    @Published public var selectedTabID: UUID?
    @Published public var saveState: UDaSaveState = .saved
    @Published public var errorMessage: String?
    @Published public var generationContext: UDaGenerationContext?
    @Published public var isBackupRunning = false
    @Published public var isRestoreRunning = false
    @Published public var backupNotice: String?
    @Published public var exportNotice: String?
    @Published public var exportFolderURL: URL?

    public let settingsStore: UDaSettingsStore
    private var autosaveTask: Task<Void, Never>?
    var launchBackupTask: Task<Void, Never>?
    private var terminationObserver: NSObjectProtocol?

    public init(settingsStore: UDaSettingsStore = UDaSettingsStore()) {
        self.settingsStore = settingsStore
        self.settings = settingsStore.load()
        restoreLastProjectIfAvailable()
        scheduleLaunchBackupIfNeeded()
        terminationObserver = NotificationCenter.default.addObserver(
            forName: NSApplication.willTerminateNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor in
                self?.saveNow()
            }
        }
    }

    deinit {
        launchBackupTask?.cancel()
        if let terminationObserver {
            NotificationCenter.default.removeObserver(terminationObserver)
        }
    }

    // MARK: - 项目生命周期

    private func restoreLastProjectIfAvailable() {
        guard let path = settings.recentProjects.first else { return }
        let url = URL(fileURLWithPath: path)
        guard FileManager.default.fileExists(atPath: url.appendingPathComponent(UDaProjectStore.projectFileName).path) else {
            return
        }
        if let loaded = try? UDaProjectStore.load(from: url) {
            document = loaded
            openTabs = [UDaTab(kind: .project)]
            selectedTabID = openTabs.first?.id
        }
    }

    public func openProject(at url: URL) {
        do {
            let loaded = try UDaProjectStore.load(from: url)
            document = loaded
            openTabs = [UDaTab(kind: .project)]
            selectedTabID = openTabs.first?.id
            saveState = .saved
            rememberProject(url)
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    public func createProject(title: String, author: String, genre: String, parentURL: URL) {
        let safeTitle = title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? "未命名作品" : title
        let url = parentURL.appendingPathComponent("\(safeTitle).\(UDaProjectStore.fileExtension)", isDirectory: true)
        do {
            let created = try UDaProjectStore.create(at: url, title: safeTitle, author: author, genre: genre)
            document = created
            openTabs = [UDaTab(kind: .project)]
            selectedTabID = openTabs.first?.id
            saveState = .saved
            rememberProject(url)
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    public func closeProject() {
        saveNow()
        document = nil
        openTabs = []
        selectedTabID = nil
        saveState = .saved
    }

    /// 关闭当前项目，并把整个 `.udaink` 项目包移到废纸篓。
    /// 只处理本地项目；云端备份和历史记录不会删除。
    @discardableResult
    public func deleteCurrentProject() -> URL? {
        guard let document, let url = document.url else {
            errorMessage = "当前项目没有可删除的本地文件。"
            return nil
        }

        var resultingURL: NSURL?
        do {
            try FileManager.default.trashItem(at: url, resultingItemURL: &resultingURL)
        } catch {
            errorMessage = "删除项目失败：\(error.localizedDescription)"
            return nil
        }

        autosaveTask?.cancel()
        self.document = nil
        openTabs = []
        selectedTabID = nil
        saveState = .saved
        removeRecentProject(url.path)
        return resultingURL as URL?
    }

    private func rememberProject(_ url: URL) {
        var updated = settings
        updated.recentProjects.removeAll { $0 == url.path }
        updated.recentProjects.insert(url.path, at: 0)
        if updated.recentProjects.count > 8 {
            updated.recentProjects = Array(updated.recentProjects.prefix(8))
        }
        settings = updated
        try? settingsStore.save(updated)
    }

    /// 只从“最近打开”中移除一条记录，不删除磁盘上的项目。
    public func removeRecentProject(_ path: String) {
        var updated = settings
        updated.recentProjects.removeAll { $0 == path }
        guard updated.recentProjects != settings.recentProjects else { return }
        settings = updated
        try? settingsStore.save(updated)
    }

    /// 清空“最近打开”记录，不删除、不关闭任何磁盘项目。
    public func clearRecentProjects() {
        guard !settings.recentProjects.isEmpty else { return }
        var updated = settings
        updated.recentProjects = []
        settings = updated
        try? settingsStore.save(updated)
    }

    // MARK: - 保存

    public func markDirty() {
        saveState = .unsaved
        autosaveTask?.cancel()
        autosaveTask = Task { [weak self] in
            try? await Task.sleep(nanoseconds: 1_200_000_000)
            guard !Task.isCancelled else { return }
            self?.saveNow()
        }
    }

    public func saveNow() {
        guard let document else { return }
        saveState = .saving
        do {
            try UDaProjectStore.save(document)
            saveState = .saved
        } catch {
            saveState = .unsaved
            errorMessage = error.localizedDescription
        }
    }

    public func mutateDocument(_ body: (inout UDaProjectDocument) -> Void) {
        guard var doc = document else { return }
        body(&doc)
        doc.project.updatedAt = Date()
        document = doc
        markDirty()
    }

    // MARK: - 标签页

    public func openTab(_ kind: UDaTab.Kind) {
        if let existing = openTabs.first(where: { $0.kind == kind }) {
            selectedTabID = existing.id
            return
        }
        let tab = UDaTab(kind: kind)
        openTabs.append(tab)
        selectedTabID = tab.id
    }

    public func closeTab(_ id: UUID) {
        guard let index = openTabs.firstIndex(where: { $0.id == id }) else { return }
        openTabs.remove(at: index)
        if selectedTabID == id {
            selectedTabID = openTabs.indices.contains(index) ? openTabs[index].id : openTabs.last?.id
        }
    }

    public var currentTab: UDaTab? {
        guard let selectedTabID else { return nil }
        return openTabs.first { $0.id == selectedTabID }
    }

    /// 当前项目的编号结果；所有界面只读取这一份结果。
    public var numbering: UDaNumberingAssignments? {
        document.map { UDaNumbering.assignments(for: $0.project) }
    }

    public func title(for kind: UDaTab.Kind) -> String {
        switch kind {
        case .project:
            return "全书设定"
        case .taskTemplates:
            return "任务模板"
        case .volume(let id):
            guard let volume = document?.volume(with: id) else { return "卷" }
            return numbering?.displayTitle(for: volume) ?? "卷"
        case .part(let id):
            guard let part = document?.part(with: id) else { return "篇" }
            return numbering?.displayTitle(for: part) ?? "篇"
        case .chapter(let id):
            guard let chapter = document?.chapter(with: id) else { return "章" }
            let chapterLabel = numbering?.displayTitle(for: chapter) ?? "章"
            if let volume = document?.volumeContaining(chapterID: id) {
                let volumeLabel = numbering?.displayTitle(for: volume) ?? "卷"
                if let part = document?.partContaining(chapterID: id) {
                    let partLabel = numbering?.displayTitle(for: part) ?? "篇"
                    return "\(volumeLabel) · \(partLabel) · \(chapterLabel)"
                }
                return "\(volumeLabel) · \(chapterLabel)"
            }
            return chapterLabel
        case .asset(let id):
            return document?.asset(with: id)?.title ?? "资产"
        case .session(let id):
            return document?.session(with: id)?.title ?? "演绎室"
        }
    }

    public func kind(for tab: UDaTab, title: String) -> String {
        switch tab.kind {
        case .project: return "项目"
        case .taskTemplates: return "模板"
        case .volume: return "卷"
        case .part: return "篇"
        case .chapter: return "章"
        case .asset: return "资产"
        case .session: return "演绎"
        }
    }

    // MARK: - 结构编辑

    public func addVolume() {
        var newID: UUID?
        mutateDocument { doc in
            let firstChapter = UDaChapter(title: "")
            let firstPart = UDaPart(title: "", chapters: [firstChapter])
            let volume = UDaVolume(title: "", parts: [firstPart])
            doc.project.volumes.append(volume)
            newID = volume.id
        }
        if let newID {
            openTab(.volume(newID))
        }
    }

    public func addPart(to volumeID: UUID) {
        var newPartID: UUID?
        mutateDocument { doc in
            guard let volumeIndex = doc.project.volumes.firstIndex(where: { $0.id == volumeID }) else { return }
            let part = UDaPart(title: "", chapters: [UDaChapter(title: "")])
            doc.project.volumes[volumeIndex].parts.append(part)
            newPartID = part.id
        }
        if let newPartID {
            openTab(.part(newPartID))
        }
    }

    public func addChapter(to partID: UUID) {
        var newChapterID: UUID?
        mutateDocument { doc in
            for vi in doc.project.volumes.indices {
                guard let pi = doc.project.volumes[vi].parts.firstIndex(where: { $0.id == partID }) else { continue }
                let chapter = UDaChapter(title: "")
                doc.project.volumes[vi].parts[pi].chapters.append(chapter)
                newChapterID = chapter.id
                return
            }
        }
        if let newChapterID {
            openTab(.chapter(newChapterID))
        }
    }

    public func addAsset(title: String = "新资产", category: String = "未分类", kind: UDaAssetKind = .text) {
        var newID: UUID?
        mutateDocument { doc in
            let asset = UDaAsset(title: title, category: category, kind: kind)
            doc.assets.append(asset)
            newID = asset.id
        }
        if let newID {
            openTab(.asset(newID))
        }
    }

    public func createSession() {
        var newID: UUID?
        mutateDocument { doc in
            let characters = doc.assets.filter { $0.kind == .character }.prefix(2).map(\.id)
            let session = UDaRoleplaySession(
                title: "演绎室 \(doc.sessions.count + 1)",
                scene: "",
                directorProfileID: nil,
                characterAssetIDs: Array(characters),
                transcript: []
            )
            doc.sessions.append(session)
            newID = session.id
        }
        if let newID {
            openTab(.session(newID))
        }
    }

    private func appCurrentTabIsVolume(_ id: UUID) -> Bool {
        guard let tab = currentTab else { return false }
        if case .volume(let currentID) = tab.kind { return currentID == id }
        return false
    }

    public func deleteChapter(_ id: UUID) {
        mutateDocument { doc in
            for vi in doc.project.volumes.indices {
                for pi in doc.project.volumes[vi].parts.indices {
                    doc.project.volumes[vi].parts[pi].chapters.removeAll { $0.id == id }
                }
            }
        }
        closeTabs { $0 == .chapter(id) }
    }

    public func deletePart(_ id: UUID) {
        let chapterIDs = document?.part(with: id)?.chapters.map(\.id) ?? []
        mutateDocument { doc in
            for vi in doc.project.volumes.indices {
                doc.project.volumes[vi].parts.removeAll { $0.id == id }
            }
        }
        closeTabs { $0 == .part(id) }
        for chapterID in chapterIDs {
            closeTabs { $0 == .chapter(chapterID) }
        }
    }

    public func deleteVolume(_ id: UUID) {
        let partIDs = document?.volume(with: id)?.parts.map(\.id) ?? []
        let chapterIDs = document?.volume(with: id)?.allChapters.map(\.id) ?? []
        mutateDocument { doc in
            doc.project.volumes.removeAll { $0.id == id }
        }
        closeTabs {
            if case .volume(let vid) = $0 { return vid == id }
            return false
        }
        for partID in partIDs {
            closeTabs { $0 == .part(partID) }
        }
        for chapterID in chapterIDs {
            closeTabs { $0 == .chapter(chapterID) }
        }
    }

    public func deleteAsset(_ id: UUID) {
        mutateDocument { doc in
            doc.assets.removeAll { $0.id == id }
            for index in doc.sessions.indices {
                doc.sessions[index].characterAssetIDs.removeAll { $0 == id }
            }
        }
        closeTabs { $0 == .asset(id) }
    }

    public func deleteSession(_ id: UUID) {
        mutateDocument { doc in
            doc.sessions.removeAll { $0.id == id }
        }
        closeTabs { $0 == .session(id) }
    }

    /// 关闭匹配的标签页，并在关闭当前选中标签后自动选中相邻标签。
    /// 直接 `openTabs.removeAll` 会把 selectedTabID 留在已删除的标签上，
    /// 导致标签栏还在、内容区却变成“没有打开的标签”，看起来像界面变形。
    private func closeTabs(matching predicate: (UDaTab.Kind) -> Bool) {
        let matchingIDs = openTabs.filter { predicate($0.kind) }.map(\.id)
        for id in matchingIDs {
            closeTab(id)
        }
    }

    // MARK: - 文本绑定

    private func bind(get: @escaping () -> String, set: @escaping (String) -> Void) -> Binding<String> {
        Binding(get: get, set: { newValue in set(newValue) })
    }

    private func mutateChapter(_ id: UUID, _ body: (inout UDaChapter) -> Void) {
        mutateDocument { doc in
            for vi in doc.project.volumes.indices {
                for pi in doc.project.volumes[vi].parts.indices {
                    if let ci = doc.project.volumes[vi].parts[pi].chapters.firstIndex(where: { $0.id == id }) {
                        body(&doc.project.volumes[vi].parts[pi].chapters[ci])
                        doc.project.volumes[vi].parts[pi].chapters[ci].updatedAt = Date()
                        return
                    }
                }
            }
        }
    }

    public func chapterBinding(_ id: UUID, _ keyPath: WritableKeyPath<UDaChapter, String>) -> Binding<String> {
        bind(
            get: { self.document?.chapter(with: id)?[keyPath: keyPath] ?? "" },
            set: { value in self.mutateChapter(id) { $0[keyPath: keyPath] = value } }
        )
    }

    public func chapterStatusBinding(_ id: UUID) -> Binding<UDaChapterStatus> {
        Binding(
            get: { self.document?.chapter(with: id)?.status ?? .draft },
            set: { value in self.mutateChapter(id) { $0.status = value } }
        )
    }

    public func setChapterModel(_ id: UUID, profileID: UUID?) {
        mutateChapter(id) { $0.modelProfileID = profileID }
    }

    public func volumeBinding(_ id: UUID, _ keyPath: WritableKeyPath<UDaVolume, String>) -> Binding<String> {
        bind(
            get: { self.document?.volume(with: id)?[keyPath: keyPath] ?? "" },
            set: { value in
                self.mutateDocument { doc in
                    guard let vi = doc.project.volumes.firstIndex(where: { $0.id == id }) else { return }
                    doc.project.volumes[vi][keyPath: keyPath] = value
                }
            }
        )
    }

    public func setVolumeModel(_ id: UUID, profileID: UUID?) {
        mutateDocument { doc in
            guard let vi = doc.project.volumes.firstIndex(where: { $0.id == id }) else { return }
            doc.project.volumes[vi].modelProfileID = profileID
        }
    }

    public func partBinding(_ id: UUID, _ keyPath: WritableKeyPath<UDaPart, String>) -> Binding<String> {
        bind(
            get: { self.document?.part(with: id)?[keyPath: keyPath] ?? "" },
            set: { value in
                self.mutateDocument { doc in
                    for vi in doc.project.volumes.indices {
                        guard let pi = doc.project.volumes[vi].parts.firstIndex(where: { $0.id == id }) else { continue }
                        doc.project.volumes[vi].parts[pi][keyPath: keyPath] = value
                        return
                    }
                }
            }
        )
    }

    public func setPartModel(_ id: UUID, profileID: UUID?) {
        mutateDocument { doc in
            for vi in doc.project.volumes.indices {
                guard let pi = doc.project.volumes[vi].parts.firstIndex(where: { $0.id == id }) else { continue }
                doc.project.volumes[vi].parts[pi].modelProfileID = profileID
                return
            }
        }
    }

    public func assetBinding(_ id: UUID, _ keyPath: WritableKeyPath<UDaAsset, String>) -> Binding<String> {
        bind(
            get: { self.document?.asset(with: id)?[keyPath: keyPath] ?? "" },
            set: { value in
                self.mutateDocument { doc in
                    guard let ai = doc.assets.firstIndex(where: { $0.id == id }) else { return }
                    doc.assets[ai][keyPath: keyPath] = value
                    doc.assets[ai].updatedAt = Date()
                }
            }
        )
    }

    public func projectBinding(_ keyPath: WritableKeyPath<UDaProject, String>) -> Binding<String> {
        bind(
            get: { self.document?.project[keyPath: keyPath] ?? "" },
            set: { value in self.mutateDocument { $0.project[keyPath: keyPath] = value } }
        )
    }

    public func setProjectDefaultModel(_ profileID: UUID?) {
        mutateDocument { $0.project.defaultModelProfileID = profileID }
    }

    public func setNumberingMode(_ mode: UDaNumberingMode) {
        guard document?.project.numberingMode != mode else { return }
        mutateDocument { $0.project.numberingMode = mode }
    }

    public func setVolumeNumbered(_ id: UUID, _ isNumbered: Bool) {
        mutateDocument { doc in
            guard let vi = doc.project.volumes.firstIndex(where: { $0.id == id }) else { return }
            doc.project.volumes[vi].isNumbered = isNumbered
        }
    }

    public func setPartNumbered(_ id: UUID, _ isNumbered: Bool) {
        mutateDocument { doc in
            for vi in doc.project.volumes.indices {
                guard let pi = doc.project.volumes[vi].parts.firstIndex(where: { $0.id == id }) else { continue }
                doc.project.volumes[vi].parts[pi].isNumbered = isNumbered
                return
            }
        }
    }

    public func setChapterNumbered(_ id: UUID, _ isNumbered: Bool) {
        mutateChapter(id) { $0.isNumbered = isNumbered }
    }

    public func setAssetKind(_ id: UUID, kind: UDaAssetKind) {
        mutateDocument { doc in
            guard let ai = doc.assets.firstIndex(where: { $0.id == id }) else { return }
            doc.assets[ai].kind = kind
            if kind == .character, doc.assets[ai].character == nil {
                doc.assets[ai].character = UDaCharacterProfile(displayName: doc.assets[ai].title)
            }
            if kind == .text {
                doc.assets[ai].character = nil
            }
        }
    }

    public func setCharacterModel(_ assetID: UUID, profileID: UUID?) {
        mutateDocument { doc in
            guard let ai = doc.assets.firstIndex(where: { $0.id == assetID }) else { return }
            if doc.assets[ai].character == nil {
                doc.assets[ai].character = UDaCharacterProfile(displayName: doc.assets[ai].title)
            }
            doc.assets[ai].character?.modelProfileID = profileID
        }
    }

    public func setCharacterDisplayName(_ assetID: UUID, name: String) {
        mutateDocument { doc in
            guard let ai = doc.assets.firstIndex(where: { $0.id == assetID }) else { return }
            if doc.assets[ai].character == nil {
                doc.assets[ai].character = UDaCharacterProfile(displayName: name)
            } else {
                doc.assets[ai].character?.displayName = name
            }
        }
    }

    public func freezeAsset(_ id: UUID) {
        mutateDocument { doc in
            guard let ai = doc.assets.firstIndex(where: { $0.id == id }) else { return }
            UDaAssetService.freeze(&doc.assets[ai], note: "手动固化")
        }
        saveNow()
    }

    public func unlockAsset(_ id: UUID) {
        mutateDocument { doc in
            guard let ai = doc.assets.firstIndex(where: { $0.id == id }) else { return }
            UDaAssetService.unlock(&doc.assets[ai])
        }
    }

    public func restoreAsset(_ id: UUID, versionID: UUID) {
        mutateDocument { doc in
            guard let ai = doc.assets.firstIndex(where: { $0.id == id }) else { return }
            _ = UDaAssetService.restore(&doc.assets[ai], versionID: versionID)
        }
    }

    // MARK: - 任务模板

    public func templateBinding(for kind: UDaTaskKind, keyPath: WritableKeyPath<UDaTaskTemplate, String>) -> Binding<String> {
        bind(
            get: {
                self.document?.project.taskTemplates.first(where: { $0.kind == kind })?[keyPath: keyPath] ?? ""
            },
            set: { value in
                self.mutateDocument { doc in
                    guard let ti = doc.project.taskTemplates.firstIndex(where: { $0.kind == kind }) else { return }
                    doc.project.taskTemplates[ti][keyPath: keyPath] = value
                }
            }
        )
    }

    public func setTemplateModel(_ kind: UDaTaskKind, profileID: UUID?) {
        mutateDocument { doc in
            guard let ti = doc.project.taskTemplates.firstIndex(where: { $0.kind == kind }) else { return }
            doc.project.taskTemplates[ti].modelProfileID = profileID
        }
    }

    public func resetTemplate(_ kind: UDaTaskKind) {
        guard let preset = UDaTaskDefaults.templates().first(where: { $0.kind == kind }) else { return }
        mutateDocument { doc in
            guard let ti = doc.project.taskTemplates.firstIndex(where: { $0.kind == kind }) else { return }
            doc.project.taskTemplates[ti].prompt = preset.prompt
            doc.project.taskTemplates[ti].name = preset.name
        }
    }

    // MARK: - 设置

    public func applySettings(_ newSettings: UDaAppSettings) {
        settings = newSettings
        do {
            try settingsStore.save(newSettings)
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    public func modelProfile(named id: UUID?) -> UDaModelProfile? {
        settings.model(with: id)
    }

    public func modelName(_ id: UUID?) -> String {
        settings.model(with: id)?.name ?? "未设置"
    }

    public func resolvedModelID(
        templateKind: UDaTaskKind,
        chapterID: UUID?,
        volumeID: UUID?,
        partID: UUID? = nil
    ) -> UDaModelResolver.Resolution {
        let template = document?.template(for: templateKind)
        let chapter = chapterID.flatMap { document?.chapter(with: $0) }
        let part: UDaPart?
        if let chapterID {
            part = document?.partContaining(chapterID: chapterID)
        } else if let partID {
            part = document?.part(with: partID)
        } else {
            part = nil
        }
        let volume: UDaVolume?
        if let chapterID, let containing = document?.volumeContaining(chapterID: chapterID) {
            volume = containing
        } else if let partID, let containing = document?.volumeContaining(partID: partID) {
            volume = containing
        } else if let volumeID {
            volume = document?.volume(with: volumeID)
        } else {
            volume = nil
        }
        return UDaModelResolver.resolve(
            template: template,
            chapter: chapter,
            part: part,
            volume: volume,
            project: document?.project,
            appDefault: settings.defaultModelID
        )
    }

    // MARK: - 生成

    public func presentGeneration(
        task: UDaTaskKind,
        target: UDaGenerationTarget,
        suggestedTitle: String,
        presetInstruction: String = ""
    ) {
        generationContext = UDaGenerationContext(
            taskKind: task,
            target: target,
            suggestedTitle: suggestedTitle,
            presetInstruction: presetInstruction
        )
    }

    public func composition(
        for context: UDaGenerationContext,
        instruction: String,
        includeGlobal: Bool = true,
        includeVolume: Bool = true,
        includePart: Bool = true,
        includeChapter: Bool = true
    ) -> UDaComposedPrompt? {
        guard let document else { return nil }
        guard let template = document.template(for: context.taskKind) else { return nil }

        let chapter: UDaChapter?
        let part: UDaPart?
        let volume: UDaVolume?
        var previousTail: String?

        if let chapterID = context.target.chapterID {
            chapter = document.chapter(with: chapterID)
            part = document.partContaining(chapterID: chapterID)
            volume = document.volumeContaining(chapterID: chapterID)
            if let volume, let chapter,
               let index = volume.allChapters.firstIndex(where: { $0.id == chapter.id }),
               index > 0 {
                previousTail = volume.allChapters[index - 1].tail
            }
        } else if let partID = context.target.partID {
            chapter = nil
            part = document.part(with: partID)
            volume = document.volumeContaining(partID: partID)
        } else if let volumeID = context.target.volumeID {
            chapter = nil
            part = nil
            volume = document.volume(with: volumeID)
        } else {
            chapter = nil
            part = nil
            volume = nil
        }

        let promptContext = UDaPromptContext(
            project: document.project,
            volume: volume,
            part: part,
            chapter: chapter,
            previousChapterTail: previousTail,
            assets: document.assets,
            extraVariables: ["user.input": instruction]
        )
        let autoContext = UDaTaskContextBuilder.build(task: context.taskKind, context: promptContext)

        var enrichedContext = promptContext
        enrichedContext.explicitAssets = autoContext.matchedAssets

        return UDaPromptComposer.compose(
            templateText: template.prompt,
            context: enrichedContext,
            includeGlobal: includeGlobal,
            includeVolume: includeVolume && volume != nil,
            includePart: includePart && part != nil,
            includeChapter: includeChapter && chapter != nil,
            autoContext: autoContext.prompt
        )
    }

    public func adoptGeneration(
        text: String,
        context: UDaGenerationContext,
        mode: UDaAdoptMode
    ) {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else {
            errorMessage = "生成结果为空，无法采用。"
            return
        }

        switch context.target {
        case .newAsset(let category):
            var newID: UUID?
            mutateDocument { doc in
                let asset = UDaAsset(
                    title: context.suggestedTitle.isEmpty ? "AI 资产" : context.suggestedTitle,
                    category: category,
                    kind: .text,
                    content: trimmed
                )
                doc.assets.append(asset)
                newID = asset.id
            }
            if let newID {
                openTab(.asset(newID))
            }

        case .asset(let id):
            guard var asset = document?.asset(with: id) else { return }
            guard !asset.isFrozen else {
                errorMessage = "该资产已固化，先解锁才能写入。"
                return
            }
            asset.content = trimmed
            asset.updatedAt = Date()
            mutateDocument { doc in
                guard let ai = doc.assets.firstIndex(where: { $0.id == id }) else { return }
                doc.assets[ai] = asset
            }

        case .volumeOutline(let id):
            mutateDocument { doc in
                guard let vi = doc.project.volumes.firstIndex(where: { $0.id == id }) else { return }
                doc.project.volumes[vi].outline = trimmed
            }

        case .partOutline(let id):
            mutateDocument { doc in
                for vi in doc.project.volumes.indices {
                    guard let pi = doc.project.volumes[vi].parts.firstIndex(where: { $0.id == id }) else { continue }
                    doc.project.volumes[vi].parts[pi].outline = trimmed
                    return
                }
            }

        case .volumePartDirectory(let id):
            let entries = UDaCatalogParser.parse(trimmed, unit: "篇")
            guard !entries.isEmpty else {
                errorMessage = "没有从结果中解析出篇，请检查输出格式。"
                return
            }
            var removedPartIDs: [UUID] = []
            var removedChapterIDs: [UUID] = []
            if mode == .replace, let volume = document?.volume(with: id) {
                removedPartIDs = volume.parts.map(\.id)
                removedChapterIDs = volume.allChapters.map(\.id)
            }
            var firstNewPartID: UUID?
            mutateDocument { doc in
                guard let vi = doc.project.volumes.firstIndex(where: { $0.id == id }) else { return }
                let newParts = entries.map { entry in
                    UDaPart(title: entry.title, summary: entry.summary)
                }
                firstNewPartID = newParts.first?.id
                if mode == .replace {
                    doc.project.volumes[vi].parts = newParts
                } else {
                    doc.project.volumes[vi].parts.append(contentsOf: newParts)
                }
            }
            for partID in removedPartIDs {
                closeTabs { $0 == .part(partID) }
            }
            for chapterID in removedChapterIDs {
                closeTabs { $0 == .chapter(chapterID) }
            }
            if let firstNewPartID, appCurrentTabIsVolume(id) {
                openTab(.part(firstNewPartID))
            }

        case .partCatalog(let id):
            let entries = UDaCatalogParser.parse(trimmed)
            guard !entries.isEmpty else {
                errorMessage = "没有从结果中解析出章节，请检查输出格式。"
                return
            }
            var removedChapterIDs: [UUID] = []
            if mode == .replace, let part = document?.part(with: id) {
                removedChapterIDs = part.chapters.map(\.id)
            }
            mutateDocument { doc in
                for vi in doc.project.volumes.indices {
                    guard let pi = doc.project.volumes[vi].parts.firstIndex(where: { $0.id == id }) else { continue }
                    let newChapters = entries.map { entry in
                        UDaChapter(
                            title: entry.title,
                            summary: entry.summary,
                            status: .draft
                        )
                    }
                    if mode == .replace {
                        doc.project.volumes[vi].parts[pi].chapters = newChapters
                    } else {
                        doc.project.volumes[vi].parts[pi].chapters.append(contentsOf: newChapters)
                    }
                    return
                }
            }
            for chapterID in removedChapterIDs {
                closeTabs { $0 == .chapter(chapterID) }
            }

        case .chapterOutline(let id):
            mutateChapter(id) { $0.outline = trimmed }

        case .chapterContent(let id):
            mutateChapter(id) { chapter in
                if mode == .append {
                    if chapter.content.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                        chapter.content = trimmed
                    } else {
                        chapter.content += "\n\n" + trimmed
                    }
                } else {
                    chapter.content = trimmed
                }
            }
        }

        saveNow()
    }

    // MARK: - 演绎室

    public func roleplaySession(_ id: UUID) -> UDaRoleplaySession? {
        document?.session(with: id)
    }

    public func sessionBinding(_ id: UUID, _ keyPath: WritableKeyPath<UDaRoleplaySession, String>) -> Binding<String> {
        bind(
            get: { self.document?.session(with: id)?[keyPath: keyPath] ?? "" },
            set: { value in
                self.mutateDocument { doc in
                    guard let si = doc.sessions.firstIndex(where: { $0.id == id }) else { return }
                    doc.sessions[si][keyPath: keyPath] = value
                    doc.sessions[si].updatedAt = Date()
                }
            }
        )
    }

    public func setSessionDirector(_ id: UUID, profileID: UUID?) {
        mutateDocument { doc in
            guard let si = doc.sessions.firstIndex(where: { $0.id == id }) else { return }
            doc.sessions[si].directorProfileID = profileID
        }
    }

    public func toggleCharacter(_ assetID: UUID, in sessionID: UUID) {
        mutateDocument { doc in
            guard let si = doc.sessions.firstIndex(where: { $0.id == sessionID }) else { return }
            if let index = doc.sessions[si].characterAssetIDs.firstIndex(of: assetID) {
                doc.sessions[si].characterAssetIDs.remove(at: index)
            } else {
                doc.sessions[si].characterAssetIDs.append(assetID)
            }
        }
    }

    public func clearTranscript(sessionID: UUID) {
        mutateDocument { doc in
            guard let si = doc.sessions.firstIndex(where: { $0.id == sessionID }) else { return }
            doc.sessions[si].transcript = []
        }
    }

    public func nextRoleplaySpeakerName(sessionID: UUID) -> String {
        guard let document, let session = document.session(with: sessionID) else { return "—" }
        let characters = session.characterAssetIDs.compactMap { document.asset(with: $0) }
        guard let speaker = UDaRoleplayEngine.nextSpeaker(session: session, characterAssets: characters) else {
            return "未添加角色"
        }
        switch speaker {
        case .director: return "导演"
        case .character(let id):
            guard let asset = document.asset(with: id) else { return "角色" }
            return asset.character?.displayName ?? asset.title
        }
    }

    public func runRoleplayStep(sessionID: UUID) async throws {
        guard let document, let step = UDaRoleplayEngine.prepareStep(
            session: document.session(with: sessionID) ?? UDaRoleplaySession(title: "空"),
            document: document,
            defaultModelID: settings.defaultModelID
        ) else {
            throw UDaAIError.invalidURL("演绎室缺少角色、模板或会话。")
        }
        guard let modelID = step.modelID else {
            throw UDaAIError.invalidURL("未给角色配置模型，也没有可回退的默认模型。")
        }
        let text = try await UDaGenerationService.run(
            modelID: modelID,
            settings: settings,
            systemPrompt: step.systemPrompt,
            userPrompt: step.userPrompt,
            stream: false
        )
        appendRoleplayEntry(
            sessionID: sessionID,
            kind: step.speaker == .director ? .director : .character,
            name: step.displayName,
            text: text,
            characterID: {
                if case .character(let id) = step.speaker { return id }
                return nil
            }()
        )
    }

    public func runRoleplayRound(sessionID: UUID) async throws {
        guard let session = document?.session(with: sessionID) else { return }
        let characterCount = session.characterAssetIDs.count
        let stepCount = max(1, characterCount + 1)
        for _ in 0..<stepCount {
            try await runRoleplayStep(sessionID: sessionID)
        }
    }

    private func appendRoleplayEntry(
        sessionID: UUID,
        kind: UDaTranscriptKind,
        name: String,
        text: String,
        characterID: UUID?
    ) {
        mutateDocument { doc in
            guard let si = doc.sessions.firstIndex(where: { $0.id == sessionID }) else { return }
            let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !trimmed.isEmpty else { return }
            doc.sessions[si].transcript.append(
                UDaTranscriptEntry(kind: kind, speakerName: name, text: trimmed, characterAssetID: characterID)
            )
            doc.sessions[si].updatedAt = Date()
        }
    }

    public func appendTranscriptToChapter(sessionID: UUID, chapterID: UUID) {
        guard let document, let session = document.session(with: sessionID),
              !session.transcript.isEmpty else {
            errorMessage = "演绎记录为空。"
            return
        }
        let text = session.transcript.map { "【\($0.speakerName)】\($0.text)" }.joined(separator: "\n")
        mutateChapter(chapterID) { chapter in
            if chapter.content.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                chapter.content = "【演绎记录·\(session.title)】\n\(text)"
            } else {
                chapter.content += "\n\n【演绎记录·\(session.title)】\n\(text)"
            }
        }
        saveNow()
    }
}

// MARK: - 编辑器光标插入

@MainActor
public enum UDaEditorBridge {
    public static func insertAtCursor(_ string: String) {
        guard let window = NSApp.keyWindow,
              let textView = window.firstResponder as? NSTextView else {
            NSSound.beep()
            return
        }
        textView.insertText(string, replacementRange: textView.selectedRange())
    }
}
