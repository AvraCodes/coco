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
                    .font(.system(size: 11)).foregroundStyle(.secondary).lineLimit(1)
                Text(spaced)
                    .font(.system(size: 22, weight: .semibold).monospacedDigit())
                    .accessibilityLabel(code.code.map(String.init).joined(separator: " "))
            }
            Spacer()
            Button(action: copy) {
                Label(copied ? "Copied" : "Copy", systemImage: copied ? "checkmark" : "doc.on.doc")
                    .contentTransition(.symbolEffect(.replace))
            }
            .buttonStyle(.glassProminent)
            .controlSize(.large)
            .keyboardShortcut("c", modifiers: .command)
        }
        .padding(.leading, 18).padding(.trailing, 12).padding(.vertical, 12)
        .glassSurface()
    }

    private var spaced: String {
        let c = code.code
        guard c.count == 6 else { return c }
        return "\(c.prefix(3)) \(c.suffix(3))"
    }

    /// changeCount of the pasteboard right after Coco put a code on it.
    private static var ownChange: Int?

    /// Copies a code and clears it from the clipboard 60 s later, unless something else was copied since.
    /// Marked concealed + transient and kept off Universal Clipboard, so clipboard managers skip it.
    static func copyToClipboard(_ code: String) {
        let pb = NSPasteboard.general
        pb.prepareForNewContents(with: .currentHostOnly)
        pb.setString(code, forType: .string)
        pb.setString("", forType: NSPasteboard.PasteboardType("org.nspasteboard.ConcealedType"))
        pb.setString("", forType: NSPasteboard.PasteboardType("org.nspasteboard.TransientType"))
        let change = pb.changeCount
        ownChange = change
        Task {
            try? await Task.sleep(for: .seconds(60))
            if ownChange == change { clearIfOurs() }
        }
    }

    /// Clears the clipboard only if it still holds the code Coco put there.
    static func clearIfOurs() {
        guard let ownChange, NSPasteboard.general.changeCount == ownChange else { return }
        NSPasteboard.general.clearContents()
        Self.ownChange = nil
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
