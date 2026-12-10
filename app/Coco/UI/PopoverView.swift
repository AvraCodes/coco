import CocoCore
import SwiftUI

/// The menu bar popover: Coco, alerts, the latest code, and exactly what left the Mac.
struct PopoverView: View {
    @Bindable var model: AppModel
    var openLedger: () -> Void
    var openCommand: () -> Void = {}
    @State private var page: Page = .home
    @State private var readingMessages = true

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
                    if !readingMessages { accessNudge }
                    if !model.hasAPIKey { setupNudge }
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

    private var header: some View {
        HStack(spacing: 12) {
            CocoPet(mood: model.mood).frame(width: 56, height: 56)
            VStack(alignment: .leading, spacing: 2) {
                Text("Coco").font(.system(size: 17, weight: .bold, design: .rounded))
                Text(statusLine).font(.system(size: 12)).foregroundStyle(.secondary)
                    .contentTransition(.opacity)
            }
            Spacer()
            if model.isPlayingDemo { Pill(text: "Demo inbox", tint: Theme.tan) }
        }
        .padding(.horizontal, Theme.pad)
        .padding(.vertical, 12)
    }

    private var statusLine: String {
        if model.busy > 0 { return "Checking a message…" }
        let n = model.activeAlerts.count
        if n > 0 { return n == 1 ? "1 message needs your attention" : "\(n) messages need your attention" }
        if model.scannedCount == 0 { return "Asleep. Watching quietly." }
        return "All quiet · \(model.scannedCount) checked today"
    }

    // MARK: Sections

    private var setupNudge: some View {
        Button { go(.settings) } label: {
            HStack(spacing: 10) {
                Image(systemName: "key.fill").foregroundStyle(Theme.tan)
                VStack(alignment: .leading, spacing: 1) {
                    Text("Add a Claude key for deeper checks").font(.system(size: 12, weight: .semibold))
                    Text("Without one, Coco still checks everything on this Mac.").font(.system(size: 11)).foregroundStyle(.secondary)
                }
                Spacer()
                Image(systemName: "chevron.right").font(.system(size: 11, weight: .semibold)).foregroundStyle(.tertiary)
            }
            .padding(10)
            .background(Theme.tan.opacity(0.1), in: RoundedRectangle(cornerRadius: Theme.rowRadius, style: .continuous))
        }
        .buttonStyle(.plain)
    }

    private var accessNudge: some View {
        Button { AppModel.openFullDiskAccessSettings() } label: {
            HStack(spacing: 10) {
                Image(systemName: "message.fill").foregroundStyle(Theme.tan)
                VStack(alignment: .leading, spacing: 1) {
                    Text("Let Coco read new messages").font(.system(size: 12, weight: .semibold))
                    Text("Turn on Full Disk Access for Coco, then reopen it.").font(.system(size: 11)).foregroundStyle(.secondary)
                }
                Spacer()
                Image(systemName: "arrow.up.forward.app").font(.system(size: 11, weight: .semibold)).foregroundStyle(.tertiary)
            }
            .padding(10)
            .background(Theme.tan.opacity(0.1), in: RoundedRectangle(cornerRadius: Theme.rowRadius, style: .continuous))
        }
        .buttonStyle(.plain)
        .accessibilityHint("Opens Privacy and Security settings")
    }

    private var alertsSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            SectionTitle("Alerts")
            if model.activeAlerts.isEmpty {
                EmptyRow(symbol: "checkmark.shield", text: "No scams spotted. Coco will wake up if something looks wrong.")
            } else {
                ForEach(model.activeAlerts) { alert in
                    ScamCardView(alert: alert, compact: false, onDismiss: { safe in
                        withAnimation(Theme.gentle) { model.dismiss(alert, markedSafe: safe) }
                    })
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
                    Image(systemName: "chevron.right").font(.system(size: 11, weight: .semibold)).foregroundStyle(.tertiary)
                }
                .padding(12)
                .glassCard(radius: Theme.rowRadius + 2)
            }
            .buttonStyle(.plain)
            .accessibilityHint("Shows every request Coco made")
        }
    }

    private var footer: some View {
        HStack(spacing: 4) {
            Button {
                model.isPlayingDemo ? model.stopDemo() : model.playDemo()
            } label: {
                Label(model.isPlayingDemo ? "Stop demo" : "Play demo inbox", systemImage: model.isPlayingDemo ? "stop.fill" : "play.fill")
            }
            Button(action: openCommand) { Image(systemName: "paperplane") }
                .accessibilityLabel("Send a message")
                .help("Send a message")
            Spacer()
            Picker("", selection: $model.language) {
                ForEach(ExplanationLanguage.allCases) { Text($0.label).tag($0) }
            }
            .pickerStyle(.segmented)
            .frame(width: 150)
            .accessibilityLabel("Explanation language")
            Button { go(.settings) } label: { Image(systemName: "gearshape") }
                .accessibilityLabel("Settings")
        }
        .buttonStyle(.borderless)
        .font(.system(size: 12))
        .padding(.horizontal, Theme.pad)
        .padding(.vertical, 10)
    }
}

struct SectionTitle: View {
    let text: String
    init(_ text: String) { self.text = text }
    var body: some View {
        Text(text).font(.system(size: 11, weight: .semibold)).foregroundStyle(.secondary).textCase(.uppercase)
            .accessibilityAddTraits(.isHeader)
    }
}

struct EmptyRow: View {
    let symbol: String
    let text: String
    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: symbol).font(.system(size: 16)).foregroundStyle(Theme.ok)
            Text(text).font(.system(size: 12)).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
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
                Text(alert.message.senderName ?? alert.message.sender).font(.system(size: 12, weight: .medium)).lineLimit(1)
                Text(alert.assessment.explanation).font(.system(size: 11)).foregroundStyle(.secondary).lineLimit(1)
            }
            Spacer()
            Text(alert.date.formatted(date: .omitted, time: .shortened)).font(.system(size: 10)).foregroundStyle(.tertiary)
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
            Text(label).font(.system(size: 10)).foregroundStyle(.secondary)
        }
        .accessibilityElement(children: .combine)
    }
}
