import AppKit
import CocoCore
import SwiftUI

/// The menu bar popover: Coco, what needs a look, the latest code, and exactly what left the Mac.
struct PopoverView: View {
    @Bindable var model: AppModel
    var openCommand: () -> Void = {}
    /// The controller builds a fresh view on every open, so the page always starts here.
    @State var page: Page = .home
    @State private var readingMessages = true

    enum Page { case home, ledger, settings, alert(id: Alert.ID) }

    var body: some View {
        VStack(spacing: 0) {
            switch page {
            case .home: home.transition(.move(edge: .leading).combined(with: .opacity))
            case .ledger: LedgerView(back: { go(.home) }).transition(.move(edge: .trailing).combined(with: .opacity))
            case .settings: SettingsView(back: { go(.home) }).transition(.move(edge: .trailing).combined(with: .opacity))
            case let .alert(id):
                // Looked up live: a dismissed or replaced alert falls back to home.
                if let alert = model.activeAlerts.first(where: { $0.id == id }) {
                    alertPage(alert).transition(.move(edge: .trailing).combined(with: .opacity))
                } else {
                    home
                }
            }
        }
        .frame(width: 320)
        .frame(maxHeight: 600)
        .environment(model)
        .onAppear { readingMessages = model.startLiveMessages() }
    }

    private func go(_ p: Page) { withAnimation(Theme.gentle) { page = p } }

    private func alertPage(_ alert: Alert) -> some View {
        VStack(spacing: 0) {
            PageHeader(title: alert.message.senderName ?? alert.message.sender, back: { go(.home) })
            MenuDivider()
            ScrollView {
                ScamCardView(alert: alert, floating: false) {
                    model.dismiss(alert)
                    go(.home)
                }
            }
            .scrollBounceBehavior(.basedOnSize)
            // Sized to its rows (up to a cap), so the popover opens to fit instead of clipping a row in half.
            .frame(maxHeight: 520).fixedSize(horizontal: false, vertical: true)
        }
        .padding(.vertical, 6)
    }

    private var home: some View {
        VStack(spacing: 0) {
            header
            MenuDivider()
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    alerts
                    if let otp = model.latestOTP {
                        // Re-checked each minute so the code row expires while the popover stays open.
                        TimelineView(.everyMinute) { ctx in
                            VStack(spacing: 0) {
                                if ctx.date.timeIntervalSince(otp.date) < 600 {
                                    MenuDivider()
                                    codeSection(otp.code)
                                }
                            }
                        }
                    }
                    if !readingMessages || !model.hasAPIKey {
                        MenuDivider()
                        setup
                    }
                }
            }
            .scrollBounceBehavior(.basedOnSize)
            // Sized to its rows (up to a cap), so the popover opens to fit instead of clipping a row in half.
            .frame(maxHeight: 400).fixedSize(horizontal: false, vertical: true)
            MenuDivider()
            actions
        }
        .padding(.vertical, 6)
    }

    // MARK: Header

    /// Coco as a small mark, her name, and one status phrase: the only place the brand speaks.
    private var header: some View {
        HStack(spacing: 8) {
            CocoPet(mood: model.mood).frame(width: 22, height: 22)
            Text("Coco").font(.system(size: 13, weight: .semibold))
            Spacer(minLength: 8)
            Text(status.text).font(.system(size: 12, weight: status.tint == nil ? .regular : .medium))
                .foregroundStyle(status.tint ?? .secondary)
                .contentTransition(.opacity)
        }
        .padding(.horizontal, 14)
        .padding(.top, 4)
        .animation(Theme.gentle, value: model.activeAlerts.count)
    }

    private var status: (text: String, tint: Color?) {
        let scams = model.activeAlerts.count(where: { $0.assessment.level == .scam })
        let n = model.activeAlerts.count
        if scams > 0 { return (scams == 1 ? "1 scam caught" : "\(scams) scams caught", Theme.danger) }
        if n > 0 { return (n == 1 ? "1 message to check" : "\(n) messages to check", Theme.caution) }
        if model.busy > 0 { return ("Checking…", nil) }
        if model.isPlayingDemo { return ("Demo running", nil) }
        return (model.scannedCount == 0 ? "Watching" : "\(model.scannedCount) checked today", nil)
    }

    // MARK: Sections

    private var alerts: some View {
        MenuSection(model.activeAlerts.isEmpty ? nil : "Needs attention") {
            if model.activeAlerts.isEmpty {
                MenuRow(symbol: "checkmark.shield", tint: Theme.ok, title: "No scams spotted")
            } else {
                ForEach(model.activeAlerts) { alert in ScamRow(alert: alert) { go(.alert(id: alert.id)) } }
            }
        }
        .animation(Theme.gentle, value: model.alerts)
    }

    private func codeSection(_ code: OTPCode) -> some View {
        MenuSection {
            MenuRow(symbol: "key", title: code.service.map { "\($0) code" } ?? "One-time code") { CodeCopy(code: code.code) }
        }
    }

    private var setup: some View {
        MenuSection {
            if !readingMessages {
                Button(action: AppModel.openFullDiskAccessSettings) {
                    MenuRow(symbol: "exclamationmark.circle", tint: Theme.caution, title: "Allow Coco to read messages…")
                }
                .buttonStyle(MenuButtonStyle())
                .accessibilityHint("Opens Privacy and Security settings")
            }
            if readingMessages, !model.hasAPIKey {
                Button { go(.settings) } label: {
                    MenuRow(symbol: "sparkles", title: "Add a Claude key for deeper checks…")
                }
                .buttonStyle(MenuButtonStyle())
            }
        }
    }

    /// Menu items, the way every macOS menu extra ends.
    private var actions: some View {
        let sent = model.sentToday.filter { $0.outcome == .sent }.count
        return MenuSection {
            Button(action: openCommand) { MenuRow(title: "Send a Message…", detail: "⌥⇧Space") }
                .help("Coco shows you exactly what goes out before anything is sent.")
            Button { go(.ledger) } label: {
                MenuRow(title: "What Left Your Mac", detail: sent == 0 ? "Nothing today" : "\(sent) today", chevron: true)
            }
            .accessibilityHint("Shows every request Coco made")
            Button { model.isPlayingDemo ? model.stopDemo() : model.playDemo() } label: {
                MenuRow(title: model.isPlayingDemo ? "Stop Demo" : "Play Demo Inbox")
            }
            Button { go(.settings) } label: { MenuRow(title: "Settings…") }
        }
        .buttonStyle(MenuButtonStyle())
    }
}

/// One scam: who sent it and the one-line reason. Clicking opens the full alert card with the actions.
struct ScamRow: View {
    let alert: Alert
    var open: () -> Void
    @Environment(AppModel.self) private var model

    private var a: ScamAssessment { alert.assessment }

    var body: some View {
        Button(action: open) {
            MenuRow(symbol: ThreatLevelStyle.of(a.level).symbol, tint: ThreatLevelStyle.of(a.level).tint,
                    title: alert.message.senderName ?? alert.message.sender, subtitle: explanation, chevron: true)
        }
        .buttonStyle(MenuButtonStyle())
        .accessibilityLabel("\(ThreatLevelStyle.of(a.level).title): \(alert.message.senderName ?? alert.message.sender). \(explanation)")
        .accessibilityHint("Shows the message, why it looks like a scam, and what to do")
    }

    private var explanation: String {
        model.language == .hinglish ? (a.explanationHinglish ?? a.explanation) : a.explanation
    }
}

/// The code in tabular figures with a copy button (clipboard clears itself after 60 s).
struct CodeCopy: View {
    let code: String
    @State private var copied = false
    var body: some View {
        HStack(spacing: 6) {
            Text(code.count == 6 ? "\(code.prefix(3)) \(code.suffix(3))" : code)
                .font(.system(size: 13, weight: .semibold).monospacedDigit())
                .textSelection(.enabled)
                .accessibilityLabel(code.map(String.init).joined(separator: " "))
            Button {
                OTPToastView.copyToClipboard(code)
                withAnimation(Theme.spring) { copied = true }
            } label: {
                Image(systemName: copied ? "checkmark" : "doc.on.doc").contentTransition(.symbolEffect(.replace))
            }
            .buttonStyle(.glass)
            .buttonBorderShape(.circle)
            .controlSize(.small)
            .help("Copy code")
            .accessibilityLabel(copied ? "Copied" : "Copy code")
        }
    }
}
