import CocoCore
import Foundation
import Observation

struct Alert: Identifiable, Equatable {
    let message: RawMessage
    let assessment: ScamAssessment
    let date: Date
    var dismissed = false
    var id: String { message.id }

    static func == (a: Alert, b: Alert) -> Bool { a.id == b.id && a.dismissed == b.dismissed }
}

enum ExplanationLanguage: String, CaseIterable, Identifiable {
    case english, hinglish
    var id: String { rawValue }
    var label: String { self == .english ? "English" : "Hinglish" }
}

/// App state. Runs every incoming message through the shipped pipeline and drives the pet.
@MainActor @Observable
final class AppModel {
    private(set) var mood: Mood = .sleeping
    private(set) var alerts: [Alert] = []
    private(set) var latestOTP: (code: OTPCode, date: Date)?
    private(set) var ledger: [LedgerEntry] = []
    private(set) var scannedCount = 0
    private(set) var keptLocalCount = 0
    private(set) var hasAPIKey = false
    private(set) var isPlayingDemo = false
    private(set) var busy = 0

    var language: ExplanationLanguage {
        didSet { UserDefaults.standard.set(language.rawValue, forKey: "language") }
    }

    /// Presentation hooks set by the UI layer.
    @ObservationIgnored var onScam: ((Alert) -> Void)?
    @ObservationIgnored var onOTP: ((OTPCode) -> Void)?
    @ObservationIgnored var onMoodChange: ((Mood, Bool) -> Void)?

    @ObservationIgnored private let vault = OTPVault()
    @ObservationIgnored private let ledgerStore: Ledger
    @ObservationIgnored private var pipeline: ScamPipeline
    @ObservationIgnored private var moodReset: Task<Void, Never>?
    @ObservationIgnored private var demoTask: Task<Void, Never>?
    @ObservationIgnored private let offline: Bool
    @ObservationIgnored private var dot = false

    /// `offline` ignores the Keychain key (snapshots and tests never touch the network).
    init(offline: Bool = false) {
        self.offline = offline
        language = ExplanationLanguage(rawValue: UserDefaults.standard.string(forKey: "language") ?? "") ?? .english
        let dir = URL.applicationSupportDirectory.appending(path: "Coco", directoryHint: .isDirectory)
        ledgerStore = Ledger(fileURL: dir.appending(path: "ledger.jsonl"))
        pipeline = ScamPipeline(client: nil, vault: vault)
        hasAPIKey = !offline && Keychain.apiKey() != nil
        rebuildPipeline()
        Task { [ledgerStore] in
            // Subscribe before loading so nothing recorded in between is lost; skip what all() already returned.
            let updates = await ledgerStore.updates()
            self.ledger = await ledgerStore.all()
            for await entry in updates where !self.ledger.contains(where: { $0.id == entry.id }) { self.ledger.append(entry) }
        }
    }

    var activeAlerts: [Alert] { alerts.filter { !$0.dismissed && $0.assessment.level != .safe } }
    var hasUnseenScam: Bool { activeAlerts.contains { $0.assessment.level == .scam } }
    var sentToday: [LedgerEntry] { ledger.filter { Calendar.current.isDateInToday($0.date) } }
    var blockedCount: Int { ledger.filter { $0.outcome == .blocked }.count }

    // MARK: API key

    func setAPIKey(_ key: String?) {
        Keychain.setAPIKey(key?.trimmingCharacters(in: .whitespacesAndNewlines))
        hasAPIKey = !offline && Keychain.apiKey() != nil
        rebuildPipeline()
    }

    private func rebuildPipeline() {
        guard !offline, let key = Keychain.apiKey(), let prompts = try? PromptBook.bundled() else {
            pipeline = ScamPipeline(client: nil, vault: vault)
            return
        }
        let gate = EgressGate(ledger: ledgerStore, vault: vault)
        pipeline = ScamPipeline(client: ClaudeClient(gate: gate, prompts: prompts, apiKey: key), vault: vault)
    }

    /// A client on the same ledger and OTP vault as the pipeline, for typed commands.
    func makeClient() -> ClaudeClient? {
        guard !offline, let key = Keychain.apiKey(), let prompts = try? PromptBook.bundled() else { return nil }
        return ClaudeClient(gate: EgressGate(ledger: ledgerStore, vault: vault), prompts: prompts, apiKey: key)
    }

    // MARK: Messages

    func receive(_ message: RawMessage) async {
        busy += 1
        set(.thinking)
        let assessment = await pipeline.assess(message)
        busy -= 1
        scannedCount += 1
        if assessment.stages == ["s0"] { keptLocalCount += 1 }

        if let code = assessment.otps.first {
            latestOTP = (code, Date())
            onOTP?(code)
        }
        let alert = Alert(message: message, assessment: assessment, date: Date())
        alerts.insert(alert, at: 0)
        alerts = Array(alerts.prefix(100))

        if assessment.level != .safe { onScam?(alert) }
        settleMood()
    }

    func dismiss(_ alert: Alert) {
        guard let i = alerts.firstIndex(where: { $0.id == alert.id }) else { return }
        alerts[i].dismissed = true
        settleMood(afterDismiss: true)
    }

    func clearLedger() {
        Task { await ledgerStore.clear() }
        ledger = []
    }

    // MARK: Demo inbox

    func playDemo() {
        guard !isPlayingDemo, let url = Bundle.main.url(forResource: "demo-inbox", withExtension: "json"),
              let data = try? Data(contentsOf: url), let source = try? ReplaySource(jsonData: data, interval: .seconds(5))
        else { return }
        isPlayingDemo = true
        // Demo ids are fixed, so a replay would duplicate alert ids; drop the previous run's alerts.
        alerts.removeAll { $0.id.hasPrefix("demo-") }
        settleMood()
        demoTask = Task {
            for await message in source.messages() { await receive(message) }
            // A stopped demo's tail must not flip the flag of a demo started after it.
            if !Task.isCancelled { isPlayingDemo = false }
        }
    }

    func stopDemo() {
        demoTask?.cancel()
        isPlayingDemo = false
    }

    // MARK: Mood

    /// The one place the resting mood and the menu-bar dot are derived from `activeAlerts`.
    private func settleMood(afterDismiss: Bool = false) {
        if hasUnseenScam {
            set(.guarding, sticky: true)
        } else if !activeAlerts.isEmpty {
            set(.alert, sticky: true)
        } else if busy > 0 {
            set(.thinking)
        } else if afterDismiss {
            set(.happy, after: .seconds(1.6), via: .sleeping)
        } else {
            set(.sleeping, after: .seconds(1.2), via: .idle)
        }
    }

    /// Sets the pet's mood. Non-sticky moods fall back to `via` after `after`.
    private func set(_ new: Mood, sticky: Bool = false, after: Duration? = nil, via next: Mood? = nil) {
        moodReset?.cancel()
        if mood != new || dot != hasUnseenScam {
            mood = new
            dot = hasUnseenScam
            onMoodChange?(new, dot)
        }
        guard !sticky, let after, let next else { return }
        moodReset = Task {
            try? await Task.sleep(for: after)
            guard !Task.isCancelled else { return }
            set(next, sticky: next != .idle, after: .seconds(2), via: .sleeping)
        }
    }
}
