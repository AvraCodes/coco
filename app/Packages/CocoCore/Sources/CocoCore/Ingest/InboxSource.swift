import Foundation

/// Where messages come from. Live sources (Messages, Mail) and the demo replay share one pipeline.
public protocol InboxSource: Sendable {
    var name: String { get }
    func messages() -> AsyncStream<RawMessage>
}

/// Replays a JSON fixture of messages. Used for the demo inbox and tests; the UI shows a "Demo inbox" badge.
public struct ReplaySource: InboxSource {
    public let name = "Demo inbox"
    public let items: [RawMessage]
    public let interval: Duration

    public init(items: [RawMessage], interval: Duration = .seconds(2)) {
        self.items = items
        self.interval = interval
    }

    public init(jsonData: Data, interval: Duration = .seconds(2)) throws {
        try self.init(items: Self.decoder.decode([RawMessage].self, from: jsonData), interval: interval)
    }

    public func messages() -> AsyncStream<RawMessage> {
        let items = items, interval = interval
        return AsyncStream { continuation in
            let task = Task {
                for (i, item) in items.enumerated() {
                    if i > 0 { try? await Task.sleep(for: interval) }
                    if Task.isCancelled { break }
                    continuation.yield(item)
                }
                continuation.finish()
            }
            continuation.onTermination = { _ in task.cancel() }
        }
    }

    public static let decoder: JSONDecoder = {
        let d = JSONDecoder()
        d.dateDecodingStrategy = .iso8601
        return d
    }()
}
