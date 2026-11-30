import SwiftUI
import AppKit
import UDaInkPromptUI

@main
struct UDaInkPromptApplication: App {
    @NSApplicationDelegateAdaptor(UDaAppDelegate.self) private var appDelegate
    @StateObject private var appState = UDaAppState()

    init() {
        let application = NSApplication.shared
        application.setActivationPolicy(.regular)
    }

    var body: some Scene {
        WindowGroup("UDaInkPrompt") {
            UDaWorkbenchView()
                .environmentObject(appState)
                .onAppear {
                    NSApp.setActivationPolicy(.regular)
                    NSApp.activate(ignoringOtherApps: true)
                }
        }
        .commands {
            CommandGroup(replacing: .newItem) {
                Button("新建作品…") {
                    NotificationCenter.default.post(name: .udaNewProjectRequested, object: nil)
                }
                .keyboardShortcut("n", modifiers: .command)

                Button("打开项目…") {
                    NotificationCenter.default.post(name: .udaOpenProjectRequested, object: nil)
                }
                .keyboardShortcut("o", modifiers: .command)
            }
            CommandGroup(after: .saveItem) {
                Button("保存项目") {
                    NotificationCenter.default.post(name: .udaSaveRequested, object: nil)
                }
                .keyboardShortcut("s", modifiers: .command)

                Divider()

                Button("导出…") {
                    NotificationCenter.default.post(name: .udaExportRequested, object: nil)
                }
                .keyboardShortcut("e", modifiers: .command)

                Divider()

                Button("立即备份") {
                    NotificationCenter.default.post(name: .udaBackupRequested, object: nil)
                }
                .keyboardShortcut("b", modifiers: [.command, .shift])

                Button("从云端恢复…") {
                    NotificationCenter.default.post(name: .udaRestoreRequested, object: nil)
                }
            }
        }

        Settings {
            UDaSettingsView()
                .environmentObject(appState)
        }
    }
}

final class UDaAppDelegate: NSObject, NSApplicationDelegate {
    func applicationDidFinishLaunching(_ notification: Notification) {
        NSLog("UDaInkPrompt applicationDidFinishLaunching")
        NSApp.setActivationPolicy(.regular)
        NSApp.activate(ignoringOtherApps: true)
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        true
    }
}
