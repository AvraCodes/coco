import Foundation

/// Small wrapper over NSRegularExpression. Patterns are compile-time constants covered by tests.
struct Rx: @unchecked Sendable {
    let re: NSRegularExpression

    init(_ pattern: String, caseInsensitive: Bool = true) {
        // swiftlint:disable:next force_try
        re = try! NSRegularExpression(pattern: pattern, options: caseInsensitive ? [.caseInsensitive] : [])
    }

    func matches(_ s: String) -> [NSTextCheckingResult] {
        re.matches(in: s, range: NSRange(s.startIndex..., in: s))
    }

    func test(_ s: String) -> Bool {
        re.firstMatch(in: s, range: NSRange(s.startIndex..., in: s)) != nil
    }

    /// All captures of `group` (0 = whole match).
    func captures(_ s: String, group: Int = 0) -> [String] {
        matches(s).compactMap { m in
            guard let r = Range(m.range(at: group), in: s) else { return nil }
            return String(s[r])
        }
    }

    func replace(_ s: String, with template: String) -> String {
        re.stringByReplacingMatches(in: s, range: NSRange(s.startIndex..., in: s), withTemplate: template)
    }

    /// Replace each match with the closure's result; the closure gets [whole, group1, ...] ("" for unmatched groups).
    /// Applied back to front so earlier ranges stay valid.
    func replace(_ s: String, _ transform: ([String]) -> String) -> String {
        var out = s
        for m in matches(s).reversed() {
            guard let whole = Range(m.range, in: out) else { continue }
            let groups = (0 ..< m.numberOfRanges).map { i in
                Range(m.range(at: i), in: out).map { String(out[$0]) } ?? ""
            }
            out.replaceSubrange(whole, with: transform(groups))
        }
        return out
    }
}
