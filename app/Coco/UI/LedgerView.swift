import CocoCore
import SwiftUI

/// "What left your Mac": every request, with the exact redacted text that was sent.
struct LedgerView: View {
    var back: () -> Void
    @Environment(AppModel.self) private var model
    @State private var expanded: UUID?

    var body: some View {
        VStack(spacing: 0) {
            PageHeader(title: "What Left Your Mac", back: back)
            MenuDivider()
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    MenuSection {
                        MenuRow(symbol: "lock", tint: Theme.ok, title: summary,
                                subtitle: "Only to api.anthropic.com, with codes and numbers removed")
                    }
                    if !model.ledger.isEmpty {
                        MenuDivider()
                        MenuSection("Requests") { ForEach(model.ledger.reversed()) { e in row(e) } }
                    }
                }
            }
            .scrollBounceBehavior(.basedOnSize)
            MenuDivider()
            MenuSection {
                Button(role: .destructive) { model.clearLedger() } label: { MenuRow(title: "Clear History") }
                    .buttonStyle(MenuButtonStyle())
                    .disabled(model.ledger.isEmpty)
            }
        }
        .padding(.vertical, 6)
    }

    private var summary: String {
        let sent = model.ledger.filter { $0.outcome == .sent }
        guard !sent.isEmpty else { return "Nothing has left this Mac" }
        let bytes = ByteCountFormatter.string(fromByteCount: Int64(sent.reduce(0) { $0 + $1.bytesUp }), countStyle: .file)
        let blocked = model.blockedCount > 0 ? ", \(model.blockedCount) blocked" : ""
        return "\(sent.count) sent (\(bytes))\(blocked)"
    }

    private func row(_ e: LedgerEntry) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Button {
                withAnimation(Theme.gentle) { expanded = expanded == e.id ? nil : e.id }
            } label: {
                MenuRow(symbol: e.outcome == .sent ? "arrow.up.right" : e.outcome == .blocked ? "hand.raised" : "xmark",
                        tint: e.outcome == .blocked ? Theme.caution : e.outcome == .failed ? Theme.danger : .secondary,
                        title: e.purpose,
                        subtitle: "\(shortModel(e.model)) · \(e.bytesUp) B" +
                            (e.outcome == .blocked ? " · blocked: \(e.detail ?? "")" : ""),
                        detail: e.date.formatted(date: .omitted, time: .shortened))
            }
            .buttonStyle(MenuButtonStyle())
            if expanded == e.id {
                Text(e.preview.isEmpty ? "(no message text)" : e.preview)
                    .font(.system(size: 11, design: .monospaced)).foregroundStyle(.secondary)
                    .textSelection(.enabled)
                    .padding(.leading, 36).padding(.trailing, 9).padding(.bottom, 8)
                    .transition(.opacity)
            }
        }
    }

    private func shortModel(_ m: String) -> String {
        m.contains("haiku") ? "Haiku" : m.contains("sonnet") ? "Sonnet" : m.contains("opus") ? "Opus" : m
    }
}

struct PageHeader: View {
    let title: String
    var back: () -> Void
    var body: some View {
        HStack {
            Button(action: back) { Label("Back", systemImage: "chevron.left").labelStyle(.iconOnly) }
                .buttonStyle(.borderless)
                .keyboardShortcut(.cancelAction)
                .accessibilityLabel("Back")
            Text(title).font(.system(size: 13, weight: .semibold))
            Spacer()
        }
        .padding(.horizontal, 14).padding(.top, 4)
    }
}
