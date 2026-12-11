import Foundation
import NaturalLanguage

/// Replaces personal values with typed placeholders that keep the scam signal ("a UPI ID", "an amount of 1K–10K")
/// but carry no digits a model could leak. Runs before anything leaves the Mac.
public enum Redactor {
    private static let url = Rx(#"(?:https?://)?((?:[\p{L}\p{N}\-]+\.)+[\p{L}\-]{2,})(/[^\s?#]*)?(\?[^\s#]*)?(#\S*)?"#)
    private static let email = Rx(#"[\w.+\-]+@([\w\-]+(?:\.[\w\-]+)+)"#)
    private static let upi = Rx(#"(?<![\[\w.\-])[\w.\-]{2,}@([A-Za-z]{2,})\b"#)
    private static let mobile = Rx(#"(?<!\d)(?:\+?91[\s\-]?)?[6-9]\d{4}[\s\-]?\d{5}(?!\d)"#)
    private static let tollFree = Rx(#"(?<!\d)1[\s\-]?[89]00[\s\-]?\d{3}[\s\-]?\d{3,4}(?!\d)"#)
    private static let amount = Rx(#"(?:₹|\b(?:rs\.?|inr))\s?((?:\d{1,3}(?:,\d{2,3})+|\d+)(?:\.\d{1,2})?)(?:\s?(lakh|lac|k|cr|crore))?"#)
    private static let account =
        Rx(#"(?:a/c|acct|account|card|ac no\.?|a/c no\.?)\s*(?:no\.?|number|ending(?: with)?)?\s*[:#]?\s*[xX*•]*\d{2,}"#)
    private static let masked = Rx(#"[xX*•]{2,}\d{2,6}"#)
    private static let longNumber = Rx(#"\d(?:[ \-]?\d){3,}"#)
    private static let digitRun = Rx(#"\d{4,}"#)

    public struct Result: Sendable {
        public let text: String
        public let counts: [String: Int]
    }

    public static func redact(_ text: String, otps: [String] = [], names: Bool = true) -> Result {
        var counts: [String: Int] = [:]
        func bump(_ k: String) { counts[k, default: 0] += 1 }
        var s = text

        // 1. OTPs first, including split forms like "4 8 2 9 1 7".
        for code in otps where !code.isEmpty {
            let spaced = code.map(String.init).joined(separator: "[ .:\\-]?")
            let rx = Rx("(?<!\\d)" + spaced + "(?!\\d)")
            if rx.test(s) { bump("otp"); s = rx.replace(s, with: "[OTP]") }
        }
        // 2. URLs keep host + path shape; query strings dropped (they carry tokens and personal IDs).
        // Digit runs become "[N]": "sbi2024-kyc.xyz" still reads as a lookalike but can't trip the egress gate.
        s = url.replace(s) { g in
            g[0].contains("@") ? g[0] : digitRun.replace(g[1] + g[2], with: "[N]") + (g[3].isEmpty ? "" : "?[QUERY]")
        }
        s = email.replace(s) { g in bump("email"); return "[EMAIL@\(g[1].lowercased())]" }
        s = upi.replace(s) { g in g[0].hasPrefix("[") ? g[0] : { bump("upi"); return "[UPI@\(g[1].lowercased())]" }() }
        s = tollFree.replace(s) { _ in bump("phone"); return "[PHONE_TOLLFREE]" }
        s = mobile.replace(s) { _ in bump("phone"); return "[PHONE_MOBILE]" }
        s = amount.replace(s) { g in bump("amount"); return "[AMOUNT_\(bucket(g[1], unit: g[2]))]" }
        s = account.replace(s) { _ in bump("account"); return "[ACCOUNT]" }
        s = masked.replace(s) { _ in bump("account"); return "[ACCOUNT]" }
        s = longNumber.replace(s) { _ in bump("number"); return "[NUM]" }
        if names { s = redactNames(s, bump: bump) }
        return Result(text: s, counts: counts)
    }

    static func bucket(_ raw: String, unit: String) -> String {
        var v = Double(raw.replacingOccurrences(of: ",", with: "")) ?? 0
        switch unit.lowercased() {
        case "k": v *= 1e3
        case "lakh", "lac": v *= 1e5
        case "cr", "crore": v *= 1e7
        default: break
        }
        switch v {
        case ..<100: return "UNDER_100"
        case ..<1e3: return "100_TO_1K"
        case ..<1e4: return "1K_TO_10K"
        case ..<1e5: return "10K_TO_1L"
        default: return "OVER_1L"
        }
    }

    private static func redactNames(_ s: String, bump: (String) -> Void) -> String {
        let tagger = NLTagger(tagSchemes: [.nameType])
        tagger.string = s
        var ranges: [Range<String.Index>] = []
        tagger.enumerateTags(in: s.startIndex ..< s.endIndex, unit: .word, scheme: .nameType,
                             options: [.omitWhitespace, .omitPunctuation, .joinNames])
        { tag, r in
            if tag == .personalName, !s[r].hasPrefix("[") { ranges.append(r) }
            return true
        }
        var out = s
        var ids: [String: Int] = [:]
        for r in ranges.reversed() {
            let name = String(s[r])
            let n = ids[name] ?? (ids.count + 1)
            ids[name] = n
            bump("name")
            out.replaceSubrange(r, with: "[PERSON_\(n)]")
        }
        return out
    }
}
