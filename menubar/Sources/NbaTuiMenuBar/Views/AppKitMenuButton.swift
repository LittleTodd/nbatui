import AppKit
import SwiftUI

struct AppKitMenuItem {
    let title: String
    let isEnabled: @MainActor () -> Bool
    let isChecked: @MainActor () -> Bool
    let keyEquivalent: String
    let action: @MainActor () -> Void

    init(
        title: String,
        isEnabled: @escaping @MainActor () -> Bool = { true },
        isChecked: @escaping @MainActor () -> Bool = { false },
        keyEquivalent: String = "",
        action: @escaping @MainActor () -> Void
    ) {
        self.title = title
        self.isEnabled = isEnabled
        self.isChecked = isChecked
        self.keyEquivalent = keyEquivalent
        self.action = action
    }
}

enum AppKitMenuEntry {
    case item(AppKitMenuItem)
    case separator
}

struct AppKitMenuButton: NSViewRepresentable {
    let entries: [AppKitMenuEntry]

    func makeCoordinator() -> Coordinator {
        Coordinator(entries: entries)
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
        context.coordinator.entries = entries
    }

    @MainActor
    final class Coordinator: NSObject {
        var entries: [AppKitMenuEntry]
        private var currentActions: [@MainActor () -> Void] = []

        init(entries: [AppKitMenuEntry]) {
            self.entries = entries
        }

        @objc func handleClick(_ sender: NSButton) {
            let menu = NSMenu()
            menu.autoenablesItems = false
            currentActions.removeAll()

            for entry in entries {
                switch entry {
                case .separator:
                    menu.addItem(.separator())
                case let .item(command):
                    let index = currentActions.count
                    currentActions.append(command.action)

                    let menuItem = NSMenuItem(
                        title: command.title,
                        action: #selector(triggerItem(_:)),
                        keyEquivalent: command.keyEquivalent
                    )
                    menuItem.target = self
                    menuItem.tag = index
                    menuItem.isEnabled = command.isEnabled()
                    menuItem.state = command.isChecked() ? .on : .off
                    menu.addItem(menuItem)
                }
            }

            menu.popUp(positioning: nil, at: NSPoint(x: 0, y: sender.bounds.height + 4), in: sender)
        }

        @objc private func triggerItem(_ sender: NSMenuItem) {
            let index = sender.tag
            guard currentActions.indices.contains(index) else { return }
            currentActions[index]()
        }
    }
}
