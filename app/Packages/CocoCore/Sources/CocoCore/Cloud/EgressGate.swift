import Foundation

/// The ONLY place in Coco that may touch the network (enforced by scripts/check-egress.sh in CI).
///
/// Every request is checked before it leaves the Mac:
/// - the host must be on the allowlist;
/// - the body must not contain any OTP held in the vault (also when spaced out, e.g. "4 8 2 9 1 7");
/// - the body must not contain any run of 4+ digits (redaction should have removed them; this catches mistakes);
/// and every attempt, sent or blocked, is written to the ledger the user can inspect.
public actor EgressGate {
    public static let allowedHosts: Set<String> = ["api.anthropic.com"]

    public enum GateError: Error, Equatable, Sendable {
        case hostNotAllowed(String)
        case blocked(String)
        case http(Int, String)
    }

    public let ledger: Ledger
    private let vault: OTPVault
    private let transport: any HTTPTransport

    public init(ledger: Ledger, vault: OTPVault, transport: any HTTPTransport = URLSessionTransport()) {
        self.ledger = ledger
        self.vault = vault
        self.transport = transport
    }

    private static let digitRun = Rx(#"\d{4,}"#)
    private static let numericParams = Rx(#""max_tokens"\s*:\s*\d+"#)

    /// POSTs `body` to https://host/path. `purpose` is the plain-language reason shown in the ledger.
    public func post(host: String, path: String, headers: [String: String], body: Data, purpose: String) async throws -> Data {
        let json = (try? JSONSerialization.jsonObject(with: body)) as? [String: Any]
        let model = json?["model"] as? String ?? "?"
        let preview = Self.preview(json)
        func entry(_ outcome: LedgerEntry.Outcome, _ detail: String?) -> LedgerEntry {
            // A blocked body is exactly the one holding a code or number: never write its text to disk or the UI.
            LedgerEntry(id: UUID(), date: Date(), purpose: purpose, host: host, model: model, bytesUp: body.count, bytesDown: 0,
                        preview: outcome == .blocked ? "[blocked: \(body.count) bytes]" : preview, outcome: outcome, detail: detail)
        }

        guard Self.allowedHosts.contains(host) else {
            await ledger.record(entry(.blocked, "Host not allowed"))
            throw GateError.hostNotAllowed(host)
        }
        let text = String(bytes: body, encoding: .utf8) ?? ""
        if let reason = await violation(in: text) {
            await ledger.record(entry(.blocked, reason))
            throw GateError.blocked(reason)
        }

        var e = entry(.sent, nil)
        do {
            guard let url = URL(string: "https://\(host)\(path)") else { throw GateError.hostNotAllowed(host) }
            let (status, data) = try await transport.post(url: url, headers: headers, body: body)
            e.bytesDown = data.count
            if let usage = ((try? JSONSerialization.jsonObject(with: data)) as? [String: Any])?["usage"] as? [String: Any] {
                e.inputTokens = usage["input_tokens"] as? Int
                e.outputTokens = usage["output_tokens"] as? Int
                e.cacheReadTokens = usage["cache_read_input_tokens"] as? Int
            }
            guard (200 ..< 300).contains(status) else {
                e.outcome = .failed
                e.detail = "HTTP \(status)"
                await ledger.record(e)
                throw GateError.http(status, String(bytes: data.prefix(300), encoding: .utf8) ?? "")
            }
            await ledger.record(e)
            return data
        } catch let error as GateError {
            throw error
        } catch {
            e.outcome = .failed
            e.detail = error.localizedDescription
            await ledger.record(e)
            throw error
        }
    }

    /// Why this payload must not leave, or nil if it is clean.
    func violation(in text: String) async -> String? {
        let compact = text.filter { !$0.isWhitespace && !"-.:".contains($0) }
        for code in await vault.activeCodes() where compact.contains(code) {
            return "Contained a one-time code"
        }
        if Self.digitRun.test(Self.numericParams.replace(text, with: "")) {
            return "Contained an unredacted number"
        }
        return nil
    }

    /// The last user message, i.e. the message content the user would want to inspect.
    static func preview(_ json: [String: Any]?) -> String {
        guard let messages = json?["messages"] as? [[String: Any]], let last = messages.last else { return "" }
        if let s = last["content"] as? String { return String(s.prefix(600)) }
        let blocks = last["content"] as? [[String: Any]] ?? []
        return String(blocks.compactMap { $0["text"] as? String }.joined(separator: "\n").prefix(600))
    }
}

public protocol HTTPTransport: Sendable {
    func post(url: URL, headers: [String: String], body: Data) async throws -> (status: Int, data: Data)
}

public struct URLSessionTransport: HTTPTransport {
    public init() {}

    public func post(url: URL, headers: [String: String], body: Data) async throws -> (status: Int, data: Data) {
        var req = URLRequest(url: url, timeoutInterval: 45)
        req.httpMethod = "POST"
        req.httpBody = body
        for (k, v) in headers { req.setValue(v, forHTTPHeaderField: k) }
        let config = URLSessionConfiguration.ephemeral
        config.urlCache = nil
        config.httpCookieStorage = nil
        let (data, resp) = try await URLSession(configuration: config).data(for: req)
        return ((resp as? HTTPURLResponse)?.statusCode ?? 0, data)
    }
}
