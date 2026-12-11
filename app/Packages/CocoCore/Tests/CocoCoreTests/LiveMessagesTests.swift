@testable import CocoCore
import Foundation
import SQLite3
import Testing

/// A tiny chat.db lookalike in a temp dir, with only the columns LiveMessages reads.
private struct Fixture {
    let path = FileManager.default.temporaryDirectory.appending(path: "coco chat \(UUID().uuidString).db").path
    private var db: OpaquePointer?

    init() {
        sqlite3_open(path, &db)
        // WAL like the real chat.db: the reader's scans can't make the fixture's writes fail with SQLITE_BUSY.
        sqlite3_busy_timeout(db, 2000)
        exec("PRAGMA journal_mode=WAL")
        exec("""
        CREATE TABLE handle (ROWID INTEGER PRIMARY KEY, id TEXT);
        CREATE TABLE message (ROWID INTEGER PRIMARY KEY, text TEXT, attributedBody BLOB, service TEXT,
                              date INTEGER, is_from_me INTEGER, handle_id INTEGER);
        INSERT INTO handle VALUES (1, '+919800000000'), (2, 'VM-SBIBNK');
        """)
    }

    func exec(_ sql: String) { sqlite3_exec(db, sql, nil, nil, nil) }

    func insert(text: String?, body: Data? = nil, service: String = "SMS", date: Int64 = 0, fromMe: Bool = false, handle: Int = 2) {
        var stmt: OpaquePointer?
        sqlite3_prepare_v2(db, "INSERT INTO message (text, attributedBody, service, date, is_from_me, handle_id) VALUES (?,?,?,?,?,?)",
                           -1, &stmt, nil)
        let transient = unsafeBitCast(-1, to: sqlite3_destructor_type.self)
        if let text { sqlite3_bind_text(stmt, 1, text, -1, transient) }
        if let body { _ = body.withUnsafeBytes { sqlite3_bind_blob(stmt, 2, $0.baseAddress, Int32(body.count), transient) } }
        sqlite3_bind_text(stmt, 3, service, -1, transient)
        sqlite3_bind_int64(stmt, 4, date)
        sqlite3_bind_int(stmt, 5, fromMe ? 1 : 0)
        sqlite3_bind_int(stmt, 6, Int32(handle))
        sqlite3_step(stmt)
        sqlite3_finalize(stmt)
    }

    func close() {
        sqlite3_close(db)
        for suffix in ["", "-wal", "-shm"] { try? FileManager.default.removeItem(atPath: path + suffix) }
    }
}

struct LiveMessagesTests {
    @Test func cursorReturnsOnlyNewIncomingRows() throws {
        let f = Fixture()
        defer { f.close() }
        f.insert(text: "old history")
        let source = try LiveMessages(path: f.path)
        #expect(source.startCursor == 1)

        f.insert(text: "my own reply", fromMe: true)
        f.insert(text: "KYC expires today", service: "SMS")
        f.insert(text: "hi", service: "iMessage", handle: 1)
        let batch = try LiveMessages.rows(dbPath: f.path, after: source.startCursor)
        #expect(batch.messages.map(\.body) == ["KYC expires today", "hi"])
        #expect(batch.messages.map(\.channel) == [.sms, .imessage])
        #expect(batch.messages.map(\.sender) == ["VM-SBIBNK", "+919800000000"])
        #expect(batch.cursor == 4)
        #expect(try LiveMessages.rows(dbPath: f.path, after: batch.cursor).messages.isEmpty)
    }

    @Test func streamYieldsRowsWrittenAfterStart() async throws {
        let f = Fixture()
        defer { f.close() }
        f.insert(text: "old history")
        let stream = try LiveMessages(path: f.path).messages()
        f.insert(text: "new one")
        var iterator = stream.makeAsyncIterator()
        #expect(await iterator.next()?.body == "new one")
    }

    @Test func decodesAttributedBodyWhenTextIsNull() throws {
        let f = Fixture()
        defer { f.close() }
        let typed = NSArchiver.archivedData(withRootObject: NSAttributedString(string: "Your parcel is held, pay ₹25"))
        let keyed = try NSKeyedArchiver.archivedData(withRootObject: NSAttributedString(string: "keyed"), requiringSecureCoding: true)
        f.insert(text: nil, body: typed)
        f.insert(text: nil, body: keyed)
        f.insert(text: "", body: typed) // empty text still falls back to attributedBody
        f.insert(text: nil) // no body yet: held back, not skipped
        let batch = try LiveMessages.rows(dbPath: f.path, after: 0)
        #expect(batch.messages.map(\.body) == ["Your parcel is held, pay ₹25", "keyed", "Your parcel is held, pay ₹25"])
        #expect(batch.cursor == 3)
    }

    @Test func rowsWhoseTextLandsLateAreNotLost() throws {
        let f = Fixture()
        defer { f.close() }
        f.insert(text: "")
        f.insert(text: "next one")
        var batch = try LiveMessages.rows(dbPath: f.path, after: 0)
        #expect(batch.messages.map(\.body) == ["next one"])
        #expect(batch.cursor == 0)
        f.exec("UPDATE message SET text = 'late text' WHERE ROWID = 1")
        batch = try LiveMessages.rows(dbPath: f.path, after: batch.cursor)
        #expect(batch.messages.map(\.body) == ["late text", "next one"])
        #expect(batch.cursor == 2)
        // A row that never gets text stops holding the cursor once enough newer rows arrive.
        f.insert(text: nil)
        for _ in 0 ..< 6 { f.insert(text: "x") }
        #expect(try LiveMessages.rows(dbPath: f.path, after: 2).cursor == 9 - LiveMessages.holdBack)
    }

    @Test func streamYieldsLateTextOnceAndNoDuplicates() async throws {
        let f = Fixture()
        defer { f.close() }
        let stream = try LiveMessages(path: f.path).messages()
        f.insert(text: nil)
        f.insert(text: "first")
        var iterator = stream.makeAsyncIterator()
        #expect(await iterator.next()?.body == "first")
        f.exec("UPDATE message SET text = 'late' WHERE ROWID = 1")
        #expect(await iterator.next()?.body == "late")
        f.insert(text: "third")
        #expect(await iterator.next()?.body == "third")
    }

    @Test func typedstreamParserHandlesLongTextAndGarbage() {
        let long = String(repeating: "KYC pending, update now. ", count: 20) // > 255 bytes: multi-byte length
        let typed = NSArchiver.archivedData(withRootObject: NSAttributedString(string: long))
        #expect(LiveMessages.typedstreamString(typed) == long)
        #expect(LiveMessages.typedstreamString(Data("NSString+".utf8)) == nil)
        #expect(LiveMessages.typedstreamString(Data([0x00, 0xFF, 0x2B])) == nil)
    }

    @Test func typedstreamParserSurvivesMalformedBlobs() {
        let head = Array("NSString".utf8) + [0x01, 0x94, 0x84, 0x01, 0x2B]
        for tail: [UInt8] in [
            [], // truncated right after '+'
            [0x81, 0x05], // 2-byte length with only 1 byte left
            [0x82, 0xFF, 0xFF, 0xFF, 0x7F, 0x41], // huge 4-byte length
            [0x82, 0xFF, 0xFF, 0xFF, 0xFF], // max 4-byte length, no data
            [0x03, 0xFF, 0xFE, 0xC0], // invalid UTF-8
            [0x00], // zero length
        ] {
            #expect(LiveMessages.typedstreamString(Data(head + tail)) == nil)
        }
        #expect(LiveMessages.typedstreamString(Data(head + [0x02, 0x68, 0x69])) == "hi")
    }

    @Test func convertsAppleEpochNanosAndSeconds() {
        let expected = Date(timeIntervalSince1970: 1_765_000_000)
        let seconds = Int64(expected.timeIntervalSinceReferenceDate)
        #expect(LiveMessages.appleDate(seconds) == expected)
        #expect(LiveMessages.appleDate(seconds * 1_000_000_000) == expected)
    }

    @Test func missingDatabaseMeansNoFullDiskAccess() {
        #expect(throws: LiveMessagesError.noFullDiskAccess) { try LiveMessages(path: "/nonexistent/chat.db") }
        #expect(!LiveMessages.hasFullDiskAccess(path: "/nonexistent/chat.db"))
    }
}
