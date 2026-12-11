import Foundation

public struct RedFlag: Codable, Sendable, Hashable {
    public let quote: String
    public let reason: String
}

public struct TriageOutput: Codable, Sendable {
    public let needsReview: Bool
    public let reason: String
    enum CodingKeys: String, CodingKey { case needsReview = "needs_review", reason }
}

public struct ClassifierOutput: Codable, Sendable {
    public let verdict: ThreatLevel
    public let scamType: String
    public let risk: Int
    public let redFlags: [RedFlag]
    public let explanation: String
    public let explanationHinglish: String
    public let lang: String
    enum CodingKeys: String, CodingKey {
        case verdict, risk, explanation, lang
        case scamType = "scam_type", redFlags = "red_flags", explanationHinglish = "explanation_hinglish"
    }
}

public struct SkepticOutput: Codable, Sendable {
    public let legitCase: String
    public let agreesScam: Bool
    public let revisedRisk: Int
    public let reason: String
    enum CodingKeys: String, CodingKey {
        case reason
        case legitCase = "legit_case", agreesScam = "agrees_scam", revisedRisk = "revised_risk"
    }
}

/// Everything Coco concluded about one message, with the evidence behind it.
public struct ScamAssessment: Codable, Sendable, Identifiable {
    public var id: String { messageID }
    public let messageID: String
    public let level: ThreatLevel
    public let scamType: String
    public let risk: Int
    public let explanation: String
    public let explanationHinglish: String?
    public let redFlags: [RedFlag]
    public let heuristics: HeuristicResult
    public let triage: TriageOutput?
    public let classifier: ClassifierOutput?
    public let skeptic: SkepticOutput?
    /// Stages that ran: "s0", "s1", "s2", "s3".
    public let stages: [String]
    /// True when the cloud check failed or was unavailable and the verdict comes from local checks only.
    public let offline: Bool
    public let otps: [OTPCode]
    public let redactedText: String?
    public let latencyMS: Int

    public var isInjectionAttempt: Bool { heuristics.isInjectionAttempt }
    /// The two agents disagreed; the card shows both arguments.
    public var contested: Bool { skeptic.map { !$0.agreesScam } ?? false }
}

/// S0 heuristics → S1 triage (Haiku) → S2 classifier (Sonnet) → S3 blind skeptic (Opus) → deterministic combiner.
public struct ScamPipeline: Sendable {
    public enum Mode: String, Sendable, CaseIterable {
        /// Local heuristics only (ablation baseline, and what runs without an API key).
        case s0
        /// Heuristics + classifier, no triage, no skeptic (ablation arm).
        case s0s2
        /// The shipped pipeline.
        case full
    }

    let client: ClaudeClient?
    let vault: OTPVault
    let mode: Mode

    public init(client: ClaudeClient?, vault: OTPVault, mode: Mode = .full) {
        self.client = client
        self.vault = vault
        self.mode = client == nil ? .s0 : mode
    }

    public func assess(_ raw: RawMessage) async -> ScamAssessment {
        let start = ContinuousClock.now
        let msg = Normalizer.normalize(raw)
        let otps = OTPExtractor.extract(from: msg.text, sender: raw.sender)
        if !otps.isEmpty { await vault.add(otps) }
        let h = Heuristics.evaluate(msg)
        let red = Redactor.redact(msg.text, otps: otps.map(\.code))
        var stages = ["s0"]

        func done(_ level: ThreatLevel, type: String, risk: Int, explanation: String, hinglish: String? = nil,
                  flags: [RedFlag] = [], triage: TriageOutput? = nil, cls: ClassifierOutput? = nil,
                  sk: SkepticOutput? = nil, offline: Bool = false) -> ScamAssessment
        {
            ScamAssessment(
                messageID: raw.id, level: level, scamType: type, risk: risk, explanation: explanation,
                explanationHinglish: hinglish, redFlags: flags, heuristics: h, triage: triage, classifier: cls, skeptic: sk,
                stages: stages, offline: offline, otps: otps, redactedText: stages.count > 1 ? red.text : nil,
                latencyMS: Int((ContinuousClock.now - start) / .milliseconds(1))
            )
        }
        func local(offline: Bool) -> ScamAssessment {
            done(h.level, type: h.flags.first?.code ?? "none", risk: h.score,
                 explanation: Self.localExplanation(h), offline: offline)
        }

        // Nothing to act on (no link, number, money or flag): the message never leaves the Mac.
        let actionable = !msg.urls.isEmpty || !h.flags.isEmpty || red.counts["phone", default: 0] > 0
            || red.counts["amount", default: 0] > 0 || red.counts["upi", default: 0] > 0
        guard mode != .s0, let client, actionable else { return local(offline: false) }

        let input = Self.userTurn(raw: raw, redacted: red.text, heuristics: h)
        do {
            var triage: TriageOutput?
            if mode == .full, !h.hasHardFlag {
                stages.append("s1")
                let t = try await client.run(.triage, user: input, purpose: "Quick check: \(Self.label(raw))", as: TriageOutput.self)
                triage = t
                if !t.needsReview { return done(.safe, type: "none", risk: min(h.score, 20), explanation: t.reason, triage: t) }
            }

            stages.append("s2")
            let c = try await client.run(.classifier, user: input, purpose: "Scam check: \(Self.label(raw))", as: ClassifierOutput.self)

            var sk: SkepticOutput?
            if mode == .full, c.verdict != .safe {
                stages.append("s3")
                let skInput = Self.skepticTurn(raw: raw, redacted: red.text, claimedType: c.scamType)
                sk = try await client.run(.skeptic, user: skInput, purpose: "Second opinion: \(Self.label(raw))", as: SkepticOutput.self)
            }
            let level = Self.combine(classifier: c, skeptic: sk, heuristics: h)
            let explanation = level == .safe && c.verdict != .safe ? (sk?.reason ?? c.explanation) : c.explanation
            return done(level, type: level == .safe ? "none" : c.scamType, risk: min(100, max(0, sk?.revisedRisk ?? c.risk)),
                        explanation: explanation, hinglish: c.explanationHinglish, flags: c.redFlags,
                        triage: triage, cls: c, sk: sk)
        } catch {
            return local(offline: true)
        }
    }

    /// Deterministic: models propose, code decides. Hard local flags are a floor no model output can lower.
    static func combine(classifier c: ClassifierOutput, skeptic: SkepticOutput?, heuristics h: HeuristicResult) -> ThreatLevel {
        var level: ThreatLevel = switch (c.verdict, skeptic?.agreesScam) {
        case (.safe, _): .safe
        case (.scam, true?), (.scam, nil): .scam
        case (.scam, false?): .suspicious
        case (.suspicious, false?): .safe
        case (.suspicious, _): .suspicious
        }
        if h.hasHardFlag { level = max(level, .suspicious) }
        return level
    }

    static func userTurn(raw: RawMessage, redacted: String, heuristics h: HeuristicResult) -> String {
        var lines = ["<message channel=\"\(raw.channel.rawValue)\" sender=\"\(senderForCloud(raw))\">"]
        if let subject = raw.subject, !subject.isEmpty {
            lines.append("<subject>\(oneLine(Redactor.redact(subject, names: false).text))</subject>")
        }
        lines.append("<body>\n\(neutralize(redacted))\n</body>\n</message>")
        // Details quote hosts from the message, so they get the same redaction as the body.
        let signals = h.flags.map { "- \($0.code): \(oneLine(Redactor.redact($0.detail, names: false).text))" }
        lines.append("<local_signals>\n\(signals.isEmpty ? "- none" : signals.joined(separator: "\n"))\n</local_signals>")
        return lines.joined(separator: "\n")
    }

    static func skepticTurn(raw: RawMessage, redacted: String, claimedType: String) -> String {
        """
        A first reviewer flagged this message as a likely scam of type "\(claimedType)".
        <message channel="\(raw.channel.rawValue)" sender="\(senderForCloud(raw))">
        <body>
        \(neutralize(redacted))
        </body>
        </message>
        """
    }

    /// Sender IDs like "VM-HDFCBK" are kept (a strong signal); personal numbers and addresses are redacted.
    static func senderForCloud(_ raw: RawMessage) -> String {
        oneLine(Redactor.redact(raw.sender, names: false).text).replacingOccurrences(of: "\"", with: "'")
    }

    /// Untrusted text can't open or close our tags: angle brackets become look-alikes the prompts describe.
    static func neutralize(_ s: String) -> String {
        s.replacingOccurrences(of: "<", with: "‹").replacingOccurrences(of: ">", with: "›")
    }

    /// For attribute and one-line fields: no tag characters, no line breaks.
    static func oneLine(_ s: String) -> String {
        neutralize(s).split(whereSeparator: \.isNewline).joined(separator: " ")
    }

    static func label(_ raw: RawMessage) -> String {
        let who = senderForCloud(raw)
        switch raw.channel {
        case .sms: return "SMS from \(who)"
        case .imessage: return "iMessage from \(who)"
        case .email: return "Email from \(who)"
        }
    }

    static func localExplanation(_ h: HeuristicResult) -> String {
        guard let top = h.flags.max(by: { $0.weight < $1.weight }) else { return "Nothing unusual found on your Mac." }
        return top.detail + "."
    }
}
