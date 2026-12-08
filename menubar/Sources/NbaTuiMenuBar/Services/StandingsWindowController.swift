import AppKit
import SwiftUI

@MainActor
final class StandingsWindowController {
    static let shared = StandingsWindowController()

    private var window: NSWindow?

    private init() {}

    func show(model: MenubarModel) {
        if let existing = window {
            existing.contentViewController = NSHostingController(rootView: StandingsView(model: model))
            NSApp.activate(ignoringOtherApps: true)
            existing.makeKeyAndOrderFront(nil)
            return
        }

        let hostingController = NSHostingController(rootView: StandingsView(model: model))
        let newWindow = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 448, height: 560),
            styleMask: [.titled, .closable, .fullSizeContentView],
            backing: .buffered,
            defer: false
        )
        newWindow.title = "NBA Standings"
        newWindow.titleVisibility = .hidden
        newWindow.titlebarAppearsTransparent = true
        newWindow.isMovableByWindowBackground = true
        newWindow.isReleasedWhenClosed = false
        newWindow.backgroundColor = .clear
        newWindow.isOpaque = false
        newWindow.contentViewController = hostingController
        newWindow.center()

        self.window = newWindow
        NSApp.activate(ignoringOtherApps: true)
        newWindow.makeKeyAndOrderFront(nil)
    }
}
