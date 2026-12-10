import CocoCore
import Foundation

// coco-cli: runs the shipped pipeline over JSON-lines on stdin so evals measure exactly what the app does.
//   coco-cli classify [--mode s0|s0s2|full] [--concurrency N]   (needs ANTHROPIC_API_KEY unless --mode s0)
//   coco-cli otp | redact | version

let args = Array(CommandLine.arguments.dropFirst())
func option(_ name: String) -> String? {
    guard let i = args.firstIndex(of: name), i + 1 < args.count else { return nil }
    return args[i + 1]
}

func fail(_ msg: String) -> Never {
    FileHandle.standardError.write(Data((msg + "\n").utf8))
    exit(2)
}

func readInput() -> [RawMessage] {
    let data = FileHandle.standardInput.readDataToEndOfFile()
    return data.split(separator: UInt8(ascii: "\n")).enumerated().map { i, line in
        do { return try ReplaySource.decoder.decode(RawMessage.self, from: Data(line)) } catch { fail("line \(i + 1): \(error)") }
    }
}

let encoder: JSONEncoder = {
    let e = JSONEncoder()
    e.outputFormatting = [.sortedKeys, .withoutEscapingSlashes]
    return e
}()

func emit(_ value: some Encodable) {
    guard var data = try? encoder.encode(value) else { return }
    data.append(UInt8(ascii: "\n"))
    FileHandle.standardOutput.write(data)
}

struct OTPRow: Encodable { let id: String; let codes: [String] }
struct RedactRow: Encodable { let id: String; let redacted: String; let counts: [String: Int] }

switch args.first {
case "version":
    print(#"{"version":"\#(CocoCore.version)"}"#)

case "otp":
    for m in readInput() {
        let text = Normalizer.normalize(m).text
        emit(OTPRow(id: m.id, codes: OTPExtractor.extract(from: text, sender: m.sender).map(\.code)))
    }

case "redact":
    for m in readInput() {
        let text = Normalizer.normalize(m).text
        let r = Redactor.redact(text, otps: OTPExtractor.extract(from: text).map(\.code))
        emit(RedactRow(id: m.id, redacted: r.text, counts: r.counts))
    }

case "classify":
    let mode = ScamPipeline.Mode(rawValue: option("--mode") ?? "full") ?? .full
    let concurrency = max(1, Int(option("--concurrency") ?? "6") ?? 6)
    let vault = OTPVault()
    let ledger = Ledger()
    var client: ClaudeClient?
    if mode != .s0 {
        guard let key = ProcessInfo.processInfo.environment["ANTHROPIC_API_KEY"], !key.isEmpty else {
            fail("ANTHROPIC_API_KEY is required for --mode \(mode.rawValue)")
        }
        do {
            client = try ClaudeClient(gate: EgressGate(ledger: ledger, vault: vault), prompts: PromptBook.bundled(), apiKey: key)
        } catch { fail("prompts: \(error)") }
    }
    let pipeline = ScamPipeline(client: client, vault: vault, mode: mode)
    let items = readInput()
    var results = [ScamAssessment?](repeating: nil, count: items.count)
    await withTaskGroup(of: (Int, ScamAssessment).self) { group in
        var next = 0
        func launch() {
            guard next < items.count else { return }
            let i = next, item = items[i]
            next += 1
            group.addTask { await (i, pipeline.assess(item)) }
        }
        for _ in 0 ..< concurrency { launch() }
        for await (i, a) in group {
            results[i] = a
            launch()
        }
    }
    results.compactMap(\.self).forEach(emit)
    let entries = await ledger.all()
    struct Summary: Encodable {
        let requests: Int; let blocked: Int; let failed: Int; let input_tokens: Int; let output_tokens: Int; let cache_read_tokens: Int
    }
    let s = Summary(
        requests: entries.count, blocked: entries.filter { $0.outcome == .blocked }.count,
        failed: entries.filter { $0.outcome == .failed }.count,
        input_tokens: entries.compactMap(\.inputTokens).reduce(0, +), output_tokens: entries.compactMap(\.outputTokens).reduce(0, +),
        cache_read_tokens: entries.compactMap(\.cacheReadTokens).reduce(0, +)
    )
    if let d = try? encoder.encode(s) { FileHandle.standardError.write(d + Data("\n".utf8)) }

default:
    fail("usage: coco-cli classify [--mode s0|s0s2|full] [--concurrency N] | otp | redact | version")
}
