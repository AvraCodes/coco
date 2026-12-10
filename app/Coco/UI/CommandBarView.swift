import AppKit
import CocoCore
import SwiftUI

/// The command bar: one Spotlight-like field, then a contact pick, then the confirm sheet.
struct CommandBarView: View {
    @Bindable var command: CommandModel
    var close: () -> Void

    var body: some View {
        Group {
            switch command.step {
            case .input, .working:
                CommandInput(text: $command.text, working: command.step == .working) { Task { await command.submit() } }
            case let .pick(choices):
                ContactPicker(choices: choices, pick: command.pick, back: command.reset, cancel: close)
            case let .confirm(name, message, _):
                ConfirmSheet(name: name, message: message, back: command.reset, cancel: close) {
                    Task { await command.send() }
                }
            case let .done(text):
                CommandResult(text: text, failed: false, back: nil, done: close)
            case let .failed(text):
                CommandResult(text: text, failed: true, back: command.reset, done: close)
            }
        }
        .padding(16)
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: Theme.cardRadius, style: .continuous))
        .animation(Theme.spring, value: command.step)
        .onExitCommand(perform: close)
    }
}

/// One large borderless field with Coco at the leading edge; a spinner trails it while planning.
struct CommandInput: View {
    @Binding var text: String
    var working: Bool
    var submit: () -> Void
    @FocusState private var focused: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 10) {
                CocoPet(mood: working ? .thinking : .idle, animated: false)
                    .frame(width: 24, height: 24)
                    .accessibilityLabel(working ? Mood.thinking.accessibilityLabel : "Coco")
                TextField("Tell mom I'll be late", text: $text)
                    .textFieldStyle(.plain)
                    .font(.title2)
                    .focused($focused)
                    .onSubmit { if !working { submit() } }
                    .onAppear { focused = true }
                    .accessibilityLabel("Message command")
                    .accessibilityHint("Say who to message and what to say, then press Return")
                if working {
                    ProgressView().controlSize(.small).accessibilityLabel("Planning")
                }
            }
            Text("Coco shows you exactly what will be sent before anything goes.")
                .font(.caption).foregroundStyle(.secondary)
        }
    }
}

/// Initials circle, name, exact handle: the same row in the picker and on the confirm sheet.
struct RecipientRow: View {
    let name: String
    let handle: String

    var body: some View {
        HStack(spacing: 10) {
            Circle().fill(.quaternary)
                .frame(width: 32, height: 32)
                .overlay {
                    if initials.isEmpty {
                        Image(systemName: "person.fill").foregroundStyle(.secondary)
                    } else {
                        Text(initials).font(.callout.weight(.semibold)).foregroundStyle(.secondary)
                    }
                }
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 1) {
                Text(name).font(.headline).lineLimit(1)
                Text(handle).font(.callout.monospaced()).foregroundStyle(.secondary).textSelection(.enabled)
            }
            Spacer(minLength: 0)
        }
        .accessibilityElement(children: .combine)
    }

    private var initials: String {
        String(name.split(separator: " ").prefix(2).compactMap { $0.first(where: \.isLetter) }).uppercased()
    }
}

struct ContactPicker: View {
    let choices: [ContactChoice]
    var pick: (ContactChoice) -> Void
    var back: () -> Void
    var cancel: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Which one?").font(.headline)
            ScrollView {
                VStack(spacing: 2) {
                    ForEach(choices) { choice in
                        Button { pick(choice) } label: {
                            RecipientRow(name: choice.name, handle: choice.handle)
                                .padding(.horizontal, 8).padding(.vertical, 6)
                                .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .accessibilityHint("Choose this contact")
                    }
                }
            }
            .frame(maxHeight: 240)
            .fixedSize(horizontal: false, vertical: true)
            HStack {
                Button("Back", action: back)
                Spacer()
                Button("Cancel", action: cancel).keyboardShortcut(.cancelAction)
            }
        }
    }
}

struct CommandResult: View {
    let text: String
    let failed: Bool
    var back: (() -> Void)?
    var done: () -> Void

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 10) {
            Image(systemName: failed ? "exclamationmark.triangle.fill" : "checkmark.circle.fill")
                .foregroundStyle(failed ? Theme.caution : Theme.ok)
                .accessibilityHidden(true)
            Text(text).fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 8)
            if let back { Button("Back", action: back) }
            Button("Done", action: done).keyboardShortcut(.defaultAction)
        }
        .accessibilityElement(children: .contain)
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

    private var imessage: Bool { message.channel == .imessage }
    private static let whatsappGreen = Color(red: 0.145, green: 0.827, blue: 0.4) // #25D366
    private static let whatsappTeal = Color(red: 0.071, green: 0.549, blue: 0.494) // #128C7E, white text stays readable
    private var bubble: Color { imessage ? Color(nsColor: .systemBlue) : Self.whatsappGreen }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 8) {
                Image(systemName: imessage ? "message.fill" : "phone.bubble.fill")
                    .foregroundStyle(bubble)
                    .accessibilityHidden(true)
                Text(imessage ? "Send with iMessage?" : "Open in WhatsApp?").font(.headline)
            }
            RecipientRow(name: name, handle: message.handle)
                .accessibilityLabel("To \(name), \(message.handle)")
            ScrollView {
                HStack {
                    Spacer(minLength: 64)
                    Text(message.body)
                        .foregroundStyle(imessage ? Color.white : Color.black.opacity(0.85))
                        .textSelection(.enabled)
                        .fixedSize(horizontal: false, vertical: true)
                        .padding(.horizontal, 12).padding(.vertical, 8)
                        .background(bubble, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                        .accessibilityLabel("Message: \(message.body)")
                }
            }
            .frame(maxHeight: 160)
            .fixedSize(horizontal: false, vertical: true)
            HStack {
                Button("Back", action: back)
                Spacer()
                Button("Cancel", action: cancel).keyboardShortcut(.cancelAction)
                Button {
                    // Keyboard only: a stray click must not send.
                    guard let event = NSApp.currentEvent, event.type == .keyDown, event.modifierFlags.contains(.command) else { return }
                    send()
                } label: {
                    Text(armed ? (imessage ? "Send ⌘↩" : "Open WhatsApp ⌘↩") : "Arming…").frame(minWidth: 96)
                }
                .buttonStyle(.borderedProminent)
                .tint(imessage ? Color(nsColor: .systemBlue) : Self.whatsappTeal)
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
