import Foundation
import UDaInkPromptCore

@MainActor
public extension UDaAppState {
    // MARK: - 启动自动备份

    /// 只在应用启动、恢复最近项目时触发一次；本次运行中手动打开的其他项目不触发。
    func scheduleLaunchBackupIfNeeded() {
        let config = settings.backupConfiguration
        guard document != nil,
              config.isEnabled,
              config.autoBackupOnLaunch,
              config.hasDestinationAddress
        else { return }
        launchBackupTask?.cancel()
        launchBackupTask = Task { [weak self] in
            try? await Task.sleep(nanoseconds: 600_000_000)
            guard !Task.isCancelled, let self else { return }
            await self.backupCurrentProject(auto: true)
        }
    }

    // MARK: - 手动备份

    func backupCurrentProject(auto: Bool = false) async {
        guard !isBackupRunning else { return }
        isBackupRunning = true
        backupNotice = nil
        defer { isBackupRunning = false }
        do {
            let result = try await performBackup(auto: auto)
            if auto {
                // 启动时自动备份成功不弹窗；如果首次密钥邮件失败，会留下提示。
            } else if let warning = backupNotice {
                backupNotice = "已备份到 \(result.providerName)：\(result.fileName)\n\(warning)"
            } else {
                backupNotice = "已备份到 \(result.providerName)：\(result.fileName)"
            }
        } catch {
            if auto {
                errorMessage = "启动自动备份失败：\(error.localizedDescription)"
            } else {
                errorMessage = error.localizedDescription
            }
        }
    }

    private func performBackup(auto: Bool) async throws -> UDaBackupResult {
        guard let document, let projectURL = document.url else {
            throw UDaBackupFlowError.noProject
        }
        let config = settings.backupConfiguration
        guard config.isEnabled else { throw UDaBackupFlowError.disabled }
        guard config.hasDestinationAddress else { throw UDaBackupFlowError.noDestination }

        saveNow()
        guard saveState == .saved else { throw UDaBackupFlowError.saveFailed }

        let provider = try makeBackupProvider(config)
        let keyTuple = try UDaBackupKeyStore.ensureKey()
        let result = try await UDaBackupService.createBackup(
            projectURL: projectURL,
            project: document.project,
            config: config,
            provider: provider,
            key: keyTuple.key
        )

        var updated = settings
        var updatedBackup = config
        updatedBackup.lastSuccessfulBackupAt = result.createdAt
        updatedBackup.isEnabled = true
        updated.backup = updatedBackup
        settings = updated
        try? settingsStore.save(updated)

        if keyTuple.isNew {
            await sendInitialKeyEmailIfPossible(keyString: keyTuple.keyString)
        }
        return result
    }

    // MARK: - 配置与连接

    func saveBackupSettings(
        _ backup: UDaBackupSettings,
        smtp: UDaSMTPMailSettings?,
        webDAVPassword: String?,
        smtpPassword: String?
    ) throws {
        if let webDAVPassword, !webDAVPassword.isEmpty {
            try UDaBackupKeychain.setSecret(webDAVPassword, account: UDaBackupKeychain.webDAVPasswordAccount)
        }
        if let smtpPassword, !smtpPassword.isEmpty {
            try UDaBackupKeychain.setSecret(smtpPassword, account: UDaBackupKeychain.smtpPasswordAccount)
        }
        var updated = settings
        updated.backup = backup
        if let smtp {
            updated.smtp = smtp
        }
        settings = updated
        try settingsStore.save(updated)
    }

    func testBackupConnection(
        config: UDaBackupSettings,
        webDAVPassword: String
    ) async throws {
        let provider: any UDaBackupProvider
        switch config.destination {
        case .localFolder:
            provider = try UDaLocalFolderBackupProvider(folderPath: config.localFolderPath)
        case .webDAV:
            let password = webDAVPassword.isEmpty
                ? (UDaBackupKeychain.secret(account: UDaBackupKeychain.webDAVPasswordAccount) ?? "")
                : webDAVPassword
            provider = try UDaWebDAVBackupProvider(settings: config.webDAV, password: password)
        }
        try await provider.testConnection()
    }

    func clearWebDAVPassword() {
        UDaBackupKeychain.deleteSecret(account: UDaBackupKeychain.webDAVPasswordAccount)
    }

    func clearSMTPPassword() {
        UDaBackupKeychain.deleteSecret(account: UDaBackupKeychain.smtpPasswordAccount)
    }

    // MARK: - 云端备份列表与恢复

    func listCurrentProjectBackups() async throws -> [UDaRemoteBackup] {
        guard let document else { throw UDaBackupFlowError.noProject }
        let config = settings.backupConfiguration
        guard config.isEnabled else { throw UDaBackupFlowError.disabled }
        guard config.hasDestinationAddress else { throw UDaBackupFlowError.noDestination }
        let provider = try makeBackupProvider(config)
        return try await UDaBackupService.listBackups(project: document.project, provider: provider)
    }

    func restoreCurrentProject(
        from backup: UDaRemoteBackup,
        mode: UDaBackupRestoreMode
    ) async throws -> UDaBackupRestoreResult {
        guard !isRestoreRunning else {
            throw UDaBackupFlowError.backupFailed("已有恢复任务正在运行。")
        }
        guard let document, let projectURL = document.url else {
            throw UDaBackupFlowError.noProject
        }
        isRestoreRunning = true
        defer { isRestoreRunning = false }

        let config = settings.backupConfiguration
        guard config.isEnabled, config.hasDestinationAddress else {
            throw UDaBackupFlowError.noDestination
        }
        let provider = try makeBackupProvider(config)
        guard let key = try UDaBackupKeyStore.loadKey() else {
            throw UDaBackupFlowError.noKey
        }

        saveNow()
        guard saveState == .saved else { throw UDaBackupFlowError.saveFailed }

        if mode == .overwrite {
            _ = try await performBackup(auto: false)
        }

        let result = try await UDaBackupService.restore(
            backup: backup,
            currentProject: document.project,
            currentProjectURL: projectURL,
            provider: provider,
            key: key,
            mode: mode,
            destinationParent: UDaProjectLocations.defaultProjectDirectory()
        )
        openProject(at: result.projectURL)
        backupNotice = mode == .overwrite
            ? "已用云端备份覆盖当前项目。"
            : "恢复完成，已打开新副本：\(result.projectURL.lastPathComponent)"
        return result
    }

    private func makeBackupProvider(_ config: UDaBackupSettings) throws -> any UDaBackupProvider {
        switch config.destination {
        case .localFolder:
            return try UDaLocalFolderBackupProvider(folderPath: config.localFolderPath)
        case .webDAV:
            guard let password = UDaBackupKeychain.secret(account: UDaBackupKeychain.webDAVPasswordAccount),
                  !password.isEmpty else {
                throw UDaBackupFlowError.webDAVPasswordMissing
            }
            return try UDaWebDAVBackupProvider(settings: config.webDAV, password: password)
        }
    }

    // MARK: - 恢复密钥导出与邮件

    func ensureBackupRecoveryKey() throws -> (keyString: String, isNew: Bool) {
        let result = try UDaBackupKeyStore.ensureKey()
        return (result.keyString, result.isNew)
    }

    func currentBackupRecoveryKeyString() throws -> String {
        guard let key = try UDaBackupKeyStore.loadKey() else {
            throw UDaBackupFlowError.noKey
        }
        return UDaBackupRecoveryKey.encode(key)
    }

    func importBackupRecoveryKey(_ text: String) throws -> String {
        let key = try UDaBackupKeyStore.importKey(text)
        return UDaBackupRecoveryKey.encode(key)
    }

    func exportBackupRecoveryKeyText(_ keyString: String, to url: URL) throws {
        let body = """
        UDaInkPrompt 备份恢复密钥
        ==========================

        \(keyString)

        使用说明：
        1. 这份密钥可以解密本机生成的所有 UDaInkPrompt 备份。
        2. 在新机器上打开 UDaInkPrompt → 设置 → 备份与同步 → 导入恢复密钥，粘贴上面的密钥。
        3. 请离线保存，不要发到公开群聊或公开仓库。丢失密钥后，加密备份无法恢复。

        导出时间：\(ISO8601DateFormatter().string(from: Date()))
        """
        try Data(body.utf8).write(to: url, options: .atomic)
    }

    func backupRecoveryKeyQRCodeData() throws -> Data {
        let keyString = try currentBackupRecoveryKeyString()
        guard let data = UDaBackupQRCode.pngData(for: keyString) else {
            throw UDaBackupFlowError.backupFailed("二维码生成失败。")
        }
        return data
    }

    func sendBackupRecoveryKeyEmail(keyString: String? = nil) async throws -> UDaMailDispatchResult {
        let key = try keyString ?? currentBackupRecoveryKeyString()
        let mailSettings = settings.smtpConfiguration

        switch mailSettings.deliveryMethod {
        case .systemClient:
            let recipient = mailSettings.recipientAddress.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !recipient.isEmpty else { throw UDaBackupFlowError.mailRecipientMissing }
            let mail = UDaRecoveryKeyMailContent.make(key: key)
            try UDaSystemMailComposer.shared.compose(mail, to: recipient)
            return .composedDraft

        case .smtp:
            guard mailSettings.isConfigured else { throw UDaBackupFlowError.smtpNotConfigured }
            guard let password = UDaBackupKeychain.secret(account: UDaBackupKeychain.smtpPasswordAccount),
                  !password.isEmpty else {
                throw UDaBackupFlowError.mailPasswordMissing
            }
            let mail = UDaRecoveryKeyMailContent.make(key: key)
            try await UDaSMTPMailer(settings: mailSettings, password: password).send(
                subject: mail.subject,
                body: mail.body,
                attachments: mail.attachments
            )

            var updated = settings
            var backup = updated.backupConfiguration
            backup.hasSentInitialKeyEmail = true
            updated.backup = backup
            settings = updated
            try? settingsStore.save(updated)
            return .sent
        }
    }

    private func sendInitialKeyEmailIfPossible(keyString: String) async {
        let backup = settings.backupConfiguration
        let mailSettings = settings.smtpConfiguration
        guard mailSettings.deliveryMethod == .smtp else { return }
        guard !backup.hasSentInitialKeyEmail else { return }
        guard mailSettings.isConfigured,
              UDaBackupKeychain.secret(account: UDaBackupKeychain.smtpPasswordAccount)?.isEmpty == false
        else { return }
        do {
            _ = try await sendBackupRecoveryKeyEmail(keyString: keyString)
        } catch {
            backupNotice = "备份成功，但恢复密钥邮件未发送：\(error.localizedDescription)"
        }
    }
}
