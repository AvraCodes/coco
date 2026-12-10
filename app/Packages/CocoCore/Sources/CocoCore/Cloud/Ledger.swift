import Foundation

/// One row of "What left your Mac".
public struct LedgerEntry: Codable, Sendable, Identifiable, Hashable {
    public enum Outcome: String, Codable, Sendable { case sent, blocked, failed }

    public let id: UUID
    public let date: Date
    public let purpose: String
    public let host: String
    public let model: String
    public let bytesUp: Int
    public var bytesDown: Int
    /// The redacted text that was sent (what the user can inspect).
    public let preview: String
    public var outcome: Outcome
    public var detail: String?
    public var inputTokens: Int?
    public var outputTokens: Int?
    public var cacheReadTokens: Int?
}

/// Append-only log of every network request. Kept in memory and, when a file is given, as JSON lines (0600).
public actor Ledger {
    private(set) var entries: [LedgerEntry] = []
    private let fileURL: URL?
    private var observers: [UUID: AsyncStream<LedgerEntry>.Continuation] = [:]

    public init(fileURL: URL? = nil) {
        self.fileURL = fileURL
        if let fileURL, let data = try? Data(contentsOf: fileURL) {
            let d = JSONDecoder()
            d.dateDecodingStrategy = .iso8601
            entries = data.split(separator: UInt8(ascii: "\n")).compactMap { try? d.decode(LedgerEntry.self, from: Data($0)) }
        }
    }

    public func all() -> [LedgerEntry] { entries }

    public var sentCount: Int { entries.filter { $0.outcome == .sent }.count }
    public var blockedCount: Int { entries.filter { $0.outcome == .blocked }.count }

    public func updates() -> AsyncStream<LedgerEntry> {
        let id = UUID()
        return AsyncStream { c in
            observers[id] = c
            c.onTermination = { [weak self] _ in Task { await self?.removeObserver(id) } }
        }
    }

    private func removeObserver(_ id: UUID) { observers[id] = nil }

    func record(_ e: LedgerEntry) {
        entries.append(e)
        observers.values.forEach { $0.yield(e) }
        guard let fileURL else { return }
        let enc = JSONEncoder()
        enc.dateEncodingStrategy = .iso8601
        guard var line = try? enc.encode(e) else { return }
        line.append(UInt8(ascii: "\n"))
        let fm = FileManager.default
        if !fm.fileExists(atPath: fileURL.path) {
            try? fm.createDirectory(at: fileURL.deletingLastPathComponent(), withIntermediateDirectories: true)
            fm.createFile(atPath: fileURL.path, contents: nil, attributes: [.posixPermissions: 0o600])
        }
        if let h = try? FileHandle(forWritingTo: fileURL) {
            defer { try? h.close() }
            _ = try? h.seekToEnd()
            try? h.write(contentsOf: line)
        }
    }

    public func clear() {
        entries.removeAll()
        if let fileURL { try? FileManager.default.removeItem(at: fileURL) }
    }
}
