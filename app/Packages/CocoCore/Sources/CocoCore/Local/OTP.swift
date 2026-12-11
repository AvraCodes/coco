// swiftlint:disable line_length
// Regex patterns stay on one line each so they read as one rule.
import Foundation

public struct OTPCode: Sendable, Hashable, Codable {
    public let code: String
    public let service: String?
}

/// Finds one-time codes locally. OTPs never go to any model, ever.
public enum OTPExtractor {
    private static let keywordThenCode = Rx(
        #"(?:otp|o\.t\.p|one[- ]time (?:password|code|pin)|verification code|security code|login code|auth(?:entication)? code|\bcode\b|passcode|ओटीपी|पासवर्ड)\D{0,45}?(?<![\d])(\d(?:[ .:-]?\d){3,7})(?!\d)"#
    )
    private static let codeThenKeyword = Rx(
        #"(?<!\d)(\d{4,8})(?!\d)\D{0,20}?(?:is (?:your|the)|is ur|as your)\s*(?:\w+\s){0,3}?(?:otp|code|verification|one[- ]time|pin|password)"#
    )
    /// "OTP for your txn of Rs 799 at NETFLIX is 220917"
    private static let keywordIsCode = Rx(#"(?:otp|code|password)\b[^.\n]{0,60}?\bis\s*:?\s*(\d{4,8})(?!\d)"#)
    private static let prefixed = Rx(#"\b[A-Z]{1,3}-(\d{4,8})\b"#, caseInsensitive: false)
    private static let serviceFor = Rx(
        #"\b(?:for|on|to|at)\s+(?:your\s+)?([A-Z][\w&.]{1,20}(?:\s[A-Z][\w&.]{1,20})?)"#,
        caseInsensitive: false
    )

    public static func extract(from text: String, sender: String? = nil) -> [OTPCode] {
        var codes: [String] = []
        for c in keywordThenCode.captures(text, group: 1) + codeThenKeyword.captures(text, group: 1) + keywordIsCode.captures(
            text,
            group: 1
        ) + prefixed.captures(text, group: 1) {
            let digits = c.filter(\.isNumber)
            if (4 ... 8).contains(digits.count), !codes.contains(digits) { codes.append(digits) }
        }
        let service = serviceFor.captures(text, group: 1).first ?? sender.map(senderLabel)
        return codes.map { OTPCode(code: $0, service: service) }
    }

    /// "VM-SWIGGY-S" → "SWIGGY"
    static func senderLabel(_ s: String) -> String {
        let parts = s.split(separator: "-")
        return parts.count >= 2 ? String(parts[1]) : s
    }
}

/// Holds recent OTPs in memory only (never on disk), so the egress gate can refuse to send them anywhere.
public actor OTPVault {
    public static let ttl: TimeInterval = 600
    private var items: [(code: OTPCode, at: Date)] = []

    public init() {}

    public func add(_ codes: [OTPCode], at date: Date = Date()) {
        prune(now: date)
        items.append(contentsOf: codes.map { ($0, date) })
    }

    public func activeCodes(now: Date = Date()) -> [String] {
        prune(now: now)
        return items.map(\.code.code)
    }

    public func latest(now: Date = Date()) -> OTPCode? {
        prune(now: now)
        return items.last?.code
    }

    private func prune(now: Date) {
        items.removeAll { now.timeIntervalSince($0.at) > Self.ttl }
    }
}

// swiftlint:enable line_length
