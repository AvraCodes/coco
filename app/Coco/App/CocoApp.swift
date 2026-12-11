import AppKit
import SwiftUI

@main
struct CocoApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate

    var body: some Scene {
        Settings { EmptyView() }
    }
}

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    private var model: AppModel?
    private var statusItem: StatusItemController?
    private var hotKey: HotKey?

    func applicationDidFinishLaunching(_: Notification) {
        let args = ProcessInfo.processInfo.arguments
        if let i = args.firstIndex(of: "--snapshot"), i + 1 < args.count {
            Task { await Snapshot.run(to: URL(fileURLWithPath: args[i + 1])) }
            return
        }
        #if DEBUG
            if let i = args.firstIndex(of: "--preview") {
                let names = args.dropFirst(i + 1).first.flatMap { $0.hasPrefix("--") ? nil : $0 }
                let only = Set(names?.split(separator: ",").map(String.init) ?? [])
                let backdrop = args.firstIndex(of: "--backdrop").flatMap { $0 + 1 < args.count ? URL(fileURLWithPath: args[$0 + 1]) : nil }
                Task { await Preview.run(only: only, dark: args.contains("--dark"), backdrop: backdrop) }
                return
            }
        #endif
        let model = AppModel()
        self.model = model
        statusItem = StatusItemController(model: model)
        hotKey = HotKey { [weak self] in self?.statusItem?.showCommandBar() }
        model.startLiveMessages()
        if ProcessInfo.processInfo.arguments.contains("--demo") { model.playDemo() }
    }

    func applicationWillTerminate(_: Notification) { OTPToastView.clearIfOurs() }
}
