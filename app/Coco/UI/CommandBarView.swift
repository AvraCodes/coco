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
        .commandSurface()
        .animation(Theme.spring, value: command.step)
        .onExitCommand(perform: close)
    }
}

extension View {
    /// The command bar's chrome: one Spotlight-like glass pane around whichever step is showing.
    func commandSurface() -> some View {
        font(.system(size: 13))
            .padding(.vertical, 12)
            .glassSurface(radius: 26)
    }
}

/// One large borderless field with Coco at the leading edge; a spinner trails it while planning.
struct CommandInput: View {
    @Binding var text: String
    var working: Bool
    var submit: () -> Void
    @FocusState private var focused: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 10) {
                CocoPet(mood: working ? .thinking : .idle, animated: false)
                    .frame(width: 22, height: 22)
                    .accessibilityLabel(working ? Mood.thinking.accessibilityLabel : "Coco")
                TextField("Tell Mom I'll be late", text: $text)
                    .textFieldStyle(.plain)
                    .font(.system(size: 20))
                    .focused($focused)
                    .onSubmit { if !working { submit() } }
                    .onAppear { focused = true }
                    .accessibilityLabel("Message command")
                    .accessibilityHint("Say who to message and what to say, then press Return")
                if working {
                    ProgressView().controlSize(.small).accessibilityLabel("Planning")
                }
            }
            Text("You'll see exactly what will be sent first.")
                .font(.system(size: 11)).foregroundStyle(.secondary)
                .padding(.leading, 32)
        }
        .padding(.horizontal, 14)
    }
}

/// Dialog title, the same weight as a popover page header.
private struct StepTitle: View {
    let text: String
    init(_ text: String) { self.text = text }
    var body: some View {
        Text(text).font(.system(size: 13, weight: .semibold))
            .padding(.horizontal, 14).padding(.bottom, 2)
            .accessibilityAddTraits(.isHeader)
    }
}

struct ContactPicker: View {
    let choices: [ContactChoice]
    var pick: (ContactChoice) -> Void
    var back: () -> Void
    var cancel: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            StepTitle("Which Contact?")
            MenuDivider()
            ScrollView {
                MenuSection {
                    ForEach(choices) { choice in
                        Button { pick(choice) } label: {
                            MenuRow(symbol: "person.crop.circle", title: choice.name, subtitle: choice.handle)
                        }
                        .buttonStyle(MenuButtonStyle())
                        .accessibilityHint("Choose this contact")
                    }
                }
            }
            .frame(maxHeight: 240)
            .fixedSize(horizontal: false, vertical: true)
            MenuDivider()
            GlassEffectContainer(spacing: 8) {
                HStack {
                    Button("Back", action: back)
                    Spacer()
                    Button("Cancel", action: cancel).keyboardShortcut(.cancelAction)
                }
                .buttonStyle(.glass)
            }
            .padding(.horizontal, 14).padding(.top, 2)
        }
    }
}

struct CommandResult: View {
    let text: String
    let failed: Bool
    var back: (() -> Void)?
    var done: () -> Void

    var body: some View {
        HStack(spacing: 9) {
            Image(systemName: failed ? "exclamationmark.triangle" : "checkmark.circle")
                .foregroundStyle(failed ? Theme.caution : Theme.ok)
                .frame(width: 18)
                .accessibilityHidden(true)
            Text(text).fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 8)
            GlassEffectContainer(spacing: 8) {
                HStack(spacing: 8) {
                    if let back { Button("Back", action: back).buttonStyle(.glass) }
                    Button("Done", action: done).buttonStyle(.glassProminent).keyboardShortcut(.defaultAction)
                }
            }
        }
        .padding(.horizontal, 14)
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

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            StepTitle(imessage ? "Send with iMessage?" : "Open in WhatsApp?")
            MenuDivider()
            // Mail-style header fields: who, then exactly what.
            Grid(alignment: .topLeading, horizontalSpacing: 10, verticalSpacing: 8) {
                GridRow {
                    Text("To").foregroundStyle(.secondary).gridColumnAlignment(.trailing)
                    HStack(alignment: .firstTextBaseline, spacing: 6) {
                        Text(name).fontWeight(.semibold).lineLimit(1)
                        Text(message.handle).monospacedDigit().foregroundStyle(.secondary).textSelection(.enabled)
                    }
                    .accessibilityElement(children: .combine)
                    .accessibilityLabel("To \(name), \(message.handle)")
                }
                GridRow {
                    Text("Message").foregroundStyle(.secondary)
                    ScrollView {
                        Text(message.body)
                            .textSelection(.enabled)
                            .fixedSize(horizontal: false, vertical: true)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .accessibilityLabel("Message: \(message.body)")
                    }
                    .frame(maxHeight: 160)
                    .fixedSize(horizontal: false, vertical: true)
                }
            }
            .padding(.horizontal, 14).padding(.vertical, 4)
            MenuDivider()
            GlassEffectContainer(spacing: 8) {
                HStack(spacing: 8) {
                    Button("Back", action: back).buttonStyle(.glass)
                    Spacer()
                    Button("Cancel", action: cancel).buttonStyle(.glass).keyboardShortcut(.cancelAction)
                    sendButton
                }
            }
            .padding(.horizontal, 14).padding(.top, 2)
        }
        .task {
            try? await Task.sleep(for: .seconds(1))
            armed = true
        }
    }

    private var sendButton: some View {
        Button {
            // Keyboard only: a stray click must not send.
            guard let event = NSApp.currentEvent, event.type == .keyDown, event.modifierFlags.contains(.command) else { return }
            send()
        } label: {
            Text(armed ? (imessage ? "Send ⌘↩" : "Open WhatsApp ⌘↩") : "Arming…").frame(minWidth: 96)
        }
        .buttonStyle(.glassProminent)
        .keyboardShortcut(.return, modifiers: .command)
        .disabled(!armed)
        .accessibilityHint("Press Command-Return to send")
    }
}
