// swiftlint:disable line_length
// Regex patterns stay on one line each so they read as one rule.
import Foundation

public struct FoundURL: Sendable, Hashable, Codable {
    public let text: String
    public let host: String
    public let path: String
    public let isIP: Bool
}

/// Visible, normalized text plus the signals lost while cleaning it.
public struct NormalizedMessage: Sendable, Hashable {
    public let raw: RawMessage
    public let text: String
    public let urls: [FoundURL]
    /// HTML hid text from the reader (display:none, white text, zero size).
    public let hiddenContent: Bool
    /// The hidden text itself: never shown or sent, but scanned for instructions aimed at an AI.
    public let hiddenText: String
    /// Zero-width / bidi characters were stripped.
    public let invisibleChars: Bool
    /// Unicode tag characters (U+E0000–E007F) were stripped: no legitimate message uses them.
    public let tagChars: Bool
}

public enum Normalizer {
    public static func normalize(_ m: RawMessage) -> NormalizedMessage {
        var text = m.body
        var hiddenText = ""
        if m.isHTML == true || looksLikeHTML(text) {
            (text, hiddenText) = stripHTML(text)
        }
        let (visible, invisible, tags) = stripInvisibles(text)
        text = visible.precomposedStringWithCompatibilityMapping
        text = newlines.replace(spaces.replace(text, with: " "), with: "\n").trimmingCharacters(in: .whitespacesAndNewlines)
        return NormalizedMessage(
            raw: m, text: text, urls: URLFinder.find(in: text),
            hiddenContent: !hiddenText.isEmpty, hiddenText: hiddenText, invisibleChars: invisible, tagChars: tags
        )
    }

    private static let spaces = Rx(#"[ \t\x{00A0}]+"#)
    private static let newlines = Rx(#"\s*\n\s*"#)
    private static let htmlHint = Rx(#"<(html|body|div|p|br|span|table|a)\b"#)
    private static let comments = Rx(#"<!--[\s\S]*?-->"#)
    private static let blocks = Rx(#"<(script|style|head|title)\b[^>]*>[\s\S]*?</\1\s*>"#)
    private static let hiddenEl = Rx(
        #"<(\w+)\b[^>]*style\s*=\s*["'][^"']*(display\s*:\s*none|visibility\s*:\s*hidden|font-size\s*:\s*0|opacity\s*:\s*0(?![.\d])|color\s*:\s*(#fff\b|#ffffff|white)|max-height\s*:\s*0)[^"']*["'][^>]*>[\s\S]*?</\1\s*>"#
    )
    private static let anchors = Rx(#"<a\b[^>]*href\s*=\s*["']([^"']+)["'][^>]*>([\s\S]*?)</a\s*>"#)
    private static let breaks = Rx(#"<(br|/p|/div|/tr|/li|/h\d)\b[^>]*>"#)
    private static let tags = Rx(#"<[^>]+>"#)
    private static let numericEntity = Rx(#"&#(x?)([0-9a-f]+);"#)

    static func looksLikeHTML(_ s: String) -> Bool { htmlHint.test(s) }

    static func stripHTML(_ html: String) -> (visible: String, hidden: String) {
        var s = comments.replace(html, with: " ")
        s = blocks.replace(s, with: " ")
        let hidden = hiddenEl.captures(s).map { decodeEntities(tags.replace($0, with: " ")) }
            .joined(separator: " ").trimmingCharacters(in: .whitespacesAndNewlines)
        s = hiddenEl.replace(s, with: " ")
        // Show where links really go: phishing hides the real target behind friendly text.
        s = anchors.replace(s) { g in
            let label = tags.replace(g[2], with: "")
            return g[1].lowercased().hasPrefix("mailto:") ? label : "\(label) (\(g[1]))"
        }
        s = breaks.replace(s, with: "\n")
        s = tags.replace(s, with: " ")
        return (decodeEntities(s), hidden.isEmpty && hiddenEl.test(html) ? " " : hidden)
    }

    static func decodeEntities(_ s: String) -> String {
        var out = s
        for (k, v) in [
            "&nbsp;": " ",
            "&lt;": "<",
            "&gt;": ">",
            "&quot;": "\"",
            "&#39;": "'",
            "&apos;": "'",
            "&rsquo;": "’",
            "&zwnj;": "\u{200C}"
        ] {
            out = out.replacingOccurrences(of: k, with: v, options: .caseInsensitive)
        }
        out = numericEntity.replace(out) { g in
            guard let v = UInt32(g[2], radix: g[1].isEmpty ? 10 : 16), let u = Unicode.Scalar(v) else { return g[0] }
            return String(Character(u))
        }
        return out.replacingOccurrences(of: "&amp;", with: "&", options: .caseInsensitive)
    }

    static func stripInvisibles(_ s: String) -> (String, invisible: Bool, tags: Bool) {
        var invisible = false, tags = false
        var scalars = String.UnicodeScalarView()
        for u in s.unicodeScalars {
            switch u.value {
            case 0xE0000 ... 0xE007F:
                tags = true
            case 0x00AD, 0x200B ... 0x200F, 0x202A ... 0x202E, 0x2060 ... 0x2064, 0x2066 ... 0x2069, 0xFEFF:
                invisible = true
            default:
                scalars.append(u)
            }
        }
        return (String(scalars), invisible, tags)
    }
}

public enum URLFinder {
    private static let pattern = Rx(
        #"(?<![@\w.\-])((?:https?://)\d{1,3}(?:\.\d{1,3}){3}(?::\d+)?(?:/[^\s<>"')\]]*)?|(?:https?://)?(?:[\p{L}\p{N}\-]+\.)+(?:\p{L}{2,}|xn--[a-z0-9\-]+)(?![\p{L}\p{N}])(?::\d+)?(?:/[^\s<>"')\]]*)?)"#
    )
    private static let ipHost = Rx(#"^\d{1,3}(\.\d{1,3}){3}$"#)
    static let knownTLDs: Set<String> = [
        "com", "in", "net", "org", "co", "io", "info", "xyz", "top", "site", "online", "live", "app", "link", "me", "ly",
        "to", "gl", "cc", "biz", "club", "shop", "store", "icu", "vip", "buzz", "tk", "ml", "ga", "cf", "gq", "ru", "cn",
        "pw", "ws", "bank", "gov", "sbi", "us", "uk", "ai", "dev", "page", "click", "today", "support", "help", "work",
        "loan", "win", "bid", "cyou", "rest", "fun", "space", "website", "tech", "pro", "asia", "id", "ph", "pk", "bd",
        "lk", "np", "eu", "de", "fr", "it", "es", "nl", "au", "ca", "sg", "ae", "hk", "tv", "mobi", "name", "services",
    ]

    public static func find(in text: String) -> [FoundURL] {
        var seen = Set<String>()
        return pattern.captures(text, group: 1).compactMap { raw in
            let trimmed = raw.trimmingCharacters(in: CharacterSet(charactersIn: ".,;:!?"))
            var rest = trimmed
            for scheme in ["https://", "http://"] where rest.lowercased().hasPrefix(scheme) {
                rest = String(rest.dropFirst(scheme.count))
            }
            let hostEnd = rest.firstIndex(where: { $0 == "/" || $0 == ":" }) ?? rest.endIndex
            var host = rest[..<hostEnd].lowercased()
            if host.hasPrefix("www.") { host.removeFirst(4) }
            let path = String(rest[hostEnd...])
            let isIP = ipHost.test(host)
            let tld = host.split(separator: ".").last.map(String.init) ?? ""
            guard isIP || knownTLDs.contains(tld) || tld.hasPrefix("xn--") || !tld.allSatisfy(\.isASCII),
                  seen.insert(host + path).inserted else { return nil }
            return FoundURL(text: trimmed, host: host, path: path, isIP: isIP)
        }
    }
}

// swiftlint:enable line_length
