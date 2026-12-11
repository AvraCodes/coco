import CocoCore
import SwiftUI

/// Settings, as a page of the popover: the same menu rows, with native controls where a value changes.
struct SettingsView: View {
    var back: () -> Void
    @Environment(AppModel.self) private var model
    @State private var key = ""
    @State private var saved = false

    var body: some View {
        @Bindable var model = model
        VStack(spacing: 0) {
            PageHeader(title: "Settings", back: back)
            MenuDivider()
            VStack(alignment: .leading, spacing: 0) {
                MenuSection("Claude API Key") {
                    if model.hasAPIKey {
                        HStack(spacing: 9) {
                            Image(systemName: "checkmark.circle").foregroundStyle(Theme.ok).frame(width: 18)
                                .accessibilityHidden(true)
                            Text("Saved in Keychain")
                            Spacer(minLength: 6)
                            Button("Remove", role: .destructive) { model.setAPIKey(nil) }.buttonStyle(.glass)
                        }
                        .padding(.horizontal, 9).padding(.vertical, 4)
                    }
                    HStack(spacing: 6) {
                        SecureField("API key", text: $key, prompt: Text(model.hasAPIKey ? "Replace key…" : "sk-ant-…"))
                            .labelsHidden()
                            .onSubmit(save)
                        Button(saved ? "Saved" : "Save", action: save).buttonStyle(.glass).disabled(key.isEmpty)
                    }
                    .padding(.horizontal, 9).padding(.vertical, 4)
                    Text("Only messages that need a closer look go to Claude, with codes, numbers and names removed.")
                        .font(.system(size: 11)).foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.horizontal, 9).padding(.top, 2).padding(.bottom, 4)
                }
                MenuDivider()
                MenuSection {
                    HStack {
                        Text("Explanations")
                        Spacer(minLength: 6)
                        Picker("Explanations", selection: $model.language) {
                            ForEach(ExplanationLanguage.allCases) { Text($0.label).tag($0) }
                        }
                        .pickerStyle(.segmented).labelsHidden().fixedSize()
                    }
                    .padding(.horizontal, 9).padding(.vertical, 4)
                }
                MenuDivider()
                MenuSection("Privacy") {
                    MenuRow(symbol: "link", title: "Links in messages are never opened")
                    MenuRow(symbol: "lock", title: "Codes never leave this Mac")
                    MenuRow(symbol: "eye.slash", title: "No account, analytics or tracking")
                }
            }
            MenuDivider()
            MenuSection {
                MenuRow(title: "Version", detail: "\(CocoCore.version) · MIT")
                Button { NSApp.terminate(nil) } label: { MenuRow(title: "Quit Coco", detail: "⌘Q") }
                    .buttonStyle(MenuButtonStyle())
                    .keyboardShortcut("q")
            }
        }
        .font(.system(size: 13))
        .controlSize(.small)
        .padding(.vertical, 6)
    }

    private func save() {
        guard !key.isEmpty else { return }
        model.setAPIKey(key)
        key = ""
        withAnimation(Theme.spring) { saved = true }
        Task {
            try? await Task.sleep(for: .seconds(1.5))
            saved = false
        }
    }
}
