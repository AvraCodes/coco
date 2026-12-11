import AppKit
import CocoCore
import SwiftUI

/// The menu bar popover: Coco, what needs a look, the latest code, and exactly what left the Mac.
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
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    alerts
                    if let otp = model.latestOTP, Date().timeIntervalSince(otp.date) < 600 { codeSection(otp.code) }
                    if !readingMessages || !model.hasAPIKey { setup }
                    recent
                    privacy
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 14)
            }
            footer
        }
    }

    // MARK: Header

    /// Coco on a charcoal band (her coat) over a tan collar line: the one branded surface in the app.
    private var header: some View {
        VStack(spacing: 0) {
            HStack(spacing: 12) {
                CocoPet(mood: model.mood).frame(width: 52, height: 52)
                VStack(alignment: .leading, spacing: 2) {
                    Text(headline).font(.system(size: 17, weight: .semibold)).foregroundStyle(.white)
                        .contentTransition(.opacity)
                    Text(statusLine).font(.system(size: 12)).foregroundStyle(.white.opacity(0.68))
                        .contentTransition(.opacity)
                }
                Spacer(minLength: 8)
                if let chip = severityChip {
                    Text(chip.text).font(.system(size: 11, weight: .semibold)).foregroundStyle(.white)
                        .padding(.horizontal, 8).padding(.vertical, 3)
                        .background(chip.tint, in: Capsule())
                        .transition(.scale.combined(with: .opacity))
                } else if model.isPlayingDemo {
                    Text("Demo").font(.system(size: 11, weight: .semibold)).foregroundStyle(Theme.tan)
                        .padding(.horizontal, 8).padding(.vertical, 3)
                        .background(Theme.tan.opacity(0.18), in: Capsule())
                }
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 12)
            Theme.tan.frame(height: 3)
        }
        .background(Theme.charcoal)
        .animation(Theme.gentle, value: model.activeAlerts.count)
    }

    private var scams: Int { model.activeAlerts.count(where: { $0.assessment.level == .scam }) }

    private var headline: String {
        if scams > 0 { return "Scam caught" }
        if !model.activeAlerts.isEmpty { return "Take a look" }
        return model.busy > 0 ? "Checking…" : "All quiet"
    }

    private var statusLine: String {
        if model.busy > 0 { return "Checking a message on this Mac" }
        if !model.activeAlerts.isEmpty { return "Don't open links or share codes yet" }
        if model.scannedCount == 0 { return "Watching your messages" }
        return "\(model.scannedCount) checked today"
    }

    private var severityChip: (text: String, tint: Color)? {
        let n = model.activeAlerts.count
        guard n > 0 else { return nil }
        return scams > 0 ? (scams == 1 ? "1 scam" : "\(scams) scams", Theme.danger) : ("\(n) to check", Theme.caution)
    }

    // MARK: Sections

    private var alerts: some View {
        ListSection(model.activeAlerts.isEmpty ? nil : "Needs a look") {
            if model.activeAlerts.isEmpty {
                ListRow(symbol: "checkmark.shield.fill", tint: Theme.ok, title: "No scams spotted",
                        subtitle: "Coco wakes up the moment something looks wrong.")
            } else {
                // Newest open; the rest collapse so the list stays scannable.
                let open = expanded ?? model.activeAlerts.first?.id
                ForEach(Array(model.activeAlerts.enumerated()), id: \.element.id) { i, alert in
                    if i > 0 { RowDivider() }
                    ScamRow(alert: alert, isOpen: alert.id == open) {
                        withAnimation(Theme.gentle) { expanded = alert.id == open ? "" : alert.id }
                    } dismiss: { safe in
                        withAnimation(Theme.gentle) {
                            expanded = nil
                            model.dismiss(alert, markedSafe: safe)
                        }
                    }
                }
            }
        }
        .animation(Theme.gentle, value: model.alerts)
    }

    private func codeSection(_ code: OTPCode) -> some View {
        ListSection("Latest code") {
            ListRow(symbol: "key.fill", tint: Theme.tan, title: code.service.map { "Code for \($0)" } ?? "One-time code",
                    subtitle: "Stays on this Mac. Never sent anywhere.")
            {
                CodeCopy(code: code.code)
            }
        }
    }

    private var setup: some View {
        ListSection("Finish setting up") {
            if !readingMessages {
                Button(action: AppModel.openFullDiskAccessSettings) {
                    ListRow(symbol: "message.fill", tint: Theme.tan, title: "Let Coco read new messages",
                            subtitle: "Turn on Full Disk Access, then reopen Coco.", chevron: "arrow.up.forward")
                }
                .buttonStyle(RowButtonStyle())
                .accessibilityHint("Opens Privacy and Security settings")
            }
            if !readingMessages, !model.hasAPIKey { RowDivider() }
            if !model.hasAPIKey {
                Button { go(.settings) } label: {
                    ListRow(symbol: "sparkles", tint: Theme.tan, title: "Add a Claude key",
                            subtitle: "Optional. Deeper checks for unclear messages.", chevron: "chevron.right")
                }
                .buttonStyle(RowButtonStyle())
            }
        }
    }

    @ViewBuilder
    private var recent: some View {
        let recent = Array(model.alerts.filter { $0.assessment.level == .safe }.prefix(3))
        if !recent.isEmpty {
            ListSection("Checked and fine") {
                ForEach(Array(recent.enumerated()), id: \.element.id) { i, alert in
                    if i > 0 { RowDivider() }
                    ListRow(symbol: "checkmark", tint: Theme.ok, title: alert.message.senderName ?? alert.message.sender,
                            subtitle: alert.assessment.explanation)
                    {
                        Text(alert.date.formatted(date: .omitted, time: .shortened))
                            .font(.system(size: 11).monospacedDigit()).foregroundStyle(.tertiary)
                    }
                }
            }
        }
    }

    private var privacy: some View {
        let sent = model.sentToday.filter { $0.outcome == .sent }.count
        let title = sent == 0 ? "Nothing left this Mac today" : "\(sent) \(sent == 1 ? "check" : "checks") sent to Claude today"
        return ListSection("What left your Mac") {
            Button { go(.ledger) } label: {
                ListRow(symbol: "lock.fill", tint: Theme.ok, title: title,
                        subtitle: "\(model.keptLocalCount) checked only on this Mac · codes never shared", chevron: "chevron.right")
            }
            .buttonStyle(RowButtonStyle())
            .accessibilityHint("Shows every request Coco made")
        }
    }

    private var footer: some View {
        HStack(spacing: 10) {
            Button {
                model.isPlayingDemo ? model.stopDemo() : model.playDemo()
            } label: {
                Label(model.isPlayingDemo ? "Stop demo" : "Demo inbox", systemImage: model.isPlayingDemo ? "stop.fill" : "play.fill")
            }
            .buttonStyle(.borderless)
            .foregroundStyle(.secondary)
            Spacer()
            Button(action: openCommand) { Label("Send a message", systemImage: "paperplane.fill") }
                .buttonStyle(.borderedProminent)
                .controlSize(.small)
                .help("Coco shows you exactly what goes out before anything is sent.")
            Button { go(.settings) } label: { Image(systemName: "gearshape").font(.system(size: 14)) }
                .buttonStyle(.borderless)
                .foregroundStyle(.secondary)
                .accessibilityLabel("Settings")
        }
        .font(.system(size: 12))
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
        .overlay(alignment: .top) { Theme.hairline.frame(height: 1) }
    }
}

struct ScamRow: View {
    let alert: Alert
    let isOpen: Bool
    var toggle: () -> Void
    var dismiss: (Bool) -> Void
    @Environment(AppModel.self) private var model

    private var a: ScamAssessment { alert.assessment }
    private var style: ThreatLevelStyle { .of(a.level) }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Button(action: toggle) {
                ListRow(symbol: style.symbol, tint: style.tint, title: explanation, subtitle: meta,
                        chevron: isOpen ? "chevron.up" : "chevron.down")
            }
            .buttonStyle(RowButtonStyle())
            .accessibilityHint(isOpen ? "Hides details" : "Shows the message and actions")
            if isOpen {
                VStack(alignment: .leading, spacing: 10) {
                    Text(ScamCardView.highlight(alert, size: 12))
                        .foregroundStyle(.secondary).lineSpacing(2).lineLimit(5)
                        .textSelection(.enabled)
                    if a.isInjectionAttempt {
                        Label("It also tried to give Coco orders. Nothing happened.", systemImage: "lock.shield.fill")
                            .font(.system(size: 12, weight: .medium)).foregroundStyle(Theme.danger)
                    }
                    HStack(spacing: 8) {
                        Button("Mark safe") { dismiss(true) }
                        Button("Details") { model.onScam?(alert) }
                        Spacer()
                        Button("Got it") { dismiss(false) }
                            .buttonStyle(.borderedProminent).tint(style.tint)
                    }
                    .controlSize(.small)
                }
                .padding(.leading, 52).padding(.trailing, 12).padding(.bottom, 12)
                .transition(.opacity)
            }
        }
    }

    private var explanation: String {
        model.language == .hinglish ? (a.explanationHinglish ?? a.explanation) : a.explanation
    }

    private var meta: String {
        let who = alert.message.senderName ?? alert.message.sender
        return "\(style.title) · \(who) · \(alert.date.formatted(date: .omitted, time: .shortened))"
    }
}

/// The code itself, big and spaced, with Copy (clipboard clears itself after 60 s).
struct CodeCopy: View {
    let code: String
    @State private var copied = false
    var body: some View {
        HStack(spacing: 8) {
            Text(code.count == 6 ? "\(code.prefix(3)) \(code.suffix(3))" : code)
                .font(.system(size: 17, weight: .semibold).monospacedDigit())
                .textSelection(.enabled)
                .accessibilityLabel(code.map(String.init).joined(separator: " "))
            Button(copied ? "Copied" : "Copy") {
                OTPToastView.copyToClipboard(code)
                withAnimation(Theme.spring) { copied = true }
            }
            .controlSize(.small)
        }
    }
}

// MARK: Shared with the ledger

struct EmptyRow: View {
    let symbol: String
    let text: String
    var body: some View {
        ListSection(nil) { ListRow(symbol: symbol, tint: Theme.ok, title: text) }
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
