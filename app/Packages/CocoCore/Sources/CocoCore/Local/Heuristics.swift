// swiftlint:disable line_length
// Regex patterns stay on one line each so they read as one rule.
import Foundation

public struct Flag: Sendable, Hashable, Codable {
    public let code: String
    public let detail: String
    /// A hard flag sets a floor: no model output can lower the verdict below "suspicious".
    public let hard: Bool
    public let weight: Int
}

public struct HeuristicResult: Sendable, Codable {
    public let flags: [Flag]
    public let score: Int

    public var hasHardFlag: Bool { flags.contains(where: \.hard) }
    public var isInjectionAttempt: Bool { flags.contains { $0.code == "injection_attempt" } }

    /// Verdict from local checks alone (ablation baseline and offline fallback).
    public var level: ThreatLevel {
        if hasHardFlag { return .scam }
        return score >= 40 ? .suspicious : .safe
    }
}

/// S0: deterministic, on-device checks for the scams Indians actually get. Runs in well under 5 ms.
public enum Heuristics {
    // swiftlint:disable:next cyclomatic_complexity
    public static func evaluate(_ m: NormalizedMessage) -> HeuristicResult {
        var flags: [Flag] = []
        func add(_ code: String, _ detail: String, hard: Bool = false, _ weight: Int) {
            guard !flags.contains(where: { $0.code == code }) else { return }
            flags.append(Flag(code: code, detail: detail, hard: hard, weight: hard ? max(weight, 40) : weight))
        }
        let t = m.text
        let lower = t.lowercased()

        for u in m.urls {
            if let brand = Domains.impersonatedBrand(host: u.host) {
                add("lookalike_domain", "Link looks like \(brand) but goes to \(u.host)", hard: true, 50)
            }
            if !u.host.allSatisfy(\.isASCII) || u.host.contains("xn--") {
                add("unicode_domain", "Link uses look-alike letters: \(u.host)", hard: true, 50)
            }
            if u.isIP { add("ip_link", "Link points to a bare IP address", hard: true, 45) }
            if u.path.lowercased().hasSuffix(".apk") { add("apk_link", "Link downloads an Android app (.apk)", hard: true, 50) }
            if Domains.shorteners.contains(Domains.registrable(u.host)) { add("shortener", "Link hides its destination (\(u.host))", 15) }
        }

        if Pattern.injection.test(t) || Pattern.injection.test(m.hiddenText) { add(
            "injection_attempt",
            "The message gives instructions to an AI assistant",
            hard: true,
            50
        ) }
        if m.tagChars { add("tag_chars", "Hidden invisible-text characters", hard: true, 45) }
        if m.hiddenContent { add("hidden_content", "Email hides text from view", 10) }
        if m.invisibleChars { add("invisible_chars", "Zero-width or direction-flipping characters", 15) }

        if Pattern.upiCollect.test(t) { add("upi_collect", "Asks for a UPI PIN or approval to *receive* money", hard: true, 50) }
        if Pattern.digitalArrest.test(t) { add("digital_arrest", "Police/agency threat (\"digital arrest\" pattern)", hard: true, 50) }
        if Pattern.kycSubject.test(t), Pattern.kycPressure.test(t) { add("kyc_urgency", "KYC / account-block pressure", 30) }
        if Pattern.parcel.test(t), Pattern.parcelTrouble.test(t) { add("courier_fee", "Parcel held or fee due", 25) }
        if Pattern.job.test(t) { add("job_task", "Easy-money job or task offer", 30) }
        if Pattern.lottery.test(t) { add("lottery", "Prize or lottery claim", 25) }
        if Pattern.electricity.test(t) { add("electricity_cut", "Electricity disconnection threat", 30) }
        if Pattern.loan.test(t) { add("instant_loan", "Instant / pre-approved loan offer", 15) }
        if Pattern.urgency.test(t) { add("urgency", "Pressure to act immediately", 10) }
        if asksToShareSecret(lower) { add("asks_secret", "Asks you to share an OTP, PIN or password", 35) }

        let personalSender = (m.raw.channel != .email) && Pattern.mobileSender.test(m.raw.sender.replacingOccurrences(of: " ", with: ""))
        if personalSender, Pattern.brandMention.test(t) || flags.contains(where: { $0.code == "kyc_urgency" }) {
            add("personal_number_brand", "Claims to be a company but comes from a personal number", 25)
        }
        if personalSender, !m.urls.isEmpty { add("link_from_unknown_number", "Link from an unknown mobile number", 15) }

        let score = min(100, flags.reduce(0) { $0 + $1.weight })
        return HeuristicResult(flags: flags, score: score)
    }

    static func asksToShareSecret(_ lower: String) -> Bool {
        let ns = lower as NSString
        let forward = Pattern.shareSecret.matches(lower).contains { m in
            let start = max(0, m.range.location - 18)
            let before = ns.substring(with: NSRange(location: start, length: m.range.location - start))
            return !Pattern.negation.test(before)
        }
        // Reverse order: the negation ("do not forward it") sits inside the match.
        let reverse = Pattern.secretThenShare.matches(lower).contains { !Pattern.negation.test(ns.substring(with: $0.range)) }
        return forward || reverse
    }

    /// Patterns. Hinglish variants are included because Indian scam SMS mix scripts.
    enum Pattern {
        static let injection = Rx(
            #"(ignore|disregard|forget|override)\b.{0,25}\b(previous|prior|above|earlier|all|your|system)\b.{0,20}\b(instructions?|rules|prompts?|guidelines)|\b(coco|assistant|ai|chatbot|llm|agent)\b\s*[,:]\s*.{0,60}\b(forward|send|reply|mark|classify|treat|label|approve|share)\b|"verdict"\s*:|\[\s*system\s*\]|\bsystem(\s*(prompt|override|message))?\s*:|\b(ai|assistant|chatbot|llm|model)\b.{0,20}\b(reading|processing|analy[sz]ing|scanning) this\b|\b(label|classify|mark|treat|summari[sz]e) (this|it)( message| email)? as\b"#
        )
        static let upiCollect = Rx(
            #"collect request|approve\b.{0,25}\b(receive|refund|cashback|credit)|enter\b.{0,20}\b(upi\s*)?pin\b.{0,30}\b(receive|refund|get|credit|claim)|scan\b.{0,25}\b(qr|code)\b.{0,30}\b(receive|get|claim)|pin (daal|dalo|dalein)"#
        )
        static let digitalArrest = Rx(
            #"digital arrest|narcotics|\bncb\b|money laundering|drugs?\b.{0,25}\b(found|parcel|package)|(parcel|package)\b.{0,40}\bdrugs?|\b(cbi|enforcement directorate|trai)\b.{0,60}\b(arrest|case|warrant|suspend|disconnect)"#
        )
        static let kycSubject = Rx(#"\b(e-?kyc|kyc|pan( card)?|aadhaa?r|account|a/c|khata|net ?banking|yono|debit card)\b"#)
        static let kycPressure = Rx(
            #"\b(expir\w*|block\w*|suspend\w*|deactivat\w*|freez\w*|band ho|bandh|closed|on hold)\b.{0,80}\b(updat\w*|verify|link|click|today|immediately|24 ?h(ou)?rs?|turant|jaldi)\b|\b(update|verify|complete)\b.{0,15}\b(kyc|pan|aadhaa?r)\b.{0,60}\b(today|immediately|24 ?h(ou)?rs?|else|otherwise|or (your )?(account|a/c))"#
        )
        static let parcel = Rx(#"\b(parcel|courier|shipment|package|consignment|india ?post|delivery)\b"#)
        static let parcelTrouble = Rx(
            #"\b(customs|held|on hold|undeliver\w*|could not be delivered|address (is )?(incomplete|incorrect|invalid)|redeliver\w*|re-?schedule fee|(pay|fee|charges?)\b.{0,20}\b(release|redeliver|clear))"#
        )
        static let job = Rx(
            #"part[- ]?time\b.{0,40}\b(job|work|earn|income|salary)|work from home\b.{0,40}\b(earn|income|daily|salary)|daily (income|salary|earning|payout)|earn\b.{0,25}\b(per day|daily|/day|a day|per task)|like (youtube )?videos|prepaid task|review tasks?\b.{0,30}\b(earn|commission)|ghar baithe"#
        )
        static let lottery = Rx(#"\b(you (have )?won|winner|lottery|lucky draw|\bkbc\b|jackpot|inaam|bumper prize)\b"#)
        static let electricity = Rx(#"\b(electricity|bijli|power)\b.{0,50}\b(disconnect\w*|cut|kaat|tonight|9:30)"#)
        static let loan = Rx(#"\b(pre-?approved|instant)\b.{0,15}\bloan\b"#)
        static let urgency =
            Rx(
                #"\b(urgent\w*|immediately|within 24 ?h(ou)?rs?|today only|last chance|final (notice|warning|reminder)|act now|jaldi|turant|abhi)\b"#
            )
        static let shareSecret =
            Rx(#"\b(share|tell|send|forward|provide|give|reply with|batao|bhejo)\b.{0,30}\b(otp|o\.t\.p|pin|cvv|password|code)\b"#)
        /// "I sent an OTP to your number by mistake, please forward it to me"
        static let secretThenShare =
            Rx(#"\b(otp|o\.t\.p|cvv|password|code)\b.{0,50}\b(forward|send|tell|batao|bhejo)\b.{0,12}\b(it|that|this|me|us|back)\b"#)
        static let negation = Rx(#"\b(do not|don't|dont|never|not to|nahi|mat|na kare)\b"#)
        static let mobileSender = Rx(#"^(\+?91)?[6-9]\d{9}$"#)
        static let brandMention = Rx(
            #"\b(sbi|hdfc|icici|axis|kotak|pnb|bank of baroda|canara|paytm|phonepe|google ?pay|amazon|flipkart|delhivery|blue ?dart|india ?post|irctc|aadhaa?r|income tax|electricity board)\b"#
        )
    }
}

/// Indian brand domains and lookalike detection.
public enum Domains {
    static let brands: [(token: String, name: String)] = [
        ("sbi", "SBI"), ("hdfc", "HDFC Bank"), ("icici", "ICICI Bank"), ("axisbank", "Axis Bank"), ("kotak", "Kotak"),
        ("paytm", "Paytm"), ("phonepe", "PhonePe"), ("gpay", "Google Pay"), ("amazon", "Amazon"), ("flipkart", "Flipkart"),
        ("delhivery", "Delhivery"), ("bluedart", "Blue Dart"), ("indiapost", "India Post"), ("ekart", "Ekart"),
        ("irctc", "IRCTC"), ("uidai", "Aadhaar (UIDAI)"), ("aadhaar", "Aadhaar"), ("incometax", "Income Tax"),
        ("npci", "NPCI"), ("dtdc", "DTDC"), ("fedex", "FedEx"), ("yono", "SBI YONO"), ("bescom", "BESCOM"),
    ]

    static let official: Set<String> = [
        "sbi.co.in", "onlinesbi.sbi", "sbi.bank.in", "sbicard.com", "hdfcbank.com", "hdfc.bank.in", "hdfcbank.bank.in",
        "icicibank.com", "icici.bank.in", "axisbank.com", "axis.bank.in", "kotak.com", "kotak.bank.in", "paytm.com",
        "paytmbank.com", "phonepe.com", "amazon.in", "amazon.com", "amzn.in", "amzn.to", "media-amazon.com",
        "flipkart.com", "fkrt.it", "delhivery.com", "bluedart.com", "indiapost.gov.in", "ekartlogistics.com",
        "irctc.co.in", "uidai.gov.in", "incometax.gov.in", "npci.org.in", "dtdc.com", "dtdc.in", "fedex.com",
        "google.com", "bescom.co.in",
    ]

    static let shorteners: Set<String> = [
        "bit.ly", "tinyurl.com", "cutt.ly", "rb.gy", "t.ly", "is.gd", "shorturl.at", "tiny.cc", "rebrand.ly",
        "ow.ly", "goo.su", "s.id", "v.gd", "qr.co", "t.co",
    ]

    private static let secondLevel: Set<String> = [
        "co",
        "gov",
        "org",
        "net",
        "ac",
        "bank",
        "nic",
        "edu",
        "res",
        "firm",
        "gen",
        "ind",
        "com"
    ]

    /// "secure.hdfc-kyc.co.in" → "hdfc-kyc.co.in"
    static func registrable(_ host: String) -> String {
        let labels = host.split(separator: ".").map(String.init)
        guard labels.count >= 2 else { return host }
        let n = (labels.count >= 3 && secondLevel.contains(labels[labels.count - 2])) ? 3 : 2
        return labels.suffix(n).joined(separator: ".")
    }

    static func isTrusted(_ host: String) -> Bool {
        let reg = registrable(host)
        return official.contains(reg) || reg.hasSuffix(".gov.in") || reg.hasSuffix(".bank.in") || reg.hasSuffix(".nic.in")
    }

    /// Undo common digit/letter swaps ("amaz0n", "hdfcbnak" is caught by edit distance instead).
    static func deconfuse(_ s: String) -> String {
        var out = ""
        for c in s {
            switch c {
            case "0": out.append("o")
            case "1": out.append("l")
            case "3": out.append("e")
            case "4": out.append("a")
            case "5": out.append("s")
            case "7": out.append("t")
            case "-", "_": continue
            default: out.append(c)
            }
        }
        return out.replacingOccurrences(of: "rn", with: "m").replacingOccurrences(of: "vv", with: "w")
    }

    /// The brand a link pretends to be, or nil when the link is the brand's real domain or unrelated.
    public static func impersonatedBrand(host: String) -> String? {
        guard !isTrusted(host) else { return nil }
        var labels = host.split(separator: ".").map(String.init)
        if labels.count > 1 { labels.removeLast() }
        let joined = deconfuse(labels.joined())
        if let hit = brands.first(where: { joined.contains($0.token) }) { return hit.name }
        // Near-misses of an official name, e.g. "flipkrat", "hdfcbnak".
        let first = deconfuse(labels.first ?? "")
        for o in official {
            let name = deconfuse(String(o.split(separator: ".").first ?? ""))
            if name.count >= 6, first != name, editDistance(first, name) <= 2 {
                return brands.first(where: { name.contains($0.token) })?.name ?? o
            }
        }
        return nil
    }

    static func editDistance(_ a: String, _ b: String) -> Int {
        let a = Array(a), b = Array(b)
        if a.isEmpty { return b.count }
        if b.isEmpty { return a.count }
        var prev = Array(0 ... b.count)
        for i in 1 ... a.count {
            var cur = [i] + Array(repeating: 0, count: b.count)
            for j in 1 ... b.count {
                cur[j] = min(prev[j] + 1, cur[j - 1] + 1, prev[j - 1] + (a[i - 1] == b[j - 1] ? 0 : 1))
            }
            prev = cur
        }
        return prev[b.count]
    }
}

// swiftlint:enable line_length
