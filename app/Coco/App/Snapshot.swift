import AppKit
import CocoCore
import SwiftUI

/// `Coco --snapshot <dir>`: renders every surface to PNG (light + dark) from the demo inbox, offline.
/// Used for design review and the README. Materials render flatter than on screen.
@MainActor
enum Snapshot {
    static func run(to dir: URL) async {
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let model = AppModel(offline: true)
        if let url = Bundle.main.url(forResource: "demo-inbox", withExtension: "json"),
           let data = try? Data(contentsOf: url), let items = try? JSONDecoder().decode([RawMessage].self, from: data)
        {
            for m in items { await model.receive(m) }
        }
        for dark in [false, true] {
            let suffix = dark ? "dark" : "light"
            render(moods, width: 640, dark: dark, to: dir.appending(path: "pet-moods-\(suffix).png"))
            render(menuBar(dark: dark), width: 360, dark: dark, to: dir.appending(path: "menubar-\(suffix).png"))
            render(PopoverView(model: model, openLedger: {}).environment(model).background(popoverGround(dark)), width: 320, dark: dark,
                   to: dir.appending(path: "popover-\(suffix).png"))
            if let scam = model.alerts.first(where: { $0.message.id == "demo-2" }) {
                render(ScamCardView(alert: scam, onDismiss: { _ in }, onOpen: {}).environment(model).padding(12), width: 384,
                       dark: dark, to: dir.appending(path: "card-kyc-\(suffix).png"))
            }
            if let inj = model.alerts.first(where: { $0.message.id == "demo-4" }) {
                render(ScamCardView(alert: inj, onDismiss: { _ in }, onOpen: {}).environment(model).padding(12), width: 384,
                       dark: dark, to: dir.appending(path: "card-injection-\(suffix).png"))
            }
            if let otp = model.latestOTP {
                render(OTPToastView(code: otp.code, onDone: {}).padding(12), width: 304, dark: dark,
                       to: dir.appending(path: "otp-\(suffix).png"))
            }
            render(
                SettingsView(back: {}).environment(model).background(popoverGround(dark)),
                width: 320,
                dark: dark,
                to: dir.appending(path: "settings-\(suffix).png")
            )
            render(CommandBarView(command: CommandModel(app: model), close: {}), width: 440, dark: dark,
                   to: dir.appending(path: "command-\(suffix).png"))
            let sample = OutboundMessage(channel: .imessage, handle: "+91 98765 43210", body: "I'll be late, home by 9 pm.")
            render(commandPanel(ConfirmSheet(name: "Mom", message: sample, back: {}, cancel: {}, send: {})),
                   width: 440, dark: dark, to: dir.appending(path: "confirm-\(suffix).png"))
            let choices = [ContactChoice(name: "Mom", handle: "+91 98765 43210"), ContactChoice(name: "Mom", handle: "mom@icloud.com")]
            render(commandPanel(ContactPicker(choices: choices, pick: { _ in }, back: {}, cancel: {})),
                   width: 440, dark: dark, to: dir.appending(path: "command-pick-\(suffix).png"))
            render(
                LedgerView(back: {}).environment(model).frame(width: 320, height: 360).background(popoverGround(dark)),
                width: 320,
                dark: dark,
                to: dir.appending(path: "ledger-\(suffix).png")
            )
        }
        render(appIcon, width: 1024, dark: false, to: dir.appending(path: "appicon-1024.png"))
        print("snapshots written to \(dir.path)")
        NSApp.terminate(nil)
    }

    /// macOS icon grid: 824 pt rounded square centred on a 1024 canvas, Coco's face on warm paper.
    private static var appIcon: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 185, style: .continuous)
                .fill(LinearGradient(colors: [Color(red: 1, green: 0.957, blue: 0.898), Color(red: 0.984, green: 0.847, blue: 0.667)],
                                     startPoint: .top, endPoint: .bottom))
                .overlay(RoundedRectangle(cornerRadius: 185, style: .continuous).strokeBorder(.black.opacity(0.06), lineWidth: 2))
                .frame(width: 824, height: 824)
                .shadow(color: .black.opacity(0.22), radius: 18, y: 10)
            CocoPet(mood: .idle, animated: false).frame(width: 640, height: 640).offset(y: 20)
        }
        .frame(width: 1024, height: 1024)
    }

    private static var moods: some View {
        HStack(spacing: 20) {
            ForEach(Mood.allCases, id: \.self) { m in
                VStack(spacing: 6) {
                    CocoPet(mood: m, animated: false).frame(width: 84, height: 84)
                    Text(m.rawValue).font(.system(size: 11)).foregroundStyle(.secondary)
                }
            }
        }
        .padding(20)
        .background(.background)
    }

    /// A command-bar step in the panel chrome `CommandBarView` gives it.
    private static func commandPanel(_ step: some View) -> some View {
        step.font(.system(size: 13)).padding(.vertical, 10)
            .background(.regularMaterial, in: RoundedRectangle(cornerRadius: Theme.cardRadius, style: .continuous))
    }

    /// Stand-in for NSPopover's material, which an offscreen render doesn't draw.
    private static func popoverGround(_ dark: Bool) -> Color { dark ? Color(white: 0.17) : Color(white: 0.965) }

    private static func menuBar(dark: Bool) -> some View {
        HStack(spacing: 18) {
            ForEach(Mood.allCases, id: \.self) { m in
                // The real item is a template image that macOS tints; mimic that here.
                CocoPet(mood: m, monochrome: true, animated: false)
                    .frame(width: 18, height: 18)
                    .colorInvert()
                    .opacity(dark ? 1 : 0)
                    .background(CocoPet(mood: m, monochrome: true, animated: false).frame(width: 18, height: 18).opacity(dark ? 0 : 1))
            }
        }
        .padding(.horizontal, 16).padding(.vertical, 6)
        .frame(maxWidth: .infinity)
        .background(dark ? Color(white: 0.16) : Color(white: 0.93))
    }

    private static func render(_ view: some View, width: CGFloat, dark: Bool, to url: URL) {
        let host = NSHostingView(rootView: AnyView(view.frame(width: width).fixedSize(horizontal: false, vertical: true)))
        host.appearance = NSAppearance(named: dark ? .darkAqua : .aqua)
        let size = host.fittingSize
        let window = NSWindow(contentRect: NSRect(x: -20000, y: -20000, width: size.width, height: size.height),
                              styleMask: [.borderless], backing: .buffered, defer: false)
        window.appearance = NSAppearance(named: dark ? .darkAqua : .aqua)
        window.backgroundColor = .windowBackgroundColor
        window.contentView = host
        window.orderFrontRegardless()
        host.layoutSubtreeIfNeeded()
        guard let rep = host.bitmapImageRepForCachingDisplay(in: host.bounds) else { return }
        host.cacheDisplay(in: host.bounds, to: rep)
        try? rep.representation(using: .png, properties: [:])?.write(to: url)
        window.orderOut(nil)
    }
}
