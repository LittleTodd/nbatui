import AppKit
import SwiftUI

@main
struct NbaTuiMenuBarApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate
    @State private var model = MenubarModel()

    var body: some Scene {
        MenuBarExtra {
            MenuBarPanel(model: model)
        } label: {
            MenuBarLabel(model: model)
        }
        .menuBarExtraStyle(.window)
    }
}

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    private var rightClickMonitor: Any?

    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.accessory)
        AppFontRegistry.registerBundledFonts()
        installStatusItemRightClickMonitor()
    }

    func applicationWillTerminate(_ notification: Notification) {
        if let rightClickMonitor {
            NSEvent.removeMonitor(rightClickMonitor)
            self.rightClickMonitor = nil
        }
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        false
    }

    private func installStatusItemRightClickMonitor() {
        rightClickMonitor = NSEvent.addLocalMonitorForEvents(matching: [.rightMouseDown]) { [weak self] event in
            let handled = MainActor.assumeIsolated {
                guard let self,
                      let window = event.window,
                      window.className.contains("NSStatusBarWindow") else {
                    return false
                }
                self.showStatusItemContextMenu(in: window)
                return true
            }
            return handled ? nil : event
        }
    }

    private var appVersionDisplay: String {
        let shortVersion = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String
        let trimmed = shortVersion?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        return trimmed.isEmpty ? "Dev" : "v\(trimmed)"
    }

    private func showStatusItemContextMenu(in statusBarWindow: NSWindow) {
        let l10n = L10n(AppLanguage.storedOrSystem)
        let menu = NSMenu()

        let versionItem = NSMenuItem(
            title: l10n.versionMenuItem(appVersionDisplay),
            action: #selector(showVersionInfo),
            keyEquivalent: ""
        )
        versionItem.target = self
        menu.addItem(versionItem)

        menu.addItem(.separator())

        let quitItem = NSMenuItem(
            title: l10n.t("Quit NBA Bar", "退出 NBA Bar"),
            action: #selector(quitApplication),
            keyEquivalent: "q"
        )
        quitItem.target = self
        menu.addItem(quitItem)

        if let contentView = statusBarWindow.contentView {
            menu.popUp(positioning: nil, at: NSPoint(x: 0, y: 0), in: contentView)
        }
    }

    @objc private func showVersionInfo() {
        let l10n = L10n(AppLanguage.storedOrSystem)
        let shortVersion = (Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String) ?? "Dev"
        let buildNumber = (Bundle.main.infoDictionary?["CFBundleVersion"] as? String) ?? "1"
        let appName = (Bundle.main.infoDictionary?["CFBundleDisplayName"] as? String) ?? "NBA Bar"

        let alert = NSAlert()
        alert.messageText = appName
        alert.informativeText = l10n.versionAlertBody(version: shortVersion, build: buildNumber)
        alert.alertStyle = .informational
        alert.addButton(withTitle: l10n.t("OK", "好"))
        alert.addButton(withTitle: l10n.t("Copy Version", "复制版本号"))

        NSApp.activate(ignoringOtherApps: true)
        let response = alert.runModal()
        if response == .alertSecondButtonReturn {
            let pasteboard = NSPasteboard.general
            pasteboard.clearContents()
            pasteboard.setString("v\(shortVersion)", forType: .string)
        }
    }

    @objc private func quitApplication() {
        NSApp.terminate(nil)
    }
}
