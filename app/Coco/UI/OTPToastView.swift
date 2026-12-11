import AppKit
import CocoCore
import SwiftUI

/// A one-time code, ready to copy. The clipboard copy clears itself after 60 seconds.
struct OTPToastView: View {
    let code: OTPCode
    var onDone: () -> Void
    @State private var copied = false

    var body: some View {
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 2) {
                Text(code.service.map { "Code for \($0)" } ?? "One-time code")
                    .font(.system(size: 12)).foregroundStyle(.secondary).lineLimit(1)
                Text(spaced)
                    .font(.system(size: 26, weight: .semibold, design: .rounded).monospacedDigit())
                    .accessibilityLabel(code.code.map(String.init).joined(separator: " "))
            }
            Spacer()
            Button(action: copy) {
                Label(copied ? "Copied" : "Copy", systemImage: copied ? "checkmark" : "doc.on.doc")
                    .frame(minWidth: 70)
            }
            .buttonStyle(.borderedProminent)
            .tint(copied ? Theme.ok : Theme.tan)
            .keyboardShortcut("c", modifiers: .command)
        }
        .padding(14)
        .glassCard()
    }

    private var spaced: String {
        let c = code.code
        guard c.count == 6 else { return c }
        return "\(c.prefix(3)) \(c.suffix(3))"
    }

    /// Copies a code and clears it from the clipboard 60 s later, unless something else was copied since.
    static func copyToClipboard(_ code: String) {
        let pb = NSPasteboard.general
        pb.clearContents()
        pb.setString(code, forType: .string)
        let change = pb.changeCount
        Task {
            try? await Task.sleep(for: .seconds(60))
            if NSPasteboard.general.changeCount == change { NSPasteboard.general.clearContents() }
        }
    }

    private func copy() {
        Self.copyToClipboard(code.code)
        withAnimation(Theme.spring) { copied = true }
        Task {
            try? await Task.sleep(for: .seconds(1.2))
            onDone()
        }
    }
}
