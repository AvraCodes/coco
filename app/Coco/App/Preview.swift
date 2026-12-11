#if DEBUG
    import AppKit
    import CocoCore
    import SwiftUI

    /// `Coco --preview [names] [--dark]`: each surface as a real on-screen window over the desktop, with demo data.
    /// Offscreen renders can't draw Liquid Glass, and `screencapture -l` drops the backdrop glass samples, so the
    /// windows sit over a copy of the desktop picture and are captured by region. Prints
    /// `PREVIEW <name> <windowNumber> <x>,<y>,<w>,<h>` per window (for `screencapture -R`); quit it when done.
    /// Names (comma-separated): popover, alert, ledger, settings, card, injection, otp, command, confirm. Default: all.
    /// `--backdrop <image>` swaps the desktop picture for another, so review captures stay comparable.
    @MainActor
    enum Preview {
        /// One surface: its size, how to put its top-left corner somewhere, and its window once shown.
        private struct Surface {
            let size: CGSize
            let place: (NSPoint) -> Void
            let window: () -> NSWindow?
        }

        /// Kept alive for the life of the preview.
        private static var retained: [AnyObject] = []

        static func run(only: Set<String>, dark: Bool, backdrop picture: URL?) async {
            NSApp.appearance = NSAppearance(named: dark ? .darkAqua : .aqua)
            let model = await Snapshot.demoModel()
            // A click on the menu bar item gives the real popover the keyboard; stand in for that click.
            // Panels stay as in the app: Coco inactive, the panel key.
            if !only.isDisjoint(with: ["popover", "alert", "ledger", "settings"]) || only.isEmpty { NSApp.activate() }
            let all = ["popover", "alert", "ledger", "settings", "card", "injection", "otp", "command", "confirm"]
            guard let main = NSScreen.main else { return }
            let screen = main.visibleFrame
            backdrop(main, picture: picture)
            // Columns from the top-left corner, wrapping when a column runs out of room.
            var x = screen.minX + 40, y = screen.maxY - 30, column: CGFloat = 0
            var shown: [(String, Surface)] = []
            for name in all where only.isEmpty || only.contains(name) {
                guard let surface = surface(name, model: model) else { continue }
                if y - surface.size.height < screen.minY + 20, column > 0 { x += column + 40; y = screen.maxY - 30; column = 0 }
                surface.place(NSPoint(x: x, y: y))
                y -= surface.size.height + 40
                column = max(column, surface.size.width)
                shown.append((name, surface))
            }
            try? await Task.sleep(for: .seconds(1))
            for (name, surface) in shown {
                guard let window = surface.window() else { continue }
                // screencapture wants top-left-origin points.
                let f = window.frame
                let rect = [f.minX, main.frame.maxY - f.maxY, f.width, f.height].map { String(Int($0)) }.joined(separator: ",")
                print("PREVIEW \(name) \(window.windowNumber) \(rect)")
            }
            fflush(stdout)
        }

        private static func surface(_ name: String, model: AppModel) -> Surface? {
            let scam = model.alerts.first { $0.message.id == "demo-2" }
            let injection = model.alerts.first { $0.message.id == "demo-6" }
            switch name {
            case "popover": return popover(.home, model: model)
            case "alert": return scam.map { popover(.alert(id: $0.id), model: model) }
            case "ledger": return popover(.ledger, model: model)
            case "settings": return popover(.settings, model: model)
            case "card": return scam.map { panel(ScamCardView(alert: $0, onDismiss: {}, onOpen: {}).environment(model), width: 360) }
            case "injection":
                return injection.map { panel(ScamCardView(alert: $0, onDismiss: {}, onOpen: {}).environment(model), width: 360) }
            case "otp": return model.latestOTP.map { panel(OTPToastView(code: $0.code, onDone: {}), width: 280) }
            case "command": return panel(CommandBarView(command: CommandModel(app: model), close: {}), width: 440)
            case "confirm":
                let sample = OutboundMessage(channel: .imessage, handle: "+91 98765 43210", body: "I'll be late, home by 9 pm.")
                let sheet = ConfirmSheet(name: "Mom", message: sample, back: {}, cancel: {}, send: {})
                return panel(Snapshot.commandPanel(sheet), width: 440)
            default: return nil
            }
        }

        /// The desktop picture, full screen under the surfaces, so the glass has the real desktop to sample.
        private static func backdrop(_ screen: NSScreen, picture: URL?) {
            let window = NSWindow(contentRect: screen.frame, styleMask: [.borderless], backing: .buffered, defer: false)
            window.level = .floating
            let view = NSView()
            view.wantsLayer = true
            view.layer?.contentsGravity = .resizeAspectFill
            view.layer?.contents = (picture ?? NSWorkspace.shared.desktopImageURL(for: screen)).flatMap { NSImage(contentsOf: $0) }
            window.contentView = view
            window.orderFrontRegardless()
            retained.append(window)
        }

        /// Made key, as the command bar always is and the card and toast are under the pointer. Only one window can be
        /// key, so preview one panel per run to see its key state.
        private static func panel(_ view: some View, width: CGFloat) -> Surface {
            let panel = FloatingPanel(rootView: view, width: width)
            retained.append(panel)
            return Surface(size: panel.frame.size, place: {
                panel.present(topLeft: $0)
                panel.makeKey()
            }, window: { panel })
        }

        /// A real NSPopover (so the system popover glass draws), anchored to a clear stand-in for the menu bar item.
        private static func popover(_ page: PopoverView.Page, model: AppModel) -> Surface {
            let popover = NSPopover()
            popover.behavior = .applicationDefined
            popover.contentViewController = NSHostingController(rootView: PopoverView(model: model, page: page).environment(model))
            let size = popover.contentViewController?.view.fittingSize ?? CGSize(width: 320, height: 400)
            let anchor = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 20, height: 1), styleMask: [.borderless],
                                  backing: .buffered, defer: false)
            anchor.backgroundColor = .clear
            anchor.isOpaque = false
            anchor.level = .statusBar
            retained += [popover, anchor]
            return Surface(size: CGSize(width: size.width, height: size.height + 20), place: { topLeft in
                anchor.setFrameTopLeftPoint(NSPoint(x: topLeft.x + size.width / 2 - 10, y: topLeft.y))
                anchor.orderFrontRegardless()
                guard let view = anchor.contentView else { return }
                popover.show(relativeTo: view.bounds, of: view, preferredEdge: .minY)
                popover.contentViewController?.view.window?.makeKey()
            }, window: { popover.contentViewController?.view.window })
        }
    }
#endif
