import SwiftUI
import AppKit
import UniformTypeIdentifiers
import UDaInkPromptCore

/// 设置 → 备份与同步。包含目的地、恢复密钥、邮件和云端恢复入口。
public struct UDaBackupSettingsView: View {
    @EnvironmentObject private var app: UDaAppState

    @State private var backup = UDaBackupSettings()
    @State private var smtp = UDaSMTPMailSettings()
    @State private var webDAVPassword = ""
    @State private var smtpPassword = ""
    @State private var loaded = false
    @State private var status = ""
    @State private var testing = false
    @State private var saving = false

    @State private var keyString = ""
    @State private var qrImageData: Data?
    @State private var showingImportKey = false
    @State private var importKeyText = ""
    @State private var showingRestore = false
    @State private var sendingMail = false
    @State private var lastAutoHost: String?
    @State private var lastAutoPort: Int?
    @State private var lastAutoEncryption: UDaSMTPEncryption?
    @State private var lastAutoUsername: String?
    @State private var lastAutoRecipient: String?

    public init() {}

    public var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                header
                destinationSection
                automationSection
                recoveryKeySection
                smtpSection
                actionSection
                if !status.isEmpty {
                    Text(status)
                        .font(.system(size: 11))
                        .foregroundStyle(.secondary)
                        .textSelection(.enabled)
                }
                Spacer(minLength: 16)
            }
            .padding(18)
        }
        .frame(width: 820, height: 560)
        .onAppear { load() }
        .sheet(isPresented: $showingImportKey) {
            importKeySheet
        }
        .sheet(isPresented: $showingRestore) {
            UDaBackupRestoreSheet().environmentObject(app)
        }
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 5) {
            Text("备份与同步")
                .font(.system(size: 20, weight: .semibold, design: .serif))
            Text("备份是单向的：手动或启动时写入云端；恢复必须由你手动选择。备份包始终 AES-256-GCM 加密。")
                .font(.system(size: 10))
                .foregroundStyle(.secondary)
        }
    }

    // MARK: - 目的地

    private var destinationSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            UDaSectionTitle("备份目的地")
            Toggle("启用备份", isOn: $backup.isEnabled)
                .font(.system(size: 11))
            Picker("", selection: $backup.destination) {
                ForEach(UDaBackupDestinationKind.allCases) { kind in
                    Text(kind.displayName).tag(kind)
                }
            }
            .pickerStyle(.segmented)
            .labelsHidden()
            .frame(maxWidth: 360)

            if backup.destination == .localFolder {
                HStack(spacing: 8) {
                    TextField("坚果云等网盘同步的本地文件夹", text: $backup.localFolderPath)
                        .textFieldStyle(.roundedBorder)
                        .font(.system(size: 11, design: .monospaced))
                    Button("选择…") { chooseLocalFolder() }
                        .controlSize(.small)
                }
                Text("应用不会调用网盘账号；你只需选择网盘客户端已经同步到本机的文件夹。备份会放在其下的 \(UDaBackupNaming.rootFolderName)/ 子目录。")
                    .font(.system(size: 9))
                    .foregroundStyle(.secondary)
            } else {
                webDAVEditor
            }

            HStack(spacing: 8) {
                Button(testing ? "测试中…" : "测试连接") { testConnection() }
                    .controlSize(.small)
                    .disabled(testing)
                Text(backup.hasDestinationAddress ? "目的地已填写" : "尚未填写完整")
                    .font(.system(size: 9))
                    .foregroundStyle(.secondary)
            }
        }
        .padding(12)
        .background(UDaTheme.panel.opacity(0.35), in: RoundedRectangle(cornerRadius: 8))
    }

    private var webDAVEditor: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Button("坚果云预设") {
                    backup.webDAV.serverURL = "https://dav.jianguoyun.com/dav/"
                    backup.webDAV.basePath = UDaBackupNaming.rootFolderName
                }
                .controlSize(.small)
                Text("坚果云需在网页端开启 WebDAV 并使用应用密码")
                    .font(.system(size: 9))
                    .foregroundStyle(.secondary)
            }
            HStack(spacing: 8) {
                Text("服务器")
                    .font(.system(size: 10))
                    .foregroundStyle(.secondary)
                    .frame(width: 58, alignment: .leading)
                TextField("https://dav.jianguoyun.com/dav/", text: $backup.webDAV.serverURL)
                    .textFieldStyle(.roundedBorder)
                    .font(.system(size: 11, design: .monospaced))
            }
            HStack(spacing: 8) {
                Text("账号")
                    .font(.system(size: 10))
                    .foregroundStyle(.secondary)
                    .frame(width: 58, alignment: .leading)
                TextField("坚果云登录邮箱", text: $backup.webDAV.username)
                    .textFieldStyle(.roundedBorder)
                    .font(.system(size: 11))
                SecureField("应用密码（留空保持不变）", text: $webDAVPassword)
                    .textFieldStyle(.roundedBorder)
                    .font(.system(size: 11))
            }
            HStack(spacing: 8) {
                Text("目录")
                    .font(.system(size: 10))
                    .foregroundStyle(.secondary)
                    .frame(width: 58, alignment: .leading)
                TextField(UDaBackupNaming.rootFolderName, text: $backup.webDAV.basePath)
                    .textFieldStyle(.roundedBorder)
                    .font(.system(size: 11, design: .monospaced))
                Button("清除密码") {
                    app.clearWebDAVPassword()
                    webDAVPassword = ""
                    status = "WebDAV 密码已清除"
                }
                .controlSize(.small)
            }
        }
    }

    // MARK: - 自动备份与保留

    private var automationSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            UDaSectionTitle("自动备份")
            Toggle("应用启动并恢复最近项目时自动备份一次", isOn: $backup.autoBackupOnLaunch)
                .font(.system(size: 11))
            Text("只触发一次：应用启动后恢复的项目。手动打开其他项目不会自动备份。")
                .font(.system(size: 9))
                .foregroundStyle(.secondary)
            HStack(spacing: 8) {
                Text("每个项目保留最近")
                    .font(.system(size: 10))
                    .foregroundStyle(.secondary)
                TextField("30", value: $backup.retentionCount, format: .number)
                    .textFieldStyle(.roundedBorder)
                    .frame(width: 56)
                    .font(.system(size: 11, design: .monospaced))
                Text("份备份；超出后删除应用创建的最旧备份。")
                    .font(.system(size: 10))
                    .foregroundStyle(.secondary)
            }
        }
        .padding(12)
        .background(UDaTheme.panel.opacity(0.35), in: RoundedRectangle(cornerRadius: 8))
    }

    // MARK: - 恢复密钥

    private var recoveryKeySection: some View {
        VStack(alignment: .leading, spacing: 10) {
            UDaSectionTitle("恢复密钥")
            Text("所有加密备份共用一把全局 AES-256 密钥。密钥只保存在本机钥匙串；换机恢复时必须先导出或从邮箱找回。")
                .font(.system(size: 10))
                .foregroundStyle(.secondary)

            HStack(spacing: 8) {
                Button("生成 / 显示密钥") {
                    generateAndShowKey()
                }
                .controlSize(.small)
                Button("复制密钥") { copyKey() }
                    .controlSize(.small)
                    .disabled(keyString.isEmpty)
                Button("保存 .txt") { saveKeyText() }
                    .controlSize(.small)
                    .disabled(keyString.isEmpty)
                Button("保存二维码") { saveKeyQRCode() }
                    .controlSize(.small)
                    .disabled(qrImageData == nil && keyString.isEmpty)
                Button("导入恢复密钥") {
                    importKeyText = ""
                    showingImportKey = true
                }
                .controlSize(.small)
            }

            if !keyString.isEmpty {
                Text(keyString)
                    .font(.system(size: 10, design: .monospaced))
                    .textSelection(.enabled)
                    .padding(8)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(UDaTheme.paper.opacity(0.5), in: RoundedRectangle(cornerRadius: 6))
            }

            if let data = qrImageData, let image = NSImage(data: data) {
                HStack(alignment: .top, spacing: 12) {
                    Image(nsImage: image)
                        .interpolation(.none)
                        .resizable()
                        .scaledToFit()
                        .frame(width: 112, height: 112)
                        .background(Color.white, in: RoundedRectangle(cornerRadius: 6))
                    VStack(alignment: .leading, spacing: 4) {
                        Text("二维码包含同一把恢复密钥")
                            .font(.system(size: 9))
                            .foregroundStyle(.secondary)
                        Text("扫码后可离线保存；也可以发到自己的固定邮箱。")
                            .font(.system(size: 9))
                            .foregroundStyle(.secondary)
                    }
                }
            }
        }
        .padding(12)
        .background(UDaTheme.panel.opacity(0.35), in: RoundedRectangle(cornerRadius: 8))
    }

    // MARK: - 邮件

    private var smtpSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            UDaSectionTitle("恢复密钥邮件")
            Text("选择发送方式：系统邮件客户端会打开默认邮件 App 的草稿；SMTP 由应用直接发送。首次生成密钥只在 SMTP 直发时自动发送一次。")
                .font(.system(size: 10))
                .foregroundStyle(.secondary)

            Picker("", selection: $smtp.deliveryMethod) {
                ForEach(UDaMailDeliveryMethod.allCases) { method in
                    Text(method.displayName).tag(method)
                }
            }
            .pickerStyle(.segmented)
            .labelsHidden()
            .frame(maxWidth: 340)

            Text(smtp.deliveryMethod.summary)
                .font(.system(size: 9))
                .foregroundStyle(.secondary)

            if smtp.deliveryMethod == .systemClient {
                systemMailEditor
            } else {
                smtpEditor
            }

            HStack(spacing: 8) {
                Button(sendingMail ? "处理中…" : "发送恢复密钥到邮箱") { sendKeyEmail() }
                    .controlSize(.small)
                    .disabled(sendingMail || !smtp.isConfiguredForDelivery || keyString.isEmpty)
                Text(mailActionHint)
                    .font(.system(size: 9))
                    .foregroundStyle(.secondary)
            }
        }
        .padding(12)
        .background(UDaTheme.panel.opacity(0.35), in: RoundedRectangle(cornerRadius: 8))
        .onChange(of: smtp.senderAddress) { _, newValue in
            applySMTPAutofill(for: newValue)
        }
        .onChange(of: smtp.deliveryMethod) { _, newValue in
            if newValue == .smtp {
                applySMTPStarterDefaultsIfNeeded()
                primeAutoFillTracking()
            } else {
                fillSystemMailRecipientIfNeeded()
            }
        }
    }

    private var systemMailEditor: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 8) {
                Text("收件")
                    .font(.system(size: 10))
                    .foregroundStyle(.secondary)
                    .frame(width: 58, alignment: .leading)
                TextField("你自己的固定收件邮箱", text: $smtp.recipientAddress)
                    .textFieldStyle(.roundedBorder)
                    .font(.system(size: 11))
            }
            Text("发件账号使用系统邮件 App 当前账号；正文、.txt 和二维码会自动带进草稿，请在邮件 App 里确认发送。如果系统邮件 App 尚未添加账户，会先弹出添加账户。")
                .font(.system(size: 9))
                .foregroundStyle(.secondary)
        }
    }

    private var smtpEditor: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("填写发件邮箱后，会自动补全服务器、端口、加密方式、账号和收件人；QQ/163 请使用授权码作为密码。")
                .font(.system(size: 9))
                .foregroundStyle(.secondary)

            HStack(spacing: 8) {
                Text("SMTP")
                    .font(.system(size: 10))
                    .foregroundStyle(.secondary)
                    .frame(width: 58, alignment: .leading)
                TextField("smtp.qq.com", text: $smtp.host)
                    .textFieldStyle(.roundedBorder)
                    .font(.system(size: 11, design: .monospaced))
                TextField("端口", value: $smtp.port, format: .number)
                    .textFieldStyle(.roundedBorder)
                    .frame(width: 56)
                    .font(.system(size: 11, design: .monospaced))
                Picker("", selection: $smtp.encryption) {
                    ForEach(UDaSMTPEncryption.allCases) { encryption in
                        Text(encryption.displayName).tag(encryption)
                    }
                }
                .labelsHidden()
                .frame(width: 170)
                .controlSize(.small)
            }

            HStack(spacing: 8) {
                Text("账号")
                    .font(.system(size: 10))
                    .foregroundStyle(.secondary)
                    .frame(width: 58, alignment: .leading)
                TextField("通常与发件邮箱相同", text: $smtp.username)
                    .textFieldStyle(.roundedBorder)
                    .font(.system(size: 11))
                SecureField("SMTP 密码 / 授权码（留空保持不变）", text: $smtpPassword)
                    .textFieldStyle(.roundedBorder)
                    .font(.system(size: 11))
                Button("清除密码") {
                    app.clearSMTPPassword()
                    smtpPassword = ""
                    status = "SMTP 密码已清除"
                }
                .controlSize(.small)
            }

            HStack(spacing: 8) {
                Text("发件")
                    .font(.system(size: 10))
                    .foregroundStyle(.secondary)
                    .frame(width: 58, alignment: .leading)
                TextField("你的邮箱地址", text: $smtp.senderAddress)
                    .textFieldStyle(.roundedBorder)
                    .font(.system(size: 11))
                Text("收件")
                    .font(.system(size: 10))
                    .foregroundStyle(.secondary)
                    .frame(width: 32, alignment: .leading)
                TextField("固定收件邮箱", text: $smtp.recipientAddress)
                    .textFieldStyle(.roundedBorder)
                    .font(.system(size: 11))
            }

            if let preset = UDaSMTPProviderPreset.matching(email: smtp.senderAddress) {
                Text("已识别 \(preset.displayName)：\(preset.passwordHint)")
                    .font(.system(size: 9))
                    .foregroundStyle(.secondary)
            } else if !smtp.senderAddress.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                Text("未识别该邮箱服务商，请手动填写服务器和端口。")
                    .font(.system(size: 9))
                    .foregroundStyle(.secondary)
            }
        }
    }

    private var mailActionHint: String {
        if keyString.isEmpty { return "请先生成恢复密钥" }
        if !smtp.isConfiguredForDelivery {
            return smtp.deliveryMethod == .systemClient ? "请填写收件邮箱" : "请先填写完整 SMTP 配置"
        }
        return smtp.deliveryMethod == .systemClient
            ? "会打开邮件 App 草稿，不会自动发送"
            : "会发送正文 + .txt + 二维码附件"
    }

    private func applySMTPStarterDefaultsIfNeeded() {
        guard smtp.deliveryMethod == .smtp,
              smtp.host.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        else { return }
        let preset = UDaSMTPProviderPreset.qq
        var updated = smtp
        updated.host = preset.host
        updated.port = preset.port
        updated.encryption = preset.encryption
        smtp = updated
        lastAutoHost = preset.host
        lastAutoPort = preset.port
        lastAutoEncryption = preset.encryption
    }

    private func fillSystemMailRecipientIfNeeded() {
        guard smtp.deliveryMethod == .systemClient,
              smtp.recipientAddress.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        else { return }
        let sender = smtp.senderAddress.trimmingCharacters(in: .whitespacesAndNewlines)
        if sender.contains("@") {
            smtp.recipientAddress = sender
        }
    }

    /// 把已保存的 SMTP 值标记为「上次自动填入」，这样用户改发件邮箱时，
    /// 旧服务商的服务器/端口/账号能被正确替换，而不是被当成用户手动设置保留下来。
    private func primeAutoFillTracking() {
        guard smtp.deliveryMethod == .smtp else { return }
        if let preset = UDaSMTPProviderPreset.all.first(where: { $0.host == smtp.host }) {
            lastAutoHost = preset.host
            if smtp.port == preset.port { lastAutoPort = preset.port }
            if smtp.encryption == preset.encryption { lastAutoEncryption = preset.encryption }
        }
        let sender = smtp.senderAddress.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !sender.isEmpty else { return }
        if smtp.username == sender { lastAutoUsername = sender }
        if smtp.recipientAddress == sender { lastAutoRecipient = sender }
    }

    private func applySMTPAutofill(for email: String) {
        guard email.contains("@") else { return }
        var updated = smtp
        guard let preset = UDaSMTPProviderPreset.matching(email: email) else {
            // 不认识的服务商不保留上一个服务商的地址，避免把 QQ 默认值误用到其他邮箱。
            if updated.host == lastAutoHost {
                updated.host = ""
                lastAutoHost = nil
            }
            if updated.username == lastAutoUsername {
                updated.username = ""
                lastAutoUsername = nil
            }
            if updated.recipientAddress == lastAutoRecipient {
                updated.recipientAddress = ""
                lastAutoRecipient = nil
            }
            smtp = updated
            return
        }
        let trimmed = email.trimmingCharacters(in: .whitespacesAndNewlines)

        if updated.host.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || updated.host == lastAutoHost {
            updated.host = preset.host
        }
        if updated.port == 465 || updated.port == lastAutoPort {
            updated.port = preset.port
        }
        if updated.encryption == .ssl || updated.encryption == lastAutoEncryption {
            updated.encryption = preset.encryption
        }
        if updated.username.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || updated.username == lastAutoUsername {
            updated.username = trimmed
        }
        if updated.recipientAddress.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || updated.recipientAddress == lastAutoRecipient {
            updated.recipientAddress = trimmed
        }
        smtp = updated

        lastAutoHost = preset.host
        lastAutoPort = preset.port
        lastAutoEncryption = preset.encryption
        lastAutoUsername = trimmed
        lastAutoRecipient = trimmed
    }

    // MARK: - 操作

    private var actionSection: some View {
        HStack(spacing: 10) {
            Button("立即备份当前项目") {
                Task {
                    await app.backupCurrentProject()
                    if let notice = app.backupNotice {
                        status = notice
                        app.backupNotice = nil
                    } else if let error = app.errorMessage {
                        status = "备份失败：\(error)"
                    } else {
                        status = "备份请求已提交"
                    }
                }
            }
            .controlSize(.small)
            .disabled(app.document == nil || app.isBackupRunning)
            Button("从云端拉取…") { showingRestore = true }
                .controlSize(.small)
                .disabled(app.document == nil)

            Spacer()

            Button(saving ? "保存中…" : "保存备份设置") { saveSettings() }
                .controlSize(.small)
                .buttonStyle(.borderedProminent)
                .tint(UDaTheme.accent)
                .disabled(saving)
        }
        .padding(12)
        .background(UDaTheme.panel.opacity(0.5), in: RoundedRectangle(cornerRadius: 8))
    }

    // MARK: - 动作实现

    private func load() {
        guard !loaded else { return }
        backup = app.settings.backupConfiguration
        smtp = app.settings.smtpConfiguration
        if smtp.deliveryMethod == .smtp {
            applySMTPStarterDefaultsIfNeeded()
            primeAutoFillTracking()
        } else {
            fillSystemMailRecipientIfNeeded()
        }
        loaded = true
    }

    @discardableResult
    private func saveSettings() -> Bool {
        guard !saving else { return false }
        saving = true
        defer { saving = false }
        do {
            try app.saveBackupSettings(
                backup,
                smtp: smtp,
                webDAVPassword: webDAVPassword,
                smtpPassword: smtpPassword
            )
            webDAVPassword = ""
            smtpPassword = ""
            status = "备份设置已保存。"
            return true
        } catch {
            status = "保存失败：\(error.localizedDescription)"
            return false
        }
    }

    private func testConnection() {
        guard !testing else { return }
        testing = true
        status = "正在测试备份连接…"
        Task {
            do {
                try await app.testBackupConnection(config: backup, webDAVPassword: webDAVPassword)
                status = "备份目的地连接成功。"
            } catch {
                status = "连接失败：\(error.localizedDescription)"
            }
            testing = false
        }
    }

    private func chooseLocalFolder() {
        let panel = NSOpenPanel()
        panel.title = "选择网盘同步文件夹"
        panel.prompt = "选择"
        panel.canChooseFiles = false
        panel.canChooseDirectories = true
        panel.canCreateDirectories = true
        panel.allowsMultipleSelection = false
        if panel.runModal() == .OK, let url = panel.url {
            backup.localFolderPath = url.path
            backup.isEnabled = true
        }
    }

    private func refreshKeyDisplay(_ value: String) {
        keyString = value
        qrImageData = UDaBackupQRCode.pngData(for: value)
    }

    private func generateAndShowKey() {
        do {
            let result = try app.ensureBackupRecoveryKey()
            refreshKeyDisplay(result.keyString)
            status = result.isNew ? "已生成新的全局恢复密钥。" : "已读取恢复密钥。"
            if result.isNew && smtp.deliveryMethod == .smtp && smtp.isConfigured {
                guard saveSettings() else { return }
                Task { try? await app.sendBackupRecoveryKeyEmail(keyString: result.keyString) }
            }
        } catch {
            status = "读取恢复密钥失败：\(error.localizedDescription)"
        }
    }

    private func copyKey() {
        guard !keyString.isEmpty else { return }
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(keyString, forType: .string)
        status = "恢复密钥已复制到剪贴板。"
    }

    private func saveKeyText() {
        guard !keyString.isEmpty else { return }
        let panel = NSSavePanel()
        panel.title = "保存恢复密钥"
        panel.nameFieldStringValue = "UDaInkPrompt-恢复密钥.txt"
        panel.allowedContentTypes = [.plainText]
        if panel.runModal() == .OK, let url = panel.url {
            do {
                try app.exportBackupRecoveryKeyText(keyString, to: url)
                status = "恢复密钥已保存到 \(url.path)"
            } catch {
                status = "保存失败：\(error.localizedDescription)"
            }
        }
    }

    private func saveKeyQRCode() {
        do {
            if qrImageData == nil {
                refreshKeyDisplay(try app.currentBackupRecoveryKeyString())
            }
            guard let data = qrImageData else { throw UDaBackupFlowError.noKey }
            let panel = NSSavePanel()
            panel.title = "保存恢复密钥二维码"
            panel.nameFieldStringValue = "UDaInkPrompt-恢复密钥.png"
            panel.allowedContentTypes = [.png]
            if panel.runModal() == .OK, let url = panel.url {
                try data.write(to: url, options: .atomic)
                status = "二维码已保存到 \(url.path)"
            }
        } catch {
            status = "保存二维码失败：\(error.localizedDescription)"
        }
    }

    private func sendKeyEmail() {
        guard !sendingMail else { return }
        guard saveSettings() else { return }
        sendingMail = true
        status = "正在发送恢复密钥邮件…"
        Task {
            do {
                let result = try await app.sendBackupRecoveryKeyEmail(keyString: keyString.isEmpty ? nil : keyString)
                switch result {
                case .sent:
                    status = "恢复密钥邮件已发送到 \(smtp.recipientAddress)"
                case .composedDraft:
                    status = "已打开系统邮件草稿，请在邮件 App 中确认发送。"
                }
            } catch {
                status = "邮件发送失败：\(error.localizedDescription)"
            }
            sendingMail = false
        }
    }

    private var importKeySheet: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("导入恢复密钥")
                .font(.system(size: 18, weight: .semibold, design: .serif))
            Text("粘贴另一台机器导出的恢复密钥。导入后会覆盖本机当前恢复密钥；旧密钥加密的备份将无法再解密。")
                .font(.system(size: 10))
                .foregroundStyle(.secondary)
            TextEditor(text: $importKeyText)
                .font(.system(size: 12, design: .monospaced))
                .frame(width: 520, height: 90)
                .border(UDaTheme.panel)
            HStack {
                Spacer()
                Button("取消") { showingImportKey = false }
                Button("导入") {
                    do {
                        let key = try app.importBackupRecoveryKey(importKeyText)
                        refreshKeyDisplay(key)
                        showingImportKey = false
                        status = "恢复密钥已导入。"
                    } catch {
                        status = "导入失败：\(error.localizedDescription)"
                    }
                }
                .buttonStyle(.borderedProminent)
                .tint(UDaTheme.accent)
                .disabled(importKeyText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            }
        }
        .padding(18)
    }
}
