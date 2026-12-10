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
        try? FileManager.default.removeItem(atPath: path)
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
        f.insert(text: nil) // no body at all: skipped
        let batch = try LiveMessages.rows(dbPath: f.path, after: 0)
        #expect(batch.messages.map(\.body) == ["Your parcel is held, pay ₹25", "keyed"])
        #expect(batch.cursor == 3)
    }

    @Test func typedstreamParserHandlesLongTextAndGarbage() {
        let long = String(repeating: "KYC pending, update now. ", count: 20) // > 255 bytes: multi-byte length
        let typed = NSArchiver.archivedData(withRootObject: NSAttributedString(string: long))
        #expect(LiveMessages.typedstreamString(typed) == long)
        #expect(LiveMessages.typedstreamString(Data("NSString+".utf8)) == nil)
        #expect(LiveMessages.typedstreamString(Data([0x00, 0xFF, 0x2B])) == nil)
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
