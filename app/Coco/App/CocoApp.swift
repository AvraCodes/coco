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
        let model = AppModel()
        self.model = model
        statusItem = StatusItemController(model: model)
        if ProcessInfo.processInfo.arguments.contains("--demo") { model.playDemo() }
    }
}
