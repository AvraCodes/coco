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
            Divider().opacity(0.5)
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    VStack(alignment: .leading, spacing: 8) {
                        SectionTitle("Claude API key")
                        Text("Used only for messages that need a closer look. Stored in your Keychain on this Mac.")
                            .font(.system(size: 11)).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                        HStack {
                            SecureField(model.hasAPIKey ? "Saved: replace key…" : "sk-ant-…", text: $key)
                                .textFieldStyle(.roundedBorder)
                                .onSubmit(save)
                            Button(saved ? "Saved" : "Save", action: save).disabled(key.isEmpty)
                        }
                        if model.hasAPIKey {
                            Button("Remove key", role: .destructive) { model.setAPIKey(nil) }
                                .buttonStyle(.borderless).font(.system(size: 11))
                        }
                        Link(
                            "Get a key at console.anthropic.com ↗",
                            destination: URL(string: "https://console.anthropic.com/settings/keys")!
                        )
                        .font(.system(size: 11))
                    }
                    VStack(alignment: .leading, spacing: 8) {
                        SectionTitle("Explanations")
                        Picker("Language", selection: $model.language) {
                            ForEach(ExplanationLanguage.allCases) { Text($0.label).tag($0) }
                        }
                        .pickerStyle(.segmented)
                    }
                    VStack(alignment: .leading, spacing: 6) {
                        SectionTitle("Privacy")
                        Bullet("Coco never fetches links inside messages.")
                        Bullet("One-time codes never leave this Mac.")
                        Bullet("Numbers, names and accounts are removed before any check.")
                        Bullet("No account, no analytics, no tracking.")
                    }
                    .font(.system(size: 12))
                    Text("Coco \(CocoCore.version) · open source (MIT)").font(.system(size: 10)).foregroundStyle(.tertiary)
                    Button("Quit Coco") { NSApp.terminate(nil) }.keyboardShortcut("q")
                }
                .padding(Theme.pad)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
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
