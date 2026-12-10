import AppKit
import CocoCore

/// The running chat.db reader. Module-level so AppModel itself needs no edits.
@MainActor private var liveTask: Task<Void, Never>?

extension AppModel {
    /// Starts reading new Messages once Full Disk Access is granted. Safe to call repeatedly; returns whether it is running.
    @discardableResult
    func startLiveMessages() -> Bool {
        if liveTask != nil { return true }
        guard let source = try? LiveMessages() else { return false }
        liveTask = Task { for await message in source.messages() { await receive(message) } }
        return true
    }

    static func openFullDiskAccessSettings() {
        NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_AllFiles")!)
    }
}
