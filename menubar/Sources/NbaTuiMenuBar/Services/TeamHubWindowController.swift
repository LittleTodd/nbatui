import AppKit
import Observation
import SwiftUI

@Observable
@MainActor
final class TeamHubPresentationState {
    var isPresented: Bool = false
}

@MainActor
final class TeamHubWindowController {
    static let shared = TeamHubWindowController()

    private var panel: NSPanel?
    private weak var attachedAnchorWindow: NSWindow?
    private weak var model: MenubarModel?
    private var anchorRelativeRect: NSRect?
    private let presentationState = TeamHubPresentationState()
    private var animationTask: Task<Void, Never>?
    private var outsideClickTask: Task<Void, Never>?
    private var anchorObservers: [NSObjectProtocol] = []
    private var eventMonitor: Any?
    private var openGeneration: Int = 0

    let panelWidth: CGFloat = 198
    let panelHeight: CGFloat = 268

    private init() {}

    var isVisible: Bool {
        panel?.isVisible == true && presentationState.isPresented
    }

    var visibleFrame: NSRect? {
        guard panel?.isVisible == true, let panel else { return nil }
        return panel.frame
    }

    func show(model: MenubarModel, anchorWindow: NSWindow?, anchorScreenRect: NSRect? = nil) {
        animationTask?.cancel()
        animationTask = nil
        outsideClickTask?.cancel()
        outsideClickTask = nil
        openGeneration &+= 1

        self.model = model

        let resolvedAnchor = anchorWindow ?? model.mainPanelWindow
        if let resolvedAnchor, let anchorScreenRect {
            anchorRelativeRect = resolvedAnchor.convertFromScreen(anchorScreenRect)
        } else {
            anchorRelativeRect = nil
        }

        let targetFrame = resolvedFrame(beside: resolvedAnchor, anchorScreenRect: anchorScreenRect)

        if let panel, panel.isVisible {
            if attachedAnchorWindow !== resolvedAnchor, let resolvedAnchor {
                detachFromAnchor()
                attach(panel: panel, to: resolvedAnchor)
            }
            if panel.frame != targetFrame {
                NSAnimationContext.runAnimationGroup { context in
                    context.duration = 0.16
                    context.timingFunction = CAMediaTimingFunction(name: .easeOut)
                    panel.animator().setFrame(targetFrame, display: true)
                }
            }
            presentationState.isPresented = true
            panel.orderFront(nil)
            installEventMonitorIfNeeded()
            return
        }

        presentationState.isPresented = false

        let rootView = TeamHubView(
            model: model,
            presentationState: presentationState,
            panelWidth: panelWidth,
            panelHeight: panelHeight,
            onClose: { [weak self] in
                self?.closeAnimated()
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
            attach(panel: activePanel, to: resolvedAnchor)
        }

        activePanel.orderFront(nil)
        installEventMonitorIfNeeded()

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
        outsideClickTask?.cancel()
        outsideClickTask = nil

        withAnimation(.easeIn(duration: 0.18)) {
            presentationState.isPresented = false
        }

        animationTask = Task { @MainActor [weak self] in
            try? await Task.sleep(for: .milliseconds(190))
            guard let self, !Task.isCancelled, !self.presentationState.isPresented else { return }
            self.finishClose()
        }
    }

    func closeImmediately() {
        animationTask?.cancel()
        animationTask = nil
        outsideClickTask?.cancel()
        outsideClickTask = nil
        presentationState.isPresented = false
        finishClose()
    }

    func noteTeamSelection() {
        openGeneration &+= 1
        outsideClickTask?.cancel()
        outsideClickTask = nil
        if panel?.isVisible == true {
            animationTask?.cancel()
            animationTask = nil
        }
    }

    private func finishClose() {
        removeEventMonitor()
        detachFromAnchor()
        panel?.orderOut(nil)
        model?.handleTeamHubDidClose()
    }

    private func attach(panel: NSPanel, to anchorWindow: NSWindow) {
        panel.level = anchorWindow.level
        anchorWindow.addChildWindow(panel, ordered: .above)
        attachedAnchorWindow = anchorWindow
        observeAnchorWindow(anchorWindow)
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

        let didMoveAnchor = center.addObserver(
            forName: NSWindow.didMoveNotification,
            object: anchorWindow,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor [weak self] in
                self?.repositionIfNeeded()
            }
        }

        let didResizeAnchor = center.addObserver(
            forName: NSWindow.didResizeNotification,
            object: anchorWindow,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor [weak self] in
                self?.repositionIfNeeded()
            }
        }

        anchorObservers = [willClose, didResignApp, didMoveAnchor, didResizeAnchor]
    }

    private func repositionIfNeeded() {
        guard let panel, panel.isVisible else { return }
        let currentScreenRect: NSRect? = {
            guard let anchor = attachedAnchorWindow, let relative = anchorRelativeRect else { return nil }
            return anchor.convertToScreen(relative)
        }()
        let frame = resolvedFrame(beside: attachedAnchorWindow, anchorScreenRect: currentScreenRect)
        panel.setFrame(frame, display: true)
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

    private func installEventMonitorIfNeeded() {
        guard eventMonitor == nil else { return }
        eventMonitor = NSEvent.addLocalMonitorForEvents(matching: [.leftMouseDown, .keyDown]) { [weak self] event in
            let consumed = MainActor.assumeIsolated {
                self?.handleLocalEvent(event) ?? false
            }
            return consumed ? nil : event
        }
    }

    private func removeEventMonitor() {
        if let eventMonitor {
            NSEvent.removeMonitor(eventMonitor)
            self.eventMonitor = nil
        }
    }

    private func handleLocalEvent(_ event: NSEvent) -> Bool {
        guard panel?.isVisible == true else { return false }

        if event.type == .keyDown, event.keyCode == 53 {
            closeAnimated()
            return true
        }

        guard event.type == .leftMouseDown else { return false }
        if event.window === panel {
            return false
        }

        scheduleOutsideClickDismiss()
        return false
    }

    private func scheduleOutsideClickDismiss() {
        outsideClickTask?.cancel()
        let generation = openGeneration
        outsideClickTask = Task { @MainActor [weak self] in
            try? await Task.sleep(for: .milliseconds(240))
            guard let self, !Task.isCancelled else { return }
            guard generation == self.openGeneration else { return }
            guard self.panel?.isVisible == true else { return }
            self.closeAnimated()
        }
    }

    private func resolvedFrame(beside anchorWindow: NSWindow?, anchorScreenRect: NSRect?) -> NSRect {
        let width = panelWidth
        let height = panelHeight
        let gap: CGFloat = 8
        let inset: CGFloat = 8

        let referenceFrame = anchorWindow?.frame ?? StandingsWindowController.shared.visibleFrame
        let screen = (anchorWindow?.screen ?? NSScreen.main)?.visibleFrame
            ?? NSRect(x: 0, y: 0, width: 1440, height: 900)

        guard let referenceFrame else {
            let x = screen.midX - width / 2
            let y = screen.midY - height / 2
            return NSRect(x: x, y: y, width: width, height: height)
        }

        // Prefer the left side of the Standings row (closest to the team name column).
        let leftX = referenceFrame.minX - gap - width
        let rightX = referenceFrame.maxX + gap
        let fitsLeft = leftX >= screen.minX + inset
        let fitsRight = rightX + width <= screen.maxX - inset

        let rawX: CGFloat
        if fitsLeft {
            rawX = leftX
        } else if fitsRight {
            rawX = rightX
        } else {
            let leftSpace = referenceFrame.minX - screen.minX
            let rightSpace = screen.maxX - referenceFrame.maxX
            rawX = leftSpace >= rightSpace ? leftX : rightX
        }

        let minX = screen.minX + inset
        let maxX = max(minX, screen.maxX - width - inset)
        let clampedX = min(max(rawX, minX), maxX)

        // Vertically align the compact hero band right beside the clicked team row.
        let rawY: CGFloat
        if let rowRect = anchorScreenRect {
            rawY = rowRect.midY - (height - 42)
        } else {
            rawY = referenceFrame.maxY - height
        }
        let minY = screen.minY + inset
        let maxY = max(minY, screen.maxY - height - inset)
        let clampedY = min(max(rawY, minY), maxY)

        return NSRect(x: clampedX, y: clampedY, width: width, height: height)
    }
}
