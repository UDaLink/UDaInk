import SwiftUI
import AppKit
import UniformTypeIdentifiers
import UDaInkPromptCore

@MainActor
public enum UDaPanels {
    public static func chooseProject() -> URL? {
        let panel = NSOpenPanel()
        panel.title = "打开 UDaInkPrompt 项目"
        panel.prompt = "打开"
        panel.canChooseFiles = false
        panel.canChooseDirectories = true
        panel.allowsMultipleSelection = false
        panel.treatsFilePackagesAsDirectories = false
        panel.directoryURL = UDaProjectLocations.defaultProjectDirectory()
        return panel.runModal() == .OK ? panel.url : nil
    }

    public static func chooseParentFolder() -> URL? {
        let panel = NSOpenPanel()
        panel.title = "选择项目保存位置"
        panel.prompt = "选择"
        panel.canChooseFiles = false
        panel.canChooseDirectories = true
        panel.canCreateDirectories = true
        panel.allowsMultipleSelection = false
        panel.directoryURL = UDaProjectLocations.defaultProjectDirectory()
        return panel.runModal() == .OK ? panel.url : nil
    }

    public static func chooseExportFolder() -> URL? {
        let panel = NSOpenPanel()
        panel.title = "选择导出文件夹"
        panel.prompt = "导出到此文件夹"
        panel.message = "四种格式会使用同一个文件名，只扩展名不同。"
        panel.canChooseFiles = false
        panel.canChooseDirectories = true
        panel.canCreateDirectories = true
        panel.allowsMultipleSelection = false
        panel.directoryURL = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first
        return panel.runModal() == .OK ? panel.url : nil
    }
}

public struct UDaNewProjectSheet: View {
    @EnvironmentObject private var app: UDaAppState
    @Environment(\.dismiss) private var dismiss

    @State private var title = ""
    @State private var author = ""
    @State private var genre = "仙侠"
    @State private var parentURL: URL? = UDaProjectLocations.defaultProjectDirectory()

    public init() {}

    public var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            Text("新建作品")
                .font(.system(size: 20, weight: .semibold))

            VStack(alignment: .leading, spacing: 10) {
                labeledField("书名") {
                    TextField("例如：照夜行", text: $title)
                        .textFieldStyle(.roundedBorder)
                }
                labeledField("作者") {
                    TextField("笔名", text: $author)
                        .textFieldStyle(.roundedBorder)
                }
                labeledField("题材") {
                    TextField("武侠 / 玄幻 / 仙侠 / 自定义", text: $genre)
                        .textFieldStyle(.roundedBorder)
                }
                labeledField("保存位置") {
                    VStack(alignment: .leading, spacing: 4) {
                        HStack {
                            Text(parentURL?.path ?? "未选择")
                                .font(.system(size: 11))
                                .foregroundStyle(.secondary)
                                .lineLimit(1)
                                .truncationMode(.middle)
                            Spacer()
                            Button("选择…") {
                                if let chosen = UDaPanels.chooseParentFolder() {
                                    parentURL = chosen
                                }
                            }
                        }
                        Text("默认保存在 ~/Documents/UDaInk；可点“选择…”更改。")
                            .font(.system(size: 9))
                            .foregroundStyle(.tertiary)
                    }
                }
            }

            if let parentURL {
                Text("将创建：\(parentURL.appendingPathComponent("\(displayTitle).\(UDaProjectStore.fileExtension)").path)")
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)
                    .lineLimit(2)
                    .truncationMode(.middle)
            }

            HStack {
                Spacer()
                Button("取消") { dismiss() }
                    .keyboardShortcut(.cancelAction)
                Button("创建作品") {
                    guard let parentURL else { return }
                    app.createProject(
                        title: title.isEmpty ? "未命名作品" : title,
                        author: author,
                        genre: genre.isEmpty ? "仙侠" : genre,
                        parentURL: parentURL
                    )
                    if app.document != nil {
                        dismiss()
                    }
                }
                .keyboardShortcut(.defaultAction)
                .disabled(parentURL == nil)
            }
        }
        .padding(24)
        .frame(width: 520)
    }

    private var displayTitle: String {
        title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? "未命名作品" : title
    }

    private func labeledField<Content: View>(_ label: String, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(label).font(.system(size: 11, weight: .medium)).foregroundStyle(.secondary)
            content()
        }
    }
}

public struct UDaWelcomeView: View {
    @EnvironmentObject private var app: UDaAppState
    @State private var showingNewProject = false
    @State private var hoveredRecentPath: String?
    @State private var showingClearAllConfirmation = false

    public init() {}

    public var body: some View {
        ZStack {
            LinearGradient(
                colors: [Color(nsColor: .windowBackgroundColor), UDaTheme.accent.opacity(0.08)],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
            .ignoresSafeArea()

            VStack(spacing: 26) {
                VStack(spacing: 8) {
                    Image(systemName: "text.book.closed.fill")
                        .font(.system(size: 42, weight: .light))
                        .foregroundStyle(UDaTheme.accent)
                    Text("UDaInkPrompt")
                        .font(.system(size: 34, weight: .semibold, design: .serif))
                    Text("吾道墨引 · 提示词驱动的 AI 小说工作台")
                        .font(.system(size: 13))
                        .foregroundStyle(.secondary)
                }

                HStack(spacing: 12) {
                    Button {
                        showingNewProject = true
                    } label: {
                        Label("新建作品", systemImage: "plus")
                            .frame(width: 128)
                    }
                    .controlSize(.large)
                    .buttonStyle(.borderedProminent)
                    .tint(UDaTheme.accent)

                    Button {
                        if let url = UDaPanels.chooseProject() {
                            app.openProject(at: url)
                        }
                    } label: {
                        Label("打开项目", systemImage: "folder")
                            .frame(width: 128)
                    }
                    .controlSize(.large)
                }

                VStack(alignment: .leading, spacing: 8) {
                    HStack(alignment: .firstTextBaseline) {
                        UDaSectionTitle("最近打开")
                        Spacer()
                        if !app.settings.recentProjects.isEmpty {
                            Button("全部清除") {
                                showingClearAllConfirmation = true
                            }
                            .buttonStyle(.plain)
                            .font(.system(size: 10, weight: .medium))
                            .foregroundStyle(.secondary)
                            .help("清空最近打开记录，不删除项目文件")
                        }
                    }

                    if app.settings.recentProjects.isEmpty {
                        HStack(spacing: 8) {
                            Image(systemName: "clock.arrow.circlepath")
                                .font(.system(size: 12))
                                .foregroundStyle(.tertiary)
                            Text("暂无最近项目")
                                .font(.system(size: 11))
                                .foregroundStyle(.secondary)
                            Spacer()
                        }
                        .padding(.vertical, 18)
                        .padding(.horizontal, 12)
                        .background(UDaTheme.panel.opacity(0.6), in: RoundedRectangle(cornerRadius: 10))
                    } else {
                        VStack(spacing: 0) {
                            ForEach(app.settings.recentProjects, id: \.self) { path in
                                recentProjectRow(path)
                                if path != app.settings.recentProjects.last {
                                    UDaHairline()
                                }
                            }
                        }
                        .background(UDaTheme.panel.opacity(0.6), in: RoundedRectangle(cornerRadius: 10))
                    }
                }
                .frame(width: 460)

                Text("提示词资产 · 分层提示 · 多模型并行 · 演绎室")
                    .font(.system(size: 11))
                    .foregroundStyle(.tertiary)
            }
            .padding(44)
        }
        .sheet(isPresented: $showingNewProject) {
            UDaNewProjectSheet()
                .environmentObject(app)
        }
        .alert("清除全部最近打开记录？", isPresented: $showingClearAllConfirmation) {
            Button("取消", role: .cancel) {}
            Button("全部清除", role: .destructive) {
                app.clearRecentProjects()
            }
        } message: {
            Text("只会清空最近打开列表，不会删除磁盘上的项目文件。")
        }
    }

    private func recentProjectRow(_ path: String) -> some View {
        let isHovered = hoveredRecentPath == path
        return HStack(spacing: 6) {
            Button {
                app.openProject(at: URL(fileURLWithPath: path))
            } label: {
                HStack(spacing: 8) {
                    Image(systemName: "book.closed")
                        .foregroundStyle(UDaTheme.accent)
                    VStack(alignment: .leading, spacing: 1) {
                        Text(URL(fileURLWithPath: path).deletingPathExtension().lastPathComponent)
                            .font(.system(size: 12, weight: .medium))
                        Text(path)
                            .font(.system(size: 10))
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                            .truncationMode(.middle)
                    }
                    Spacer(minLength: 0)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.leading, 10)
                .padding(.vertical, 7)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)

            Group {
                if isHovered {
                    Button {
                        app.removeRecentProject(path)
                        if hoveredRecentPath == path {
                            hoveredRecentPath = nil
                        }
                    } label: {
                        Image(systemName: "xmark.circle.fill")
                            .font(.system(size: 11))
                            .foregroundStyle(.secondary)
                            .frame(width: 18, height: 18)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .help("从最近打开中移除")
                    .accessibilityLabel("从最近打开中移除")
                } else {
                    Image(systemName: "chevron.right")
                        .font(.system(size: 10))
                        .foregroundStyle(.tertiary)
                }
            }
            .frame(width: 18, alignment: .trailing)
            .padding(.trailing, 10)
        }
        .contentShape(Rectangle())
        .onHover { hovering in
            if hovering {
                hoveredRecentPath = path
            } else if hoveredRecentPath == path {
                hoveredRecentPath = nil
            }
        }
    }
}
