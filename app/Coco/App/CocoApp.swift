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

    func applicationDidFinishLaunching(_: Notification) {
        let args = ProcessInfo.processInfo.arguments
        if let i = args.firstIndex(of: "--snapshot"), i + 1 < args.count {
            Task { await Snapshot.run(to: URL(fileURLWithPath: args[i + 1])) }
            return
        }
        let model = AppModel()
        self.model = model
        statusItem = StatusItemController(model: model)
        model.startLiveMessages()
        if ProcessInfo.processInfo.arguments.contains("--demo") { model.playDemo() }
    }

    func applicationWillTerminate(_: Notification) { OTPToastView.clearIfOurs() }
}
