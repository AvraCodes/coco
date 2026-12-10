import CocoCore
import SwiftUI

/// "What left your Mac": every request, with the exact redacted text that was sent.
struct LedgerView: View {
    var back: () -> Void
    @Environment(AppModel.self) private var model
    @State private var expanded: UUID?

    var body: some View {
        VStack(spacing: 0) {
            PageHeader(title: "What left your Mac", back: back)
            Divider().opacity(0.5)
            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    summary
                    if model.ledger.isEmpty {
                        EmptyRow(
                            symbol: "lock.fill",
                            text: "Nothing has left this Mac yet. Messages without links, numbers or money never do."
                        )
                    }
                    ForEach(model.ledger.reversed()) { e in row(e) }
                }
                .padding(Theme.pad)
            }
            Divider().opacity(0.5)
            HStack {
                Text("Only to api.anthropic.com · codes and numbers are removed first").font(.system(size: 11)).foregroundStyle(.secondary)
                Spacer()
                Button("Clear", role: .destructive) { model.clearLedger() }.buttonStyle(.borderless).font(.system(size: 12))
                    .disabled(model.ledger.isEmpty)
            }
            .padding(.horizontal, Theme.pad).padding(.vertical, 10)
        }
    }

    private var summary: some View {
        let sent = model.ledger.filter { $0.outcome == .sent }
        let bytes = sent.reduce(0) { $0 + $1.bytesUp }
        return HStack(spacing: 12) {
            Stat(value: model.keptLocalCount, label: "kept on Mac")
            Divider().frame(height: 28)
            Stat(value: sent.count, label: "requests")
            Divider().frame(height: 28)
            VStack(alignment: .leading, spacing: 1) {
                Text(ByteCountFormatter.string(fromByteCount: Int64(bytes), countStyle: .file))
                    .font(.system(size: 17, weight: .semibold, design: .rounded).monospacedDigit())
                Text("sent").font(.system(size: 11)).foregroundStyle(.secondary)
            }
            Divider().frame(height: 28)
            Stat(value: model.blockedCount, label: "blocked", tint: model.blockedCount > 0 ? Theme.caution : .primary)
            Spacer()
        }
        .padding(12)
        .glassCard(radius: Theme.rowRadius + 2)
    }

    private func row(_ e: LedgerEntry) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Button {
                withAnimation(Theme.gentle) { expanded = expanded == e.id ? nil : e.id }
            } label: {
                HStack(spacing: 8) {
                    Image(systemName: e.outcome == .sent ? "arrow.up.right" : e.outcome == .blocked ? "hand.raised.fill" : "xmark")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(e.outcome == .blocked ? Theme.caution : e.outcome == .failed ? Theme.danger : .secondary)
                        .frame(width: 16)
                    VStack(alignment: .leading, spacing: 1) {
                        Text(e.purpose).font(.system(size: 13, weight: .medium)).lineLimit(1)
                        Text("\(e.date.formatted(date: .omitted, time: .standard)) · \(shortModel(e.model)) · \(e.bytesUp) B"
                            + (e.outcome == .blocked ? " · blocked: \(e.detail ?? "")" : ""))
                            .font(.system(size: 11)).foregroundStyle(.secondary).lineLimit(1)
                    }
                    Spacer()
                    Image(systemName: "chevron.down").font(.system(size: 11, weight: .semibold)).foregroundStyle(.tertiary)
                        .rotationEffect(.degrees(expanded == e.id ? 180 : 0))
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            if expanded == e.id {
                Text(e.preview.isEmpty ? "(no message text)" : e.preview)
                    .font(.system(size: 12, design: .monospaced))
                    .textSelection(.enabled)
                    .padding(8)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(Color.primary.opacity(0.05), in: RoundedRectangle(cornerRadius: 6, style: .continuous))
                    .transition(.opacity)
            }
        }
        .padding(10)
        .glassCard(radius: Theme.rowRadius + 2)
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
            Text(title).font(.system(size: 15, weight: .semibold))
            Spacer()
        }
        .padding(.horizontal, Theme.pad).padding(.vertical, 12)
    }
}
