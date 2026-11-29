import SwiftUI
import UDaInkPromptCore

public struct UDaBackupRestoreSheet: View {
    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject private var app: UDaAppState

    @State private var backups: [UDaRemoteBackup] = []
    @State private var selectedID: String?
    @State private var mode: UDaBackupRestoreMode = .newCopy
    @State private var loading = false
    @State private var restoring = false
    @State private var statusError = ""
    @State private var showingOverwriteConfirm = false

    public init() {}

    public var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                VStack(alignment: .leading, spacing: 3) {
                    Text("从云端恢复")
                        .font(.system(size: 19, weight: .semibold, design: .serif))
                    Text("只列出当前项目的备份。默认恢复为新副本，不会覆盖现有项目。")
                        .font(.system(size: 10))
                        .foregroundStyle(.secondary)
                }
                Spacer()
                Button("刷新") { load() }
                    .controlSize(.small)
                    .disabled(loading)
                Button("关闭") { dismiss() }
                    .controlSize(.small)
            }

            if loading {
                VStack(spacing: 8) {
                    ProgressView()
                    Text("正在读取云端备份…")
                        .font(.system(size: 10))
                        .foregroundStyle(.secondary)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else if backups.isEmpty {
                ContentUnavailableView {
                    Label("还没有备份", systemImage: "externaldrive.badge.icloud")
                } description: {
                    Text("先点击“立即备份”，或关闭本窗口后在设置里检查备份目的地。")
                }
            } else {
                List(backups) { backup in
                    Button {
                        selectedID = backup.id
                    } label: {
                        HStack(spacing: 10) {
                            Image(systemName: backup.id == selectedID ? "largecircle.fill.circle" : "circle")
                                .font(.system(size: 11))
                                .foregroundStyle(backup.id == selectedID ? UDaTheme.accent : .secondary)
                            VStack(alignment: .leading, spacing: 2) {
                                Text(backup.fileName)
                                    .font(.system(size: 11, design: .monospaced))
                                    .lineLimit(1)
                                    .truncationMode(.middle)
                                Text("\(dateText(backup.modifiedAt))  ·  \(sizeText(backup.byteSize))")
                                    .font(.system(size: 9))
                                    .foregroundStyle(.secondary)
                            }
                            Spacer()
                        }
                        .padding(.vertical, 3)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                }
                .listStyle(.inset)
            }

            Divider()

            if !statusError.isEmpty {
                Text(statusError)
                    .font(.system(size: 10))
                    .foregroundStyle(.red)
                    .textSelection(.enabled)
            }

            HStack(alignment: .bottom, spacing: 12) {
                VStack(alignment: .leading, spacing: 6) {
                    UDaSectionTitle("恢复方式")
                    Picker("", selection: $mode) {
                        ForEach(UDaBackupRestoreMode.allCases) { item in
                            Text(item.displayName).tag(item)
                        }
                    }
                    .pickerStyle(.segmented)
                    .labelsHidden()
                    .frame(width: 260)
                    Text(modeDescription)
                        .font(.system(size: 9))
                        .foregroundStyle(.secondary)
                }
                Spacer()
                Button(restoring ? "恢复中…" : "开始恢复", action: beginRestore)
                    .buttonStyle(.borderedProminent)
                    .tint(UDaTheme.accent)
                    .disabled(selectedID == nil || restoring)
            }
        }
        .padding(16)
        .frame(width: 620, height: 480)
        .onAppear { load() }
        .confirmationDialog(
            "覆盖当前项目？",
            isPresented: $showingOverwriteConfirm
        ) {
            Button("覆盖并要求先备份", role: .destructive) { performRestore() }
            Button("取消", role: .cancel) {}
        } message: {
            Text("当前项目的本地文件会被云端备份替换。应用会先自动备份一次当前项目，但仍建议你先确认备份目的地可用。")
        }
    }

    private var modeDescription: String {
        if mode == .overwrite {
            return "覆盖前会先自动备份当前项目；恢复失败会回滚。这是高级操作。"
        }
        return "新副本放到 ~/Documents/UDaInk，名称冲突会自动加序号。"
    }

    private var selectedBackup: UDaRemoteBackup? {
        guard let selectedID else { return nil }
        return backups.first { $0.id == selectedID }
    }

    private func load() {
        guard !loading else { return }
        loading = true
        statusError = ""
        Task {
            do {
                let list = try await app.listCurrentProjectBackups()
                backups = list
                if !list.contains(where: { $0.id == selectedID }) {
                    selectedID = list.first?.id
                }
            } catch {
                statusError = "读取备份列表失败：\(error.localizedDescription)"
                backups = []
            }
            loading = false
        }
    }

    private func beginRestore() {
        guard selectedBackup != nil else { return }
        if mode == .overwrite {
            showingOverwriteConfirm = true
        } else {
            performRestore()
        }
    }

    private func performRestore() {
        guard let backup = selectedBackup, !restoring else { return }
        restoring = true
        statusError = ""
        Task {
            do {
                _ = try await app.restoreCurrentProject(from: backup, mode: mode)
                dismiss()
            } catch {
                statusError = "恢复失败：\(error.localizedDescription)"
            }
            restoring = false
        }
    }

    private func dateText(_ date: Date) -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "zh_CN")
        formatter.dateFormat = "yyyy-MM-dd HH:mm"
        return formatter.string(from: date)
    }

    private func sizeText(_ size: Int64) -> String {
        ByteCountFormatter.string(fromByteCount: size, countStyle: .file)
    }
}
