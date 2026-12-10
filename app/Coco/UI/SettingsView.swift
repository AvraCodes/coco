import CocoCore
import SwiftUI

struct SettingsView: View {
    var back: () -> Void
    @Environment(AppModel.self) private var model
    @State private var key = ""
    @State private var saved = false

    var body: some View {
        @Bindable var model = model
        VStack(spacing: 0) {
            PageHeader(title: "Settings", back: back)
            Form {
                Section {
                    LabeledContent("Status") {
                        Label(model.hasAPIKey ? "Saved in Keychain" : "Not set",
                              systemImage: model.hasAPIKey ? "checkmark.circle.fill" : "circle.dashed")
                            .foregroundStyle(model.hasAPIKey ? Theme.ok : .secondary)
                    }
                    HStack {
                        SecureField("", text: $key, prompt: Text(model.hasAPIKey ? "Replace key…" : "sk-ant-…"))
                            .labelsHidden()
                            .onSubmit(save)
                        Button(saved ? "Saved" : "Save", action: save).disabled(key.isEmpty)
                    }
                    if model.hasAPIKey {
                        Button("Remove key", role: .destructive) { model.setAPIKey(nil) }
                    }
                } header: {
                    Text("Claude API key")
                } footer: {
                    Text("Only messages that need a closer look are checked by Claude, with codes, numbers and names removed first.")
                        .foregroundStyle(.secondary)
                }
                Section("Explanations") {
                    Picker("Language", selection: $model.language) {
                        ForEach(ExplanationLanguage.allCases) { Text($0.label).tag($0) }
                    }
                    .pickerStyle(.segmented)
                }
                Section("Privacy") {
                    Label("Links inside messages are never opened", systemImage: "link")
                    Label("One-time codes never leave this Mac", systemImage: "lock.fill")
                    Label("No account, no analytics, no tracking", systemImage: "eye.slash")
                }
                Section {
                    LabeledContent("Version", value: "Coco \(CocoCore.version) · MIT")
                    Button("Quit Coco") { NSApp.terminate(nil) }.keyboardShortcut("q")
                }
            }
            .formStyle(.grouped)
            .scrollContentBackground(.hidden)
        }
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
