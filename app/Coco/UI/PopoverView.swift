import CocoCore
import SwiftUI

/// The menu bar popover: Coco, alerts, the latest code, and exactly what left the Mac.
struct PopoverView: View {
    @Bindable var model: AppModel
    var openLedger: () -> Void
    var openCommand: () -> Void = {}
    @State private var page: Page = .home
    @State private var readingMessages = true
    @State private var expanded: Alert.ID?

    enum Page { case home, ledger, settings }

    var body: some View {
        VStack(spacing: 0) {
            switch page {
            case .home: home.transition(.move(edge: .leading).combined(with: .opacity))
            case .ledger: LedgerView(back: { go(.home) }).transition(.move(edge: .trailing).combined(with: .opacity))
            case .settings: SettingsView(back: { go(.home) }).transition(.move(edge: .trailing).combined(with: .opacity))
            }
        }
        .frame(width: 380)
        .frame(minHeight: 420, maxHeight: 620)
        .background(Theme.ground)
        .fontDesign(.rounded)
        .tint(Theme.tan)
        .environment(model)
        .onAppear { readingMessages = model.startLiveMessages() }
    }

    private func go(_ p: Page) { withAnimation(Theme.gentle) { page = p } }

    private var home: some View {
        VStack(spacing: 0) {
            header
            Divider().opacity(0.5)
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    if !readingMessages || !model.hasAPIKey { setupCard }
                    alertsSection
                    if let otp = model.latestOTP, Date().timeIntervalSince(otp.date) < 600 { otpSection(otp.code) }
                    privacySection
                }
                .padding(Theme.pad)
            }
            Divider().opacity(0.5)
            footer
        }
    }

    // MARK: Header

    /// Branded band: Coco's face and one plain statement of how things are.
    private var header: some View {
        HStack(spacing: 14) {
            CocoPet(mood: model.mood).frame(width: 64, height: 64)
            VStack(alignment: .leading, spacing: 3) {
                Text(headline).font(.system(size: 20, weight: .bold)).contentTransition(.opacity)
                Text(statusLine).font(.system(size: 13)).foregroundStyle(.secondary).contentTransition(.opacity)
            }
            Spacer()
            if model.isPlayingDemo { Pill(text: "Demo", tint: Theme.tan) }
        }
        .padding(.horizontal, Theme.pad + 2)
        .padding(.vertical, 14)
        .background(headerTint.opacity(0.14))
        .animation(Theme.gentle, value: model.activeAlerts.count)
    }

    private var headline: String {
        if model.activeAlerts.contains(where: { $0.assessment.level == .scam }) { return "Scam caught" }
        if !model.activeAlerts.isEmpty { return "Take a look" }
        return model.busy > 0 ? "Checking…" : "All quiet"
    }

    private var headerTint: Color {
        if model.activeAlerts.contains(where: { $0.assessment.level == .scam }) { return Theme.danger }
        return model.activeAlerts.isEmpty ? Theme.tan : Theme.caution
    }

    private var statusLine: String {
        if model.busy > 0 { return "Checking a message…" }
        let n = model.activeAlerts.count
        if n > 0 { return n == 1 ? "1 message needs your attention" : "\(n) messages need your attention" }
        if model.scannedCount == 0 { return "Coco is watching your messages." }
        return "All quiet · \(model.scannedCount) checked today"
    }

    // MARK: Sections

    /// One card for everything still missing, most important first, so alerts stay above the fold.
    private var setupCard: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text("Finish setting up").font(.system(size: 13, weight: .semibold))
                .padding(.horizontal, 12).padding(.top, 10).padding(.bottom, 4)
            if !readingMessages {
                SetupRow(symbol: "message.fill", title: "Let Coco read new messages",
                         detail: "Turn on Full Disk Access, then reopen Coco.", trailing: "arrow.up.forward.app")
                {
                    AppModel.openFullDiskAccessSettings()
                }
                .accessibilityHint("Opens Privacy and Security settings")
            }
            if !model.hasAPIKey {
                SetupRow(symbol: "key.fill", title: "Add a Claude key for deeper checks",
                         detail: "Optional. Without it, checks run on this Mac only.", trailing: "chevron.right")
                {
                    go(.settings)
                }
            }
        }
        .padding(.bottom, 4)
        .background(Theme.tan.opacity(0.1), in: RoundedRectangle(cornerRadius: Theme.rowRadius + 2, style: .continuous))
    }

    private var alertsSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            SectionTitle("Alerts")
            if model.activeAlerts.isEmpty {
                EmptyRow(symbol: "checkmark.shield", text: "No scams spotted. Coco will wake up if something looks wrong.")
            } else {
                // Newest alert open as a full card; older ones collapse to rows so the list stays scannable.
                let open = expanded ?? model.activeAlerts.first?.id
                ForEach(model.activeAlerts) { alert in
                    Group {
                        if alert.id == open {
                            ScamCardView(alert: alert, compact: true, onDismiss: { safe in
                                withAnimation(Theme.gentle) {
                                    expanded = nil
                                    model.dismiss(alert, markedSafe: safe)
                                }
                            })
                        } else {
                            AlertRow(alert: alert) { withAnimation(Theme.gentle) { expanded = alert.id } }
                        }
                    }
                    .transition(.asymmetric(insertion: .scale(scale: 0.96).combined(with: .opacity), removal: .opacity))
                }
            }
            let recent = model.alerts.filter { $0.assessment.level == .safe }.prefix(4)
            if !recent.isEmpty {
                VStack(spacing: 0) {
                    ForEach(Array(recent)) { RecentRow(alert: $0) }
                }
                .glassCard(radius: Theme.rowRadius + 2)
            }
        }
        .animation(Theme.gentle, value: model.alerts)
    }

    private func otpSection(_ code: OTPCode) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            SectionTitle("Latest code")
            OTPToastView(code: code, onDone: {})
        }
    }

    private var privacySection: some View {
        VStack(alignment: .leading, spacing: 8) {
            SectionTitle("What left your Mac")
            Button { go(.ledger) } label: {
                HStack(spacing: 12) {
                    Stat(value: model.keptLocalCount, label: "kept on Mac")
                    Divider().frame(height: 28)
                    Stat(value: model.sentToday.filter { $0.outcome == .sent }.count, label: "sent to Claude")
                    Divider().frame(height: 28)
                    Stat(value: 0, label: "codes shared", tint: Theme.ok)
                    Spacer()
                    Image(systemName: "chevron.right").font(.system(size: 12, weight: .semibold)).foregroundStyle(.tertiary)
                }
                .padding(12)
                .glassCard(radius: Theme.rowRadius + 2)
            }
            .buttonStyle(.plain)
            .accessibilityHint("Shows every request Coco made")
        }
    }

    private var footer: some View {
        HStack(spacing: 14) {
            Button {
                model.isPlayingDemo ? model.stopDemo() : model.playDemo()
            } label: {
                Label(model.isPlayingDemo ? "Stop demo" : "Demo inbox", systemImage: model.isPlayingDemo ? "stop.fill" : "play.fill")
            }
            .foregroundStyle(.secondary)
            Spacer()
            Button(action: openCommand) { Label("Send a message", systemImage: "paperplane.fill") }
                .foregroundStyle(Theme.tan)
                .help("Send a message. Coco shows you exactly what goes out first.")
            Button { go(.settings) } label: { Image(systemName: "gearshape") }
                .foregroundStyle(.secondary)
                .accessibilityLabel("Settings")
        }
        .buttonStyle(.borderless)
        .font(.system(size: 13))
        .padding(.horizontal, Theme.pad)
        .padding(.vertical, 10)
    }
}

struct SectionTitle: View {
    let text: String
    init(_ text: String) { self.text = text }
    var body: some View {
        Text(text).font(.system(size: 12, weight: .semibold)).foregroundStyle(.secondary).textCase(.uppercase)
            .accessibilityAddTraits(.isHeader)
    }
}

struct SetupRow: View {
    let symbol: String
    let title: String
    let detail: String
    let trailing: String
    var action: () -> Void
    var body: some View {
        Button(action: action) {
            HStack(spacing: 10) {
                Image(systemName: symbol).foregroundStyle(Theme.tan).frame(width: 18)
                VStack(alignment: .leading, spacing: 1) {
                    Text(title).font(.system(size: 13, weight: .medium))
                    Text(detail).font(.system(size: 12)).foregroundStyle(.secondary)
                }
                Spacer()
                Image(systemName: trailing).font(.system(size: 12, weight: .semibold)).foregroundStyle(.tertiary)
            }
            .padding(.horizontal, 12).padding(.vertical, 6)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}

/// A collapsed alert: severity, the one-sentence reason, who and when. Click to open the full card.
struct AlertRow: View {
    let alert: Alert
    var open: () -> Void
    @Environment(AppModel.self) private var model
    var body: some View {
        let a = alert.assessment
        let style = ThreatLevelStyle.of(a.level)
        Button(action: open) {
            HStack(alignment: .top, spacing: 10) {
                Image(systemName: style.symbol).foregroundStyle(style.tint).font(.system(size: 15)).padding(.top, 1)
                VStack(alignment: .leading, spacing: 2) {
                    Text(model.language == .hinglish ? (a.explanationHinglish ?? a.explanation) : a.explanation)
                        .font(.system(size: 13, weight: .medium)).lineLimit(2).multilineTextAlignment(.leading)
                    let who = alert.message.senderName ?? alert.message.sender
                    Text("\(style.title) · \(who) · \(alert.date.formatted(date: .omitted, time: .shortened))")
                        .font(.system(size: 12)).foregroundStyle(.secondary).lineLimit(1)
                }
                Spacer(minLength: 0)
                Image(systemName: "chevron.down").font(.system(size: 11, weight: .semibold)).foregroundStyle(.tertiary).padding(.top, 3)
            }
            .padding(12)
            .contentShape(Rectangle())
            .glassCard(radius: Theme.rowRadius + 2)
            .overlay(alignment: .leading) {
                RoundedRectangle(cornerRadius: 2).fill(style.tint).frame(width: 3).padding(.vertical, 10)
            }
        }
        .buttonStyle(.plain)
        .accessibilityHint("Shows the full alert")
    }
}

struct EmptyRow: View {
    let symbol: String
    let text: String
    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: symbol).font(.system(size: 16)).foregroundStyle(Theme.ok)
            Text(text).font(.system(size: 13)).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .glassCard(radius: Theme.rowRadius + 2)
    }
}

struct RecentRow: View {
    let alert: Alert
    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: "checkmark.circle.fill").foregroundStyle(Theme.ok).font(.system(size: 13))
            VStack(alignment: .leading, spacing: 1) {
                Text(alert.message.senderName ?? alert.message.sender).font(.system(size: 13, weight: .medium)).lineLimit(1)
                Text(alert.assessment.explanation).font(.system(size: 12)).foregroundStyle(.secondary).lineLimit(1)
            }
            Spacer()
            Text(alert.date.formatted(date: .omitted, time: .shortened)).font(.system(size: 11)).foregroundStyle(.tertiary)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
        .accessibilityElement(children: .combine)
    }
}

struct Stat: View {
    let value: Int
    let label: String
    var tint: Color = .primary
    var body: some View {
        VStack(alignment: .leading, spacing: 1) {
            Text("\(value)").font(.system(size: 17, weight: .semibold, design: .rounded).monospacedDigit()).foregroundStyle(tint)
                .contentTransition(.numericText())
            Text(label).font(.system(size: 11)).foregroundStyle(.secondary)
        }
        .accessibilityElement(children: .combine)
    }
}
