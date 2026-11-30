import SwiftUI
import AppKit
import UDaInkPromptCore

public struct UDaExportSheet: View {
    @EnvironmentObject private var app: UDaAppState
    @Environment(\.dismiss) private var dismiss

    @State private var selectedFormats: Set<UDaExportFormat> = Set(UDaExportFormat.allCases)
    @State private var scopeChoice: UDaExportScopeChoice = .wholeBook
    @State private var baseName = ""
    @State private var lastSuggestedName = ""
    @State private var didEditBaseName = false
    @State private var directory: URL?
    @State private var isExporting = false
    @State private var exportAlert: ExportAlert?

    public init() {}

    private enum UDaExportScopeChoice: String, CaseIterable, Identifiable {
        case wholeBook
        case volume
        case part
        case chapter

        var id: String { rawValue }
    }

    private struct ExportAlert: Identifiable {
        enum Kind {
            case error(String)
            case overwrite([URL])
        }

        let id = UUID()
        var kind: Kind
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            header
            Divider()
            formatSection
            scopeSection
            summarySection
            nameAndDestinationSection

            Text("选择一次文件夹，批量生成同名文件。Markdown 保留原始标记；TXT 去除标记但保留段落。")
                .font(.system(size: 10))
                .foregroundStyle(.tertiary)
                .fixedSize(horizontal: false, vertical: true)

            Divider()

            HStack(spacing: 12) {
                if isExporting {
                    ProgressView()
                        .controlSize(.small)
                    Text("正在生成书稿…")
                        .font(.system(size: 11))
                        .foregroundStyle(.secondary)
                }
                Spacer()
                Button("取消") { dismiss() }
                    .keyboardShortcut(.cancelAction)
                    .disabled(isExporting)
                Button(isExporting ? "导出中…" : "导出") {
                    requestExport()
                }
                .keyboardShortcut(.defaultAction)
                .disabled(!canExport)
            }
        }
        .padding(24)
        .frame(width: 640)
        .onAppear {
            if baseName.isEmpty, let manuscript = try? buildManuscript() {
                lastSuggestedName = manuscript.suggestedBaseName
                baseName = manuscript.suggestedBaseName
            }
        }
        .onChange(of: baseName) { _, newValue in
            if newValue != lastSuggestedName {
                didEditBaseName = true
            }
        }
        .onChange(of: scopeChoice) { _, _ in
            if !didEditBaseName, let manuscript = try? buildManuscript() {
                lastSuggestedName = manuscript.suggestedBaseName
                baseName = manuscript.suggestedBaseName
            }
        }
        .alert(item: $exportAlert) { item in
            switch item.kind {
            case .error(let message):
                return Alert(
                    title: Text("导出失败"),
                    message: Text(message),
                    dismissButton: .default(Text("好"))
                )
            case .overwrite(let urls):
                return Alert(
                    title: Text("同名文件已存在"),
                    message: Text("将覆盖：\(urls.map(\.lastPathComponent).joined(separator: "、"))"),
                    primaryButton: .destructive(Text("覆盖导出")) {
                        performExport()
                    },
                    secondaryButton: .cancel(Text("取消"))
                )
            }
        }
    }

    private var header: some View {
        HStack(spacing: 12) {
            Image(systemName: "square.and.arrow.up")
                .font(.system(size: 22, weight: .semibold))
                .foregroundStyle(Color.accentColor)
            VStack(alignment: .leading, spacing: 2) {
                Text("导出书稿")
                    .font(.system(size: 20, weight: .semibold))
                Text("只导出干净正文：书名页、目录、卷篇章节标题与内容。")
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)
            }
            Spacer()
        }
    }

    private var formatSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("格式")
                .font(.system(size: 11, weight: .medium))
                .foregroundStyle(.secondary)
            LazyVGrid(columns: [GridItem(.flexible(), alignment: .leading), GridItem(.flexible(), alignment: .leading)], spacing: 8) {
                ForEach(UDaExportFormat.allCases) { format in
                    Toggle(isOn: formatBinding(format)) {
                        HStack(spacing: 6) {
                            Text(format.displayName)
                                .font(.system(size: 12))
                            Text(".\(format.fileExtension)")
                                .font(.system(size: 10, design: .monospaced))
                                .foregroundStyle(.tertiary)
                        }
                    }
                    .toggleStyle(.checkbox)
                }
            }
        }
    }

    private var scopeSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("范围")
                .font(.system(size: 11, weight: .medium))
                .foregroundStyle(.secondary)
            VStack(spacing: 2) {
                ForEach(UDaExportScopeChoice.allCases) { choice in
                    scopeRow(choice)
                }
            }
            .padding(10)
            .background(
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .fill(Color(nsColor: .controlBackgroundColor))
            )
        }
    }

    private func scopeRow(_ choice: UDaExportScopeChoice) -> some View {
        let available = isScopeAvailable(choice)
        let selected = scopeChoice == choice
        return Button {
            scopeChoice = choice
        } label: {
            HStack(spacing: 8) {
                Image(systemName: selected ? "largecircle.fill.circle" : "circle")
                    .font(.system(size: 12))
                    .foregroundStyle(selected ? Color.accentColor : Color.secondary)
                Text(scopeLabel(choice))
                    .font(.system(size: 12))
                    .foregroundStyle(available ? Color.primary : Color.secondary.opacity(0.55))
                Spacer()
            }
            .padding(.vertical, 4)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(!available)
    }

    @ViewBuilder
    private var summarySection: some View {
        if let manuscript = try? buildManuscript() {
            VStack(alignment: .leading, spacing: 4) {
                if !manuscript.includesCover {
                    if let scopeTitle = manuscript.scopeTitle {
                        Text("局部导出：\(scopeTitle)")
                            .font(.system(size: 11, weight: .medium))
                    } else if manuscript.scope.isChapter {
                        Text("单章导出：无书名页与目录")
                            .font(.system(size: 11, weight: .medium))
                    }
                }
                Text(summaryText(for: manuscript))
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)
                if manuscript.skippedChapterCount > 0 {
                    Text("空章不会生成占位文本，但所属卷/篇标题仍会保留。")
                        .font(.system(size: 10))
                        .foregroundStyle(.tertiary)
                }
            }
            .padding(10)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .fill(Color.accentColor.opacity(0.07))
            )
        } else {
            Text(buildErrorText)
                .font(.system(size: 11))
                .foregroundStyle(.red)
                .padding(10)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .fill(Color.red.opacity(0.06))
                )
        }
    }

    private var nameAndDestinationSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            VStack(alignment: .leading, spacing: 4) {
                Text("文件名")
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(.secondary)
                TextField("例如：照夜行", text: $baseName)
                    .textFieldStyle(.roundedBorder)
                Text("扩展名由格式自动补全；同名不同后缀文件会一起生成。")
                    .font(.system(size: 9))
                    .foregroundStyle(.tertiary)
            }

            VStack(alignment: .leading, spacing: 4) {
                Text("保存位置")
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(.secondary)
                HStack(spacing: 8) {
                    Text(directory?.path ?? "未选择文件夹")
                        .font(.system(size: 11))
                        .foregroundStyle(directory == nil ? Color.secondary.opacity(0.55) : Color.secondary)
                        .lineLimit(1)
                        .truncationMode(.middle)
                    Spacer()
                    Button("选择…") {
                        if let chosen = UDaPanels.chooseExportFolder() {
                            directory = chosen
                        }
                    }
                }
            }
        }
    }

    private var canExport: Bool {
        !selectedFormats.isEmpty
            && !baseName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            && directory != nil
            && !isExporting
            && (try? buildManuscript()) != nil
    }

    private func formatBinding(_ format: UDaExportFormat) -> Binding<Bool> {
        Binding(
            get: { selectedFormats.contains(format) },
            set: { isOn in
                if isOn {
                    selectedFormats.insert(format)
                } else {
                    selectedFormats.remove(format)
                }
            }
        )
    }

    private var currentContext: (volume: UDaVolume?, part: UDaPart?, chapter: UDaChapter?) {
        guard let document = app.document, let tab = app.currentTab else {
            return (nil, nil, nil)
        }
        switch tab.kind {
        case .volume(let id):
            return (document.volume(with: id), nil, nil)
        case .part(let id):
            let part = document.part(with: id)
            let volume = document.volumeContaining(partID: id)
            return (volume, part, nil)
        case .chapter(let id):
            let chapter = document.chapter(with: id)
            let part = document.partContaining(chapterID: id)
            let volume = document.volumeContaining(chapterID: id)
            return (volume, part, chapter)
        default:
            return (nil, nil, nil)
        }
    }

    private func isScopeAvailable(_ choice: UDaExportScopeChoice) -> Bool {
        switch choice {
        case .wholeBook: return true
        case .volume: return currentContext.volume != nil
        case .part: return currentContext.part != nil
        case .chapter: return currentContext.chapter != nil
        }
    }

    private func scopeLabel(_ choice: UDaExportScopeChoice) -> String {
        switch choice {
        case .wholeBook:
            return "全书"
        case .volume:
            guard let volume = currentContext.volume else { return "当前卷（请先打开卷、篇或章）" }
            return "当前卷：\(app.numbering?.displayTitle(for: volume) ?? volume.title)"
        case .part:
            guard let part = currentContext.part else { return "当前篇（请先打开篇或章）" }
            return "当前篇：\(app.numbering?.displayTitle(for: part) ?? part.title)"
        case .chapter:
            guard let chapter = currentContext.chapter else { return "当前章（请先打开章）" }
            return "当前章：\(app.numbering?.displayTitle(for: chapter) ?? chapter.title)"
        }
    }

    private var exportScope: UDaExportScope? {
        switch scopeChoice {
        case .wholeBook:
            return .wholeBook
        case .volume:
            guard let id = currentContext.volume?.id else { return nil }
            return .volume(id)
        case .part:
            guard let id = currentContext.part?.id else { return nil }
            return .part(id)
        case .chapter:
            guard let id = currentContext.chapter?.id else { return nil }
            return .chapter(id)
        }
    }

    private func buildManuscript() throws -> UDaExportManuscript {
        guard let document = app.document else { throw UDaExportError.noProject }
        guard let scope = exportScope else { throw UDaExportError.invalidScope }
        return try UDaExportBuilder.build(document: document, scope: scope)
    }

    private var buildErrorText: String {
        do {
            _ = try buildManuscript()
            return ""
        } catch {
            return error.localizedDescription
        }
    }

    private func summaryText(for manuscript: UDaExportManuscript) -> String {
        var pieces = ["将导出 \(manuscript.exportedChapterCount) 章"]
        if manuscript.skippedChapterCount > 0 {
            pieces.append("跳过 \(manuscript.skippedChapterCount) 个空章")
        }
        if manuscript.includesCover {
            pieces.append("含书名页与目录")
        } else if manuscript.includesTableOfContents {
            pieces.append("含标题页与目录")
        } else {
            pieces.append("仅章标题与正文")
        }
        return pieces.joined(separator: " · ")
    }

    private var orderedFormats: [UDaExportFormat] {
        UDaExportFormat.allCases.filter { selectedFormats.contains($0) }
    }

    private func requestExport() {
        guard (try? buildManuscript()) != nil,
              let directory,
              !orderedFormats.isEmpty else {
            return
        }
        let collisions = UDaExportService.existingFileURLs(
            baseName: baseName,
            formats: orderedFormats,
            directory: directory
        )
        if !collisions.isEmpty {
            exportAlert = ExportAlert(kind: .overwrite(collisions))
            return
        }
        performExport()
    }

    private func performExport() {
        guard let manuscript = try? buildManuscript(),
              let directory,
              !orderedFormats.isEmpty else {
            return
        }

        isExporting = true
        let formats = orderedFormats
        let name = baseName
        let chapterCount = manuscript.exportedChapterCount
        let skippedCount = manuscript.skippedChapterCount

        Task { @MainActor in
            do {
                let results = try await Task.detached(priority: .userInitiated) {
                    let accessing = directory.startAccessingSecurityScopedResource()
                    defer {
                        if accessing {
                            directory.stopAccessingSecurityScopedResource()
                        }
                    }
                    return try UDaExportService.export(
                        manuscript: manuscript,
                        formats: formats,
                        baseName: name,
                        directory: directory
                    )
                }.value

                isExporting = false
                app.exportFolderURL = directory
                app.exportNotice = completionText(
                    chapterCount: chapterCount,
                    skippedCount: skippedCount,
                    formats: formats,
                    fileCount: results.count
                )
                dismiss()
            } catch {
                isExporting = false
                exportAlert = ExportAlert(kind: .error(error.localizedDescription))
            }
        }
    }

    private func completionText(
        chapterCount: Int,
        skippedCount: Int,
        formats: [UDaExportFormat],
        fileCount: Int
    ) -> String {
        var pieces = ["已导出 \(chapterCount) 章"]
        if skippedCount > 0 {
            pieces.append("跳过 \(skippedCount) 个空章")
        }
        pieces.append("生成 \(fileCount) 个文件（\(formats.map(\.shortName).joined(separator: "、"))）")
        return pieces.joined(separator: "；")
    }
}
