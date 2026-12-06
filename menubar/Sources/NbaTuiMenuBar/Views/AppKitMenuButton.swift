import AppKit
import SwiftUI

struct AppKitMenuButton: NSViewRepresentable {
    let showingSettings: Bool
    let onRefresh: () -> Void
    let onToggleSettings: () -> Void
    let onOpenTui: () -> Void
    let onQuit: () -> Void

    func makeCoordinator() -> Coordinator {
        Coordinator(
            showingSettings: showingSettings,
            onRefresh: onRefresh,
            onToggleSettings: onToggleSettings,
            onOpenTui: onOpenTui,
            onQuit: onQuit
        )
    }

    func makeNSView(context: Context) -> NSButton {
        let button = NSButton(frame: NSRect(x: 0, y: 0, width: 28, height: 28))
        button.isBordered = false
        button.bezelStyle = .regularSquare
        button.image = NSImage(systemSymbolName: "ellipsis", accessibilityDescription: "More options")
        button.imagePosition = .imageOnly
        button.contentTintColor = .labelColor
        button.target = context.coordinator
        button.action = #selector(Coordinator.handleClick(_:))
        return button
    }

    func updateNSView(_ nsView: NSButton, context: Context) {
        context.coordinator.showingSettings = showingSettings
        context.coordinator.onRefresh = onRefresh
        context.coordinator.onToggleSettings = onToggleSettings
        context.coordinator.onOpenTui = onOpenTui
        context.coordinator.onQuit = onQuit
    }

    @MainActor
    final class Coordinator: NSObject {
        var showingSettings: Bool
        var onRefresh: () -> Void
        var onToggleSettings: () -> Void
        var onOpenTui: () -> Void
        var onQuit: () -> Void

        init(
            showingSettings: Bool,
            onRefresh: @escaping () -> Void,
            onToggleSettings: @escaping () -> Void,
            onOpenTui: @escaping () -> Void,
            onQuit: @escaping () -> Void
        ) {
            self.showingSettings = showingSettings
            self.onRefresh = onRefresh
            self.onToggleSettings = onToggleSettings
            self.onOpenTui = onOpenTui
            self.onQuit = onQuit
        }

        @objc func handleClick(_ sender: NSButton) {
            let menu = NSMenu()

            let refreshItem = NSMenuItem(
                title: "Refresh",
                action: #selector(triggerRefresh),
                keyEquivalent: "r"
            )
            refreshItem.target = self
            menu.addItem(refreshItem)

            let settingsTitle = showingSettings ? "Back to Games" : "Settings"
            let settingsItem = NSMenuItem(
                title: settingsTitle,
                action: #selector(triggerToggleSettings),
                keyEquivalent: ","
            )
            settingsItem.target = self
            menu.addItem(settingsItem)

            menu.addItem(.separator())

            let openTuiItem = NSMenuItem(
                title: "Open nbatui",
                action: #selector(triggerOpenTui),
                keyEquivalent: "o"
            )
            openTuiItem.target = self
            menu.addItem(openTuiItem)

            menu.addItem(.separator())

            let quitItem = NSMenuItem(
                title: "Quit",
                action: #selector(triggerQuit),
                keyEquivalent: "q"
            )
            quitItem.target = self
            menu.addItem(quitItem)

            menu.popUp(positioning: nil, at: NSPoint(x: 0, y: sender.bounds.height + 4), in: sender)
        }

        @objc private func triggerRefresh() {
            onRefresh()
        }

        @objc private func triggerToggleSettings() {
            onToggleSettings()
        }

        @objc private func triggerOpenTui() {
            onOpenTui()
        }

        @objc private func triggerQuit() {
            onQuit()
        }
    }
}
