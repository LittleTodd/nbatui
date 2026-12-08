import AppKit
import Observation
import SwiftUI

@Observable
@MainActor
final class StandingsPresentationState {
    var isPresented: Bool = false
}

@MainActor
final class StandingsWindowController {
    static let shared = StandingsWindowController()

    private var window: NSWindow?
    private let presentationState = StandingsPresentationState()
    private var animationTask: Task<Void, Never>?

    private let windowWidth: CGFloat = 448
    private let windowHeight: CGFloat = 602

    private init() {}

    var isVisible: Bool {
        window?.isVisible == true && presentationState.isPresented
    }

    func toggle(model: MenubarModel, anchorWindow: NSWindow?) {
        if isVisible {
            closeAnimated()
        } else {
            show(model: model, anchorWindow: anchorWindow)
        }
    }

    func show(model: MenubarModel, anchorWindow: NSWindow?) {
        animationTask?.cancel()
        animationTask = nil

        presentationState.isPresented = false

        let targetFrame = resolvedFrame(below: anchorWindow)
        let rootView = StandingsView(
            model: model,
            presentationState: presentationState,
            onClose: { [weak self] in
                self?.closeAnimated()
            }
        )

        if let existing = window {
            existing.contentViewController = NSHostingController(rootView: rootView)
            existing.setFrame(targetFrame, display: true)
            NSApp.activate(ignoringOtherApps: true)
            existing.makeKeyAndOrderFront(nil)
        } else {
            let hostingController = NSHostingController(rootView: rootView)
            let newWindow = NSWindow(
                contentRect: targetFrame,
                styleMask: [.titled, .closable, .fullSizeContentView],
                backing: .buffered,
                defer: false
            )
            newWindow.title = "NBA Standings"
            newWindow.titleVisibility = .hidden
            newWindow.titlebarAppearsTransparent = true
            newWindow.standardWindowButton(.closeButton)?.isHidden = true
            newWindow.standardWindowButton(.miniaturizeButton)?.isHidden = true
            newWindow.standardWindowButton(.zoomButton)?.isHidden = true
            newWindow.isMovableByWindowBackground = true
            newWindow.isReleasedWhenClosed = false
            newWindow.backgroundColor = .clear
            newWindow.isOpaque = false
            newWindow.hasShadow = false
            newWindow.level = anchorWindow?.level ?? .floating
            newWindow.contentViewController = hostingController
            newWindow.setFrame(targetFrame, display: true)

            self.window = newWindow
            NSApp.activate(ignoringOtherApps: true)
            newWindow.makeKeyAndOrderFront(nil)
        }

        animationTask = Task { @MainActor [weak self] in
            await Task.yield()
            guard let self, !Task.isCancelled else { return }
            withAnimation(.spring(response: 0.30, dampingFraction: 0.86)) {
                self.presentationState.isPresented = true
            }
        }
    }

    func closeAnimated() {
        guard let window, window.isVisible else { return }
        animationTask?.cancel()

        withAnimation(.easeIn(duration: 0.18)) {
            presentationState.isPresented = false
        }

        animationTask = Task { @MainActor [weak self] in
            try? await Task.sleep(for: .milliseconds(190))
            guard let self, !Task.isCancelled, !self.presentationState.isPresented else { return }
            self.window?.orderOut(nil)
        }
    }

    private func resolvedFrame(below anchorWindow: NSWindow?) -> NSRect {
        guard let anchorFrame = anchorWindow?.frame else {
            if let screenFrame = NSScreen.main?.visibleFrame {
                let x = screenFrame.midX - windowWidth / 2
                let y = screenFrame.midY - windowHeight / 2
                return NSRect(x: x, y: y, width: windowWidth, height: windowHeight)
            }
            return NSRect(x: 0, y: 0, width: windowWidth, height: windowHeight)
        }

        let screenFrame = (anchorWindow?.screen ?? NSScreen.main)?.visibleFrame
            ?? NSRect(x: 0, y: 0, width: 1440, height: 900)

        let rawX = anchorFrame.midX - windowWidth / 2
        let minX = screenFrame.minX + 8
        let maxX = max(minX, screenFrame.maxX - windowWidth - 8)
        let clampedX = min(max(rawX, minX), maxX)

        let gap: CGFloat = 6
        let rawY = anchorFrame.minY - gap - windowHeight
        let clampedY = max(screenFrame.minY + 8, rawY)

        return NSRect(x: clampedX, y: clampedY, width: windowWidth, height: windowHeight)
    }
}
