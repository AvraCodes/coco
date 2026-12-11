import Foundation
import SQLite3

public enum LiveMessagesError: Error {
    /// chat.db could not be opened or read: Coco lacks Full Disk Access (or Messages has never run).
    case noFullDiskAccess
}

/// New iMessages and SMS from `~/Library/Messages/chat.db`, opened strictly read-only. Starts at the newest row: never replays history.
public struct LiveMessages: InboxSource {
    public let name = "Messages"
    public let path: String
    let startCursor: Int64

    public static let defaultPath = URL.homeDirectory.appending(path: "Library/Messages/chat.db").path

    public init(path: String = defaultPath) throws {
        self.path = path
        startCursor = try Self.maxRowID(dbPath: path)
    }

    public static func hasFullDiskAccess(path: String = defaultPath) -> Bool {
        (try? maxRowID(dbPath: path)) != nil
    }

    public func messages() -> AsyncStream<RawMessage> {
        let path = path, start = startCursor
        return AsyncStream { continuation in
            let (ticks, tick) = AsyncStream<Void>.makeStream(bufferingPolicy: .bufferingNewest(1))
            // New rows land in the -wal first; chat.db itself changes only on checkpoint.
            let watchers = [path, path + "-wal"].compactMap { file -> DispatchSourceFileSystemObject? in
                let fd = open(file, O_EVTONLY)
                guard fd >= 0 else { return nil }
                let source = DispatchSource.makeFileSystemObjectSource(fileDescriptor: fd, eventMask: [.write, .extend], queue: .global())
                source.setEventHandler { tick.yield() }
                source.setCancelHandler { close(fd) }
                source.resume()
                return source
            }
            // Fallback: the -wal can be replaced, which silently kills its watcher.
            let poll = Task {
                while !Task.isCancelled {
                    try? await Task.sleep(for: .seconds(5))
                    tick.yield()
                }
            }
            let reader = Task {
                var cursor = start
                // Rows past the cursor are read again on the next scan; this keeps them from being yielded twice.
                var seen: Set<String> = []
                for await _ in ticks {
                    guard let batch = try? Self.rows(dbPath: path, after: cursor) else { continue }
                    cursor = batch.cursor
                    for message in batch.messages where !seen.contains(message.id) {
                        continuation.yield(message)
                    }
                    seen = Set(batch.messages.map(\.id))
                }
            }
            continuation.onTermination = { _ in
                watchers.forEach { $0.cancel() }
                poll.cancel()
                reader.cancel()
                tick.finish()
            }
        }
    }

    // MARK: Pure reads (take a db path so tests can use a fixture)

    static func maxRowID(dbPath: String) throws -> Int64 {
        try query(dbPath, "SELECT IFNULL(MAX(ROWID), 0) FROM message") { stmt in
            sqlite3_step(stmt) == SQLITE_ROW ? sqlite3_column_int64(stmt, 0) : 0
        }
    }

    /// How many of the newest rows are re-scanned while one of them still has no text.
    static let holdBack: Int64 = 5

    /// Incoming messages with ROWID > `after`, and the new cursor. The cursor moves past sent and finished rows,
    /// but stops before an incoming row whose text hasn't landed yet (within the last `holdBack` rows), so the
    /// next scan picks it up; messages past the cursor come back again then, so callers dedupe by id.
    static func rows(dbPath: String, after: Int64) throws -> (messages: [RawMessage], cursor: Int64) {
        let sql = """
        SELECT m.ROWID, m.text, m.attributedBody, m.service, m.date, m.is_from_me, h.id
        FROM message m LEFT JOIN handle h ON h.ROWID = m.handle_id
        WHERE m.ROWID > ? ORDER BY m.ROWID
        """
        return try query(dbPath, sql) { stmt in
            sqlite3_bind_int64(stmt, 1, after)
            var cursor = after, firstEmpty: Int64?, out: [RawMessage] = []
            while true {
                let rc = sqlite3_step(stmt)
                if rc == SQLITE_DONE { break }
                // A partial scan (e.g. SQLITE_BUSY) is thrown away whole, so the cursor and dedupe stay consistent.
                guard rc == SQLITE_ROW else { throw LiveMessagesError.noFullDiskAccess }
                let rowID = sqlite3_column_int64(stmt, 0)
                cursor = rowID
                guard sqlite3_column_int64(stmt, 5) == 0 else { continue }
                let body = text(stmt, 1).flatMap { $0.isEmpty ? nil : $0 } ?? blob(stmt, 2).flatMap(decodeAttributedBody)
                guard let body, !body.isEmpty else {
                    firstEmpty = firstEmpty ?? rowID
                    continue
                }
                out.append(RawMessage(
                    id: "chatdb-\(rowID)",
                    channel: text(stmt, 3) == "iMessage" ? .imessage : .sms,
                    sender: text(stmt, 6) ?? "unknown",
                    body: body,
                    receivedAt: appleDate(sqlite3_column_int64(stmt, 4))
                ))
            }
            if let firstEmpty { cursor = max(after, firstEmpty - 1, cursor - holdBack) }
            return (out, cursor)
        }
    }

    /// `attributedBody` is a typedstream (NSArchiver) NSAttributedString; newer rows may be keyed archives.
    static func decodeAttributedBody(_ data: Data) -> String? {
        if data.starts(with: Data("bplist".utf8)) {
            return (try? NSKeyedUnarchiver.unarchivedObject(ofClass: NSAttributedString.self, from: data))?.string
        }
        return typedstreamString(data)
    }

    /// Reads the first NSString out of a typedstream by hand. NSUnarchiver raises an uncatchable
    /// Objective-C exception on unknown classes, which would crash the app on one odd message.
    /// Layout after the "NSString" class name: … 0x2B ('+'), length (1 byte, or 0x81 + UInt16 LE, or 0x82 + UInt32 LE), UTF-8.
    static func typedstreamString(_ data: Data) -> String? {
        let b = [UInt8](data)
        guard let name = b.firstRange(of: Array("NSString".utf8)),
              var i = b[name.upperBound...].firstIndex(of: 0x2B)
        else { return nil }
        i += 1
        guard i < b.count else { return nil }
        var length = Int(b[i])
        i += 1
        if length == 0x81 || length == 0x82 {
            let width = length == 0x81 ? 2 : 4
            guard i + width <= b.count else { return nil }
            length = b[i ..< i + width].reversed().reduce(0) { $0 << 8 | Int($1) }
            i += width
        }
        guard length > 0, i + length <= b.count else { return nil }
        return String(bytes: b[i ..< i + length], encoding: .utf8)
    }

    /// Apple epoch (2001-01-01): nanoseconds on modern macOS, seconds on old rows.
    static func appleDate(_ value: Int64) -> Date {
        Date(timeIntervalSinceReferenceDate: value > 1_000_000_000_000 ? Double(value) / 1e9 : Double(value))
    }

    private static func query<T>(_ path: String, _ sql: String, _ body: (OpaquePointer) throws -> T) throws -> T {
        var db: OpaquePointer?
        defer { sqlite3_close(db) }
        let uri = URL(fileURLWithPath: path).absoluteString + "?mode=ro"
        var stmt: OpaquePointer?
        defer { sqlite3_finalize(stmt) }
        guard sqlite3_open_v2(uri, &db, SQLITE_OPEN_READONLY | SQLITE_OPEN_URI, nil) == SQLITE_OK,
              sqlite3_prepare_v2(db, sql, -1, &stmt, nil) == SQLITE_OK, let stmt
        else { throw LiveMessagesError.noFullDiskAccess }
        return try body(stmt)
    }

    private static func text(_ stmt: OpaquePointer, _ col: Int32) -> String? {
        sqlite3_column_text(stmt, col).map { String(cString: $0) }
    }

    private static func blob(_ stmt: OpaquePointer, _ col: Int32) -> Data? {
        guard let bytes = sqlite3_column_blob(stmt, col) else { return nil }
        return Data(bytes: bytes, count: Int(sqlite3_column_bytes(stmt, col)))
    }
}
