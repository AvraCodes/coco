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

    init(model: AppModel) {
        self.model = model
        super.init()
        configureButton()
        popover.behavior = .transient
        popover.animates = true
        popover.delegate = self
        popover.contentViewController = NSHostingController(rootView: PopoverView(
            model: model,
            openLedger: {},
            openCommand: { [weak self] in self?.showCommandBar() }
        ).environment(model))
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
        if popover.isShown {
            popover.performClose(nil)
        } else if let button = item.button {
            hideCard()
            popover.show(relativeTo: button.bounds, of: button, preferredEdge: .minY)
            popover.contentViewController?.view.window?.makeKey()
        }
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
        let view = ScamCardView(alert: alert, onDismiss: { [weak self] safe in
            self?.model.dismiss(alert, markedSafe: safe)
            self?.hideCard()
        }, onOpen: { [weak self] in
            self?.hideCard()
            self?.toggle()
        })
        .environment(model)
        let panel = FloatingPanel(rootView: view, width: 360)
        panel.present(topLeft: anchorPoint(width: 360))
        cardPanel = panel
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
        toastPanel?.dismiss()
        let panel = FloatingPanel(rootView: OTPToastView(code: code, onDone: { [weak self] in
            self?.toastPanel?.dismiss()
            self?.toastPanel = nil
        }), width: 280)
        let y = cardPanel == nil ? 0 : 230
        let p = anchorPoint(width: 280)
        panel.present(topLeft: NSPoint(x: p.x, y: p.y - CGFloat(y)))
        toastPanel = panel
        toastDismiss?.cancel()
        toastDismiss = Task { [weak self] in
            try? await Task.sleep(for: .seconds(8))
            guard !Task.isCancelled, let panel = self?.toastPanel, !panel.isMouseInside else { return }
            panel.dismiss()
            self?.toastPanel = nil
        }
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
        let host = NSHostingView(rootView: rootView.frame(width: width).fixedSize(horizontal: false, vertical: true))
        host.sizingOptions = [.intrinsicContentSize]
        contentView = host
        setContentSize(host.fittingSize)
    }

    override var canBecomeKey: Bool { true }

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
