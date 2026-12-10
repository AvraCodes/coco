import AppKit
import CocoCore
import SwiftUI

/// The command bar: one text field, then a contact pick, then the confirm sheet.
struct CommandBarView: View {
    @Bindable var command: CommandModel
    var close: () -> Void
    @FocusState private var focused: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            switch command.step {
            case .input: input
            case .working: ProgressView().frame(maxWidth: .infinity, maxHeight: .infinity)
            case let .pick(choices): picker(choices)
            case let .confirm(name, message, _):
                ConfirmSheet(name: name, message: message, back: command.reset, cancel: close) {
                    Task { await command.send() }
                }
            case let .done(text): result(text, symbol: "checkmark.circle.fill", tint: .green)
            case let .failed(text): result(text, symbol: "xmark.octagon.fill", tint: .red)
            }
        }
        .padding(16)
        .frame(height: 300, alignment: .top)
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        .onExitCommand(perform: close)
    }

    private var input: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Send a message").font(.headline)
            TextField("Tell mom I'll be late", text: $command.text)
                .textFieldStyle(.roundedBorder)
                .focused($focused)
                .onSubmit { Task { await command.submit() } }
                .onAppear { focused = true }
            Text("Coco plans the message, then shows you exactly who gets what before anything is sent.")
                .font(.caption).foregroundStyle(.secondary)
            Spacer()
            HStack {
                Spacer()
                Button("Cancel", action: close).keyboardShortcut(.cancelAction)
            }
        }
    }

    private func picker(_ choices: [ContactChoice]) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Which one?").font(.headline)
            List(choices) { choice in
                Button { command.pick(choice) } label: {
                    VStack(alignment: .leading) {
                        Text(choice.name)
                        Text(choice.handle).font(.caption.monospaced()).foregroundStyle(.secondary)
                    }
                }
                .buttonStyle(.plain)
            }
            HStack {
                Button("Back", action: command.reset)
                Spacer()
                Button("Cancel", action: close).keyboardShortcut(.cancelAction)
            }
        }
    }

    private func result(_ text: String, symbol: String, tint: Color) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Label(text, systemImage: symbol).foregroundStyle(tint).fixedSize(horizontal: false, vertical: true)
            Spacer()
            HStack {
                Button("Back", action: command.reset)
                Spacer()
                Button("Done", action: close).keyboardShortcut(.defaultAction)
            }
        }
    }
}

/// Exact recipient handle and exact text, read-only. Send is ⌘↩ only and arms after one second.
struct ConfirmSheet: View {
    let name: String
    let message: OutboundMessage
    var back: () -> Void
    var cancel: () -> Void
    var send: () -> Void
    @State private var armed = false

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(message.channel == .imessage ? "Send with iMessage?" : "Open in WhatsApp?").font(.headline)
            LabeledContent("To") {
                VStack(alignment: .trailing) {
                    Text(name)
                    Text(message.handle).font(.body.monospaced()).textSelection(.enabled)
                }
            }
            ScrollView {
                Text(message.body).textSelection(.enabled).frame(maxWidth: .infinity, alignment: .leading)
            }
            .padding(8)
            .background(.background.secondary, in: RoundedRectangle(cornerRadius: 6))
            HStack {
                Button("Back", action: back)
                Spacer()
                Button("Cancel", action: cancel).keyboardShortcut(.cancelAction)
                Button("Send ⌘↩") {
                    // Keyboard only: a stray click must not send.
                    guard let event = NSApp.currentEvent, event.type == .keyDown, event.modifierFlags.contains(.command) else { return }
                    send()
                }
                .keyboardShortcut(.return, modifiers: .command)
                .disabled(!armed)
                .accessibilityHint("Press Command-Return to send")
            }
        }
        .task {
            try? await Task.sleep(for: .seconds(1))
            armed = true
        }
    }
}
