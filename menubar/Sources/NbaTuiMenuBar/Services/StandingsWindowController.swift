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

    private var panel: NSPanel?
    private weak var attachedAnchorWindow: NSWindow?
    private let presentationState = StandingsPresentationState()
    private var animationTask: Task<Void, Never>?
    private var anchorObservers: [NSObjectProtocol] = []

    private let panelWidth: CGFloat = 404
    private let panelMaxHeight: CGFloat = 560

    private init() {}

    var isVisible: Bool {
        panel?.isVisible == true && presentationState.isPresented
    }

    var visibleFrame: NSRect? {
        guard isVisible, let panel else { return nil }
        return panel.frame
    }

    func owns(_ window: NSWindow) -> Bool {
        window === panel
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

        let resolvedAnchor = anchorWindow ?? model.resolvedMainPanelWindow()
        let targetFrame = resolvedFrame(below: resolvedAnchor)
        let rootView = StandingsView(
            model: model,
            presentationState: presentationState,
            maxHeight: panelMaxHeight,
            onClose: { [weak self] in
                self?.closeAnimated()
            },
            onSelectTeam: { [weak self] entry, globalRowRect in
                guard let self else { return }
                let screenRect = self.convertSwiftUIRectToScreen(globalRowRect)
                model.openTeamHub(
                    standing: entry,
                    anchorWindow: self.panel,
                    anchorScreenRect: screenRect
                )
            }
        )

        let activePanel: NSPanel
        if let existing = panel {
            detachFromAnchor()
            existing.contentViewController = NSHostingController(rootView: rootView)
            existing.setFrame(targetFrame, display: true)
            activePanel = existing
        } else {
            let hostingController = NSHostingController(rootView: rootView)
            let newPanel = NSPanel(
                contentRect: targetFrame,
                styleMask: [.borderless, .nonactivatingPanel],
                backing: .buffered,
                defer: false
            )
            newPanel.becomesKeyOnlyIfNeeded = true
            newPanel.hidesOnDeactivate = false
            newPanel.isFloatingPanel = true
            newPanel.isMovableByWindowBackground = true
            newPanel.isReleasedWhenClosed = false
            newPanel.backgroundColor = .clear
            newPanel.isOpaque = false
            newPanel.hasShadow = false
            newPanel.level = resolvedAnchor?.level ?? .popUpMenu
            newPanel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
            newPanel.contentViewController = hostingController
            newPanel.setFrame(targetFrame, display: true)

            self.panel = newPanel
            activePanel = newPanel
        }

        if let resolvedAnchor {
            activePanel.level = resolvedAnchor.level
            resolvedAnchor.addChildWindow(activePanel, ordered: .above)
            attachedAnchorWindow = resolvedAnchor
            observeAnchorWindow(resolvedAnchor)
        }

        activePanel.orderFront(nil)

        animationTask = Task { @MainActor [weak self] in
            await Task.yield()
            guard let self, !Task.isCancelled else { return }
            withAnimation(.spring(response: 0.30, dampingFraction: 0.86)) {
                self.presentationState.isPresented = true
            }
        }
    }

    func closeAnimated() {
        guard let panel, panel.isVisible else { return }
        animationTask?.cancel()

        withAnimation(.easeIn(duration: 0.18)) {
            presentationState.isPresented = false
        }

        animationTask = Task { @MainActor [weak self] in
            try? await Task.sleep(for: .milliseconds(190))
            guard let self, !Task.isCancelled, !self.presentationState.isPresented else { return }
            self.detachFromAnchor()
            self.panel?.orderOut(nil)
        }
    }

    func closeImmediately() {
        animationTask?.cancel()
        animationTask = nil
        presentationState.isPresented = false
        detachFromAnchor()
        panel?.orderOut(nil)
    }

    private func observeAnchorWindow(_ anchorWindow: NSWindow) {
        clearAnchorObservers()

        let center = NotificationCenter.default
        let willClose = center.addObserver(
            forName: NSWindow.willCloseNotification,
            object: anchorWindow,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor [weak self] in
                self?.closeImmediately()
            }
        }

        let didResignApp = center.addObserver(
            forName: NSApplication.didResignActiveNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor [weak self] in
                self?.closeImmediately()
            }
        }

        let didResizeAnchor = center.addObserver(
            forName: NSWindow.didResizeNotification,
            object: anchorWindow,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor [weak self] in
                self?.closeAnimated()
            }
        }

        anchorObservers = [willClose, didResignApp, didResizeAnchor]
    }

    private func clearAnchorObservers() {
        for observer in anchorObservers {
            NotificationCenter.default.removeObserver(observer)
        }
        anchorObservers.removeAll()
    }

    private func detachFromAnchor() {
        clearAnchorObservers()
        if let anchor = attachedAnchorWindow, let panel {
            anchor.removeChildWindow(panel)
        }
        attachedAnchorWindow = nil
    }

    private func convertSwiftUIRectToScreen(_ swiftUIRect: CGRect) -> NSRect? {
        guard let panel, !swiftUIRect.isEmpty else { return nil }
        let contentHeight = panel.contentView?.bounds.height ?? panel.frame.height
        let inWindow = NSRect(
            x: swiftUIRect.minX,
            y: contentHeight - swiftUIRect.maxY,
            width: swiftUIRect.width,
            height: swiftUIRect.height
        )
        return panel.convertToScreen(inWindow)
    }

    private func resolvedFrame(below anchorWindow: NSWindow?) -> NSRect {
        guard let anchorFrame = anchorWindow?.frame else {
            if let screenFrame = NSScreen.main?.visibleFrame {
                let x = screenFrame.midX - panelWidth / 2
                let y = screenFrame.midY - panelMaxHeight / 2
                return NSRect(x: x, y: y, width: panelWidth, height: panelMaxHeight)
            }
            return NSRect(x: 0, y: 0, width: panelWidth, height: panelMaxHeight)
        }

        let screenFrame = (anchorWindow?.screen ?? NSScreen.main)?.visibleFrame
            ?? NSRect(x: 0, y: 0, width: 1440, height: 900)

        let rawX = anchorFrame.midX - panelWidth / 2
        let minX = screenFrame.minX + 8
        let maxX = max(minX, screenFrame.maxX - panelWidth - 8)
        let clampedX = min(max(rawX, minX), maxX)

        let gap: CGFloat = 6
        let rawY = anchorFrame.minY - gap - panelMaxHeight
        let clampedY = max(screenFrame.minY + 8, rawY)

        return NSRect(x: clampedX, y: clampedY, width: panelWidth, height: panelMaxHeight)
    }
}
