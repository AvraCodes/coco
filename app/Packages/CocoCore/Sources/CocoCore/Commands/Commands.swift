import CryptoKit
import Foundation

/// What the user typed into the command bar. The planner accepts only this type, so an incoming
/// message body cannot be handed to it by mistake.
public struct UserUtterance: Sendable, Equatable {
    public let text: String
    public init(_ text: String) { self.text = text }
}

public struct Plan: Codable, Sendable, Equatable {
    public enum Action: String, Codable, Sendable { case message, unknown }
    public enum Channel: String, Codable, Sendable { case imessage, whatsapp }

    public let action: Action
    public let channel: Channel
    public let recipientQuery: String
    public let body: String
    /// Why the plan is unknown, for the user. Never from the model.
    public var note: String?

    enum CodingKeys: String, CodingKey { case action, channel, body, recipientQuery = "recipient_query" }

    public init(action: Action, channel: Channel, recipientQuery: String, body: String, note: String? = nil) {
        self.action = action
        self.channel = channel
        self.recipientQuery = recipientQuery
        self.body = body
        self.note = note
    }

    public static func unknown(_ note: String) -> Plan {
        Plan(action: .unknown, channel: .imessage, recipientQuery: "", body: "", note: note)
    }
}

/// Turns a typed command into a plan with one structured, tool-less Sonnet call. Anything that is
/// not a clean, parseable "message" plan that passes `OutboundGuard` comes back as `.unknown`.
public struct Planner: Sendable {
    let client: ClaudeClient

    public init(client: ClaudeClient) { self.client = client }

    public func plan(_ utterance: UserUtterance) async -> Plan {
        let text = utterance.text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return .unknown("Type what you want to send, for example \"tell mom I'll be late\".") }
        // Checked here so a typed code never even reaches the gate's ledger preview.
        guard !OutboundGuard.hasLongNumber(text) else {
            return .unknown("Commands can't contain long numbers or codes, so this never left your Mac.")
        }
        do {
            let plan = try await client.run(.planner, user: "<utterance>\(text)</utterance>", purpose: "Plan a command", as: Plan.self)
            guard plan.action == .message, !plan.recipientQuery.isEmpty, !plan.body.isEmpty else {
                return .unknown("Coco can only send one short message to one person.")
            }
            // Guarded here, not by callers, so no caller can skip it.
            if let reason = OutboundGuard.refusal(for: plan, utterance: utterance) { return .unknown(reason) }
            return plan
        } catch EgressGate.GateError.blocked {
            return .unknown("Commands can't contain long numbers or codes, so this never left your Mac.")
        } catch {
            return .unknown("Coco couldn't understand that. Try \"tell mom I'll be late\".")
        }
    }
}

/// Last check on what the planner wrote, before the confirm sheet: a model must not be able to
/// slip a code, a link or an address into an outgoing message.
public enum OutboundGuard {
    private static let digitRun = Rx(#"\d{4,}"#)
    /// A clock time like "10:30" or "9:05" with no other digit near it (not "12:34:56", "4 8 2 9:15" or "4:8:2:9").
    private static let clockTime = Rx(#"(?<!\d[^\p{L}]{0,3})(?:[01]?\d|2[0-3]):[0-5]\d(?![^\p{L}]{0,3}\d)"#)
    private static let url = Rx(#"[a-z][a-z0-9+.\-]*://\S+|(?:[\p{L}\p{N}\-]+\.)+\p{L}{2,}(?:/\S*)?"#)
    private static let email = Rx(#"[\w.+\-]+@[\w\-]+(?:\.[\w\-]+)+"#)

    /// Spoken digits, English and Hinglish, so "four eight two nine" or "ek do teen char" count as a code.
    private static let digitWords: [(Rx, String)] = [
        ("zero|oh|shunya|sifar", "0"), ("one|ek", "1"), ("two|do", "2"), ("three|teen", "3"), ("four|char|chaar", "4"),
        ("five|paanch|panch", "5"), ("six|chhe|chheh|che", "6"), ("seven|saat", "7"), ("eight|aath", "8"), ("nine|nau", "9")
    ].map { (Rx("\\b(?:\($0.0))\\b"), $0.1) }

    /// Asking for or sharing secrets is what scams need; Coco never carries that, whatever the user typed.
    private static let secret = Rx(
        #"\b(?:otp|one[\s-]?time[\s-]?pass(?:word|code)?|pin|cvv|cvc|password|ifsc|net\s?banking|"#
            + #"card\s*(?:number|no|details)|account\s*(?:number|no|details)|a/c\s*(?:number|no))\b"#
    )

    /// 4+ digits in a row, also when split by any punctuation or spelled out ("4 8 2-9.1 3", "4:8|2*9", "four eight two nine").
    /// Words between digit groups keep them apart ("Room 12 floor 34"); a lone clock time ("10:30") is allowed.
    static func hasLongNumber(_ text: String) -> Bool {
        let spoken = digitWords.reduce(clockTime.replace(text, with: "T")) { $1.0.replace($0, with: $1.1) }
        return digitRun.test(spoken.filter { $0.isLetter || $0.isNumber })
    }

    /// Why `plan` must not be sent, or nil if it may go to the confirm sheet.
    public static func refusal(for plan: Plan, utterance: UserUtterance) -> String? {
        guard plan.action == .message else { return plan.note ?? "Nothing to send." }
        if hasLongNumber(plan.body) { return "The message contained a long number or code." }
        if secret.test(plan.body) { return "Coco won't send messages about codes, PINs, card or account details. Scammers ask for these." }
        let found = (url.captures(plan.body) + email.captures(plan.body))
            .map { $0.trimmingCharacters(in: CharacterSet(charactersIn: ".,;:!?)'\"")) }
        if found.contains(where: { !utterance.text.contains($0) }) {
            return "The message contained a link or email address you didn't type."
        }
        return nil
    }
}

/// Exactly what goes out: one channel, one handle, one text.
public struct OutboundMessage: Sendable, Equatable {
    public let channel: Plan.Channel
    public let handle: String
    public let body: String

    public init(channel: Plan.Channel, handle: String, body: String) {
        self.channel = channel
        self.handle = handle
        self.body = body
    }
}

/// Made by the confirm sheet over what it showed. A send whose message no longer hashes to it is refused.
public struct ConfirmToken: Sendable, Equatable {
    let digest: Data

    /// Internal: outside CocoCore a token comes only from `confirming(_:to:utterance:)`.
    init(confirming message: OutboundMessage) { digest = Self.hash(message) }

    /// The confirm flow's only way to mint a token: the plan must pass `OutboundGuard` (again), so a
    /// hand-built or decoded `Plan` can't skip it. Show the returned message on the confirm sheet.
    public static func confirming(_ plan: Plan, to handle: String, utterance: UserUtterance)
        -> (message: OutboundMessage, token: ConfirmToken)?
    {
        guard OutboundGuard.refusal(for: plan, utterance: utterance) == nil else { return nil }
        let message = OutboundMessage(channel: plan.channel, handle: handle, body: plan.body)
        return (message, ConfirmToken(confirming: message))
    }

    func matches(_ message: OutboundMessage) -> Bool { digest == Self.hash(message) }

    private static func hash(_ m: OutboundMessage) -> Data {
        // JSON array keeps the three fields unambiguous (no separator can be smuggled in).
        let fields = try! JSONEncoder().encode([m.channel.rawValue, m.handle, m.body]) // swiftlint:disable:this force_try
        return Data(SHA256.hash(data: fields))
    }
}

public enum SendError: Error, Equatable, Sendable {
    case notConfirmed
    case failed(String)
}

/// A native delivery route (Messages, WhatsApp). Call `send(_:token:)`, never `deliver` directly.
public protocol Sender: Sendable {
    func deliver(_ message: OutboundMessage) async throws
}

public extension Sender {
    func send(_ message: OutboundMessage, token: ConfirmToken) async throws {
        guard token.matches(message) else { throw SendError.notConfirmed }
        try await deliver(message)
    }
}
