import AppKit
import CocoCore
import SwiftUI

/// Owns the menu bar item, its popover, and the floating scam card / OTP toast panels.
@MainActor
final class StatusItemController: NSObject, NSPopoverDelegate {
    private let model: AppModel
    private let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
    private let popover = NSPopover()
    private let dot = NSView()
    private var cardPanel: FloatingPanel?
    private var toastPanel: FloatingPanel?
    private var commandPanel: FloatingPanel?
    private lazy var command = CommandModel(app: model)
    private var cardDismiss: Task<Void, Never>?
    private var toastDismiss: Task<Void, Never>?
    private var toastGeneration = 0

    init(model: AppModel) {
        self.model = model
        super.init()
        configureButton()
        popover.behavior = .transient
        popover.animates = true
        popover.delegate = self
        model.onMoodChange = { [weak self] mood, scam in self?.render(mood: mood, scam: scam) }
        model.onScam = { [weak self] alert in self?.showCard(alert) }
        model.onOTP = { [weak self] code in self?.showToast(code) }
        render(mood: model.mood, scam: false)
    }

    private func configureButton() {
        guard let button = item.button else { return }
        button.target = self
        button.action = #selector(toggle)
        button.sendAction(on: [.leftMouseUp, .rightMouseUp])
        dot.wantsLayer = true
        dot.layer?.backgroundColor = NSColor.systemRed.cgColor
        dot.layer?.cornerRadius = 3
        dot.frame = NSRect(x: 16, y: 13, width: 6, height: 6)
        dot.isHidden = true
        button.addSubview(dot)
    }

    /// Menu bar art is a template image (macOS tints it); the only color is the red scam dot.
    private func render(mood: Mood, scam: Bool) {
        let renderer = ImageRenderer(content: CocoPet(mood: mood, monochrome: true, animated: false).frame(width: 18, height: 18))
        renderer.scale = NSScreen.main?.backingScaleFactor ?? 2
        if let image = renderer.nsImage {
            image.isTemplate = true
            item.button?.image = image
        }
        dot.isHidden = !scam
        item.button?.setAccessibilityLabel(scam ? "Coco, scam alert" : "Coco, \(mood == .sleeping ? "all quiet" : mood.rawValue)")
    }

    @objc private func toggle() {
        if popover.isShown { popover.performClose(nil) } else { showPopover() }
    }

    /// A fresh view on every open, so a closed popover never reopens on a stale page.
    private func showPopover(_ page: PopoverView.Page = .home) {
        guard let button = item.button else { return }
        hideCard()
        popover.contentViewController = NSHostingController(rootView: PopoverView(
            model: model,
            openCommand: { [weak self] in self?.showCommandBar() },
            page: page
        ).environment(model))
        popover.show(relativeTo: button.bounds, of: button, preferredEdge: .minY)
        popover.contentViewController?.view.window?.makeKey()
    }

    // MARK: Floating panels

    private func anchorPoint(width: CGFloat) -> NSPoint {
        guard let frame = item.button?.window?.frame, let screen = item.button?.window?.screen ?? NSScreen.main else {
            return NSPoint(x: 200, y: 200)
        }
        let x = min(max(frame.midX - width / 2, screen.visibleFrame.minX + 8), screen.visibleFrame.maxX - width - 8)
        return NSPoint(x: x, y: frame.minY - 8)
    }

    private func showCard(_ alert: Alert) {
        guard !popover.isShown else { return } // the popover already shows it
        hideCard()
        let view = ScamCardView(alert: alert, onDismiss: { [weak self] in
            self?.model.dismiss(alert)
            self?.hideCard()
        }, onOpen: { [weak self] in
            self?.showPopover(.alert(id: alert.id))
        })
        .environment(model)
        let panel = FloatingPanel(rootView: view, width: 360)
        panel.present(topLeft: anchorPoint(width: 360))
        cardPanel = panel
        placeToast()
        // Cards fold into the popover after 30 s; the dot and the pet keep the signal.
        cardDismiss = Task { [weak self] in
            try? await Task.sleep(for: .seconds(30))
            if !Task.isCancelled { self?.hideCard() }
        }
    }

    private func hideCard() {
        cardDismiss?.cancel()
        cardPanel?.dismiss()
        cardPanel = nil
        placeToast()
    }

    func showCommandBar() {
        popover.performClose(nil)
        commandPanel?.dismiss()
        command.reset()
        command.text = ""
        let view = CommandBarView(command: command, close: { [weak self] in self?.hideCommandBar() })
            // Each step has its own height; grow or shrink the panel to fit, top edge fixed.
            .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { [weak self] in self?.commandPanel?.fit(height: $0) }
        let panel = FloatingPanel(rootView: view, width: 440)
        panel.present(topLeft: anchorPoint(width: 440))
        panel.makeKey()
        commandPanel = panel
    }

    private func hideCommandBar() {
        command.reset()
        commandPanel?.dismiss()
        commandPanel = nil
    }

    private func showToast(_ code: OTPCode) {
        hideToast()
        toastGeneration += 1
        let generation = toastGeneration
        let panel = FloatingPanel(rootView: OTPToastView(code: code, onDone: { [weak self] in
            // Only this toast: a newer one may have replaced it during the post-copy delay.
            if self?.toastGeneration == generation { self?.hideToast() }
        }), width: 280)
        panel.present(topLeft: toastTopLeft())
        toastPanel = panel
        toastDismiss = Task { [weak self] in
            try? await Task.sleep(for: .seconds(8))
            while !Task.isCancelled, self?.toastPanel?.isMouseInside == true {
                try? await Task.sleep(for: .seconds(1))
            }
            if !Task.isCancelled { self?.hideToast() }
        }
    }

    private func hideToast() {
        toastDismiss?.cancel()
        toastPanel?.dismiss()
        toastPanel = nil
    }

    /// Under the scam card when one is showing (never on top of it), else under the menu bar item.
    private func toastTopLeft() -> NSPoint {
        let p = anchorPoint(width: 280)
        return NSPoint(x: p.x, y: cardPanel.map { $0.frame.minY - 8 } ?? p.y)
    }

    private func placeToast() {
        toastPanel?.setFrameTopLeftPoint(toastTopLeft())
    }
}

/// A borderless, non-activating panel: it never steals focus from what the user is doing.
final class FloatingPanel: NSPanel {
    init(rootView: some View, width: CGFloat) {
        super.init(contentRect: NSRect(x: 0, y: 0, width: width, height: 10),
                   styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: true)
        isFloatingPanel = true
        level = .statusBar
        collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .transient]
        backgroundColor = .clear
        isOpaque = false
        hasShadow = true
        isMovableByWindowBackground = false
        hidesOnDeactivate = false
        // Like a notification, it floats over whichever app is active: draw glass and controls in their active state.
        let host = NSHostingView(rootView: rootView.frame(width: width).fixedSize(horizontal: false, vertical: true)
            .environment(\.appearsActive, true))
        host.sizingOptions = [.intrinsicContentSize]
        contentView = host
        setContentSize(host.fittingSize)
        host.addTrackingArea(NSTrackingArea(rect: .zero, options: [.mouseEnteredAndExited, .activeAlways, .inVisibleRect],
                                            owner: self))
    }

    override var canBecomeKey: Bool { true }

    /// Key on hover, never on appear: a card must not take the keyboard from someone typing, but once the pointer is
    /// on it, Return / ⌘C work and the primary glass button shows its accent (macOS greys it in non-key windows).
    override func mouseEntered(with _: NSEvent) { makeKey() }

    var isMouseInside: Bool { frame.contains(NSEvent.mouseLocation) }

    func present(topLeft: NSPoint) {
        setFrameTopLeftPoint(topLeft)
        alphaValue = 0
        orderFrontRegardless()
        NSAnimationContext.runAnimationGroup { ctx in
            ctx.duration = NSWorkspace.shared.accessibilityDisplayShouldReduceMotion ? 0 : 0.22
            animator().alphaValue = 1
        }
    }

    /// Resizes to `height`, keeping the top edge where it is.
    func fit(height: CGFloat) {
        guard abs(frame.height - height) > 0.5 else { return }
        var target = frame
        target.origin.y = frame.maxY - height
        target.size.height = height
        NSAnimationContext.runAnimationGroup { ctx in
            ctx.duration = NSWorkspace.shared.accessibilityDisplayShouldReduceMotion ? 0 : 0.2
            ctx.allowsImplicitAnimation = true
            animator().setFrame(target, display: true)
        }
    }

    func dismiss() {
        NSAnimationContext.runAnimationGroup { ctx in
            ctx.duration = 0.18
            animator().alphaValue = 0
        } completionHandler: { [weak self] in
            MainActor.assumeIsolated { self?.orderOut(nil) }
        }
    }
}
