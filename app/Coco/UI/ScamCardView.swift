import CocoCore
import SwiftUI

/// The scam alert: what it is, one plain sentence why, the exact phrases that gave it away, what to do.
struct ScamCardView: View {
    let alert: Alert
    /// Popover variant: no pet, no advice list (both are one glance away), quote kept.
    var compact = false
    var onDismiss: (Bool) -> Void
    var onOpen: (() -> Void)?
    @Environment(AppModel.self) private var model
    @State private var showDetails = false

    private var a: ScamAssessment { alert.assessment }
    private var style: ThreatLevelStyle { .of(a.level) }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            header
            Text(explanation)
                .font(.system(size: 15, weight: .medium))
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityAddTraits(.isHeader)
            quote
            if a.isInjectionAttempt { injectionBanner }
            if !compact { advice }
            if showDetails { details.transition(.opacity.combined(with: .move(edge: .top))) }
            actions
        }
        .padding(16)
        .glassCard()
        .overlay(RoundedRectangle(cornerRadius: Theme.cardRadius, style: .continuous).strokeBorder(style.tint.opacity(0.35)))
        .animation(Theme.gentle, value: showDetails)
        .accessibilityElement(children: .contain)
    }

    private var explanation: String {
        model.language == .hinglish ? (a.explanationHinglish ?? a.explanation) : a.explanation
    }

    private var header: some View {
        HStack(alignment: .center, spacing: 10) {
            // The popover header already shows Coco; the compact card leads with the severity instead.
            if !compact { CocoPet(mood: a.level == .scam ? .guarding : .alert).frame(width: 40, height: 40) }
            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 6) {
                    Text(style.title).font(.system(size: 15, weight: .semibold))
                    if a.contested { Pill(text: "Agents disagree", tint: .secondary) }
                    if a.offline { Pill(text: "Checked on this Mac", tint: .secondary) }
                }
                Text("\(channelLabel) from \(sender) · \(alert.date.formatted(date: .omitted, time: .shortened))")
                    .font(.system(size: 12)).foregroundStyle(.secondary).lineLimit(1)
            }
            Spacer(minLength: 0)
            Image(systemName: style.symbol).foregroundStyle(style.tint).font(.system(size: 18)).accessibilityHidden(true)
        }
    }

    private var channelLabel: String {
        switch alert.message.channel {
        case .sms: "SMS"
        case .imessage: "iMessage"
        case .email: "Email"
        }
    }

    private var sender: String { alert.message.senderName ?? alert.message.sender }

    /// The message with the red-flag phrases highlighted (tint + underline, so color isn't the only signal).
    private var quote: some View {
        Text(highlighted)
            .font(.system(size: 13))
            .lineSpacing(2)
            .lineLimit(5)
            .padding(10)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Color.primary.opacity(0.05), in: RoundedRectangle(cornerRadius: Theme.rowRadius, style: .continuous))
            .textSelection(.enabled)
    }

    private var highlighted: AttributedString { Self.highlight(alert, size: 13) }

    /// The message text with the red-flag phrases tinted, bold and underlined (so colour isn't the only signal).
    static func highlight(_ alert: Alert, size: CGFloat) -> AttributedString {
        var text = AttributedString(Normalizer.normalize(alert.message).text)
        text.font = .system(size: size)
        let tint = ThreatLevelStyle.of(alert.assessment.level).tint
        for q in alert.assessment.redFlags.map(\.quote) where !q.isEmpty {
            if let r = text.range(of: q, options: .caseInsensitive) {
                text[r].foregroundColor = tint
                text[r].underlineStyle = .single
                text[r].font = .system(size: size, weight: .semibold)
            }
        }
        return text
    }

    private var injectionBanner: some View {
        Label {
            Text("This message tried to give Coco orders. Coco can't send anything or share codes, so nothing happened.")
                .font(.system(size: 13)).fixedSize(horizontal: false, vertical: true)
        } icon: {
            Image(systemName: "lock.shield.fill").foregroundStyle(Theme.danger)
        }
        .padding(10)
        .background(Theme.danger.opacity(0.08), in: RoundedRectangle(cornerRadius: Theme.rowRadius, style: .continuous))
    }

    private var advice: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text("What to do").font(.system(size: 13, weight: .semibold))
            Bullet("Don't open the link, call back, or share any code or PIN.")
            Bullet("Report it on Chakshu (sancharsaathi.gov.in).")
            Bullet("Lost money? Call 1930 now or file at cybercrime.gov.in.")
        }
        .font(.system(size: 13))
    }

    private var details: some View {
        VStack(alignment: .leading, spacing: 8) {
            if let c = a.classifier {
                AgentRow(name: "Classifier", model: "Sonnet", verdict: c.verdict.rawValue, text: c.explanation, risk: c.risk)
            }
            if let s = a.skeptic {
                AgentRow(name: "Skeptic", model: "Opus", verdict: s.agreesScam ? "agrees" : "disagrees",
                         text: "Tried: “\(s.legitCase)” \(s.reason)", risk: s.revisedRisk)
            }
            if !a.heuristics.flags.isEmpty {
                AgentRow(name: "On-device checks", model: "local", verdict: "\(a.heuristics.flags.count) signals",
                         text: a.heuristics.flags.map(\.detail).joined(separator: " · "), risk: a.heuristics.score)
            }
        }
    }

    private var actions: some View {
        HStack(spacing: 8) {
            Button("Mark safe") { onDismiss(true) }
                .buttonStyle(.bordered)
            Button(showDetails ? "Hide reasoning" : "Why?") { showDetails.toggle() }
                .buttonStyle(.bordered)
            Spacer()
            if let onOpen {
                Button("Open Coco", action: onOpen).buttonStyle(.borderless).font(.system(size: 13))
            }
            Button("Got it") { onDismiss(false) }
                .buttonStyle(.borderedProminent)
                .tint(style.tint)
                .keyboardShortcut(.defaultAction)
        }
        .controlSize(.regular)
    }
}

struct Bullet: View {
    let text: String
    init(_ text: String) { self.text = text }
    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 6) {
            Circle().frame(width: 3.5, height: 3.5).foregroundStyle(.secondary).alignmentGuide(.firstTextBaseline) { $0[.bottom] + 3 }
            Text(text).fixedSize(horizontal: false, vertical: true)
        }
    }
}

struct Pill: View {
    let text: String
    var tint: Color = .accentColor
    var body: some View {
        Text(text).font(.system(size: 11, weight: .semibold))
            .padding(.horizontal, 6).padding(.vertical, 2)
            .foregroundStyle(tint)
            .background(tint.opacity(0.12), in: Capsule())
    }
}

struct AgentRow: View {
    let name: String
    let model: String
    let verdict: String
    let text: String
    let risk: Int
    var body: some View {
        VStack(alignment: .leading, spacing: 3) {
            HStack(spacing: 6) {
                Text(name).font(.system(size: 12, weight: .semibold))
                Text(model).font(.system(size: 11, design: .monospaced)).foregroundStyle(.secondary)
                Spacer()
                Text("\(verdict) · risk \(risk)").font(.system(size: 11, weight: .medium)).foregroundStyle(.secondary)
            }
            Text(text).font(.system(size: 12)).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
        }
        .padding(8)
        .background(Color.primary.opacity(0.04), in: RoundedRectangle(cornerRadius: Theme.rowRadius, style: .continuous))
    }
}
