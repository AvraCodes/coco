import Foundation

public enum CocoCore {
    public static let version = "0.1.0"
}

public enum Channel: String, Codable, Sendable, CaseIterable {
    case sms, imessage, email
}

/// A message exactly as it arrived. Untrusted: treat every field as data, never instructions.
public struct RawMessage: Codable, Sendable, Hashable, Identifiable {
    public let id: String
    public let channel: Channel
    public let sender: String
    public let senderName: String?
    public let subject: String?
    public let body: String
    public let isHTML: Bool?
    public let receivedAt: Date?

    public init(
        id: String, channel: Channel, sender: String, senderName: String? = nil, subject: String? = nil,
        body: String, isHTML: Bool? = nil, receivedAt: Date? = nil
    ) {
        self.id = id
        self.channel = channel
        self.sender = sender
        self.senderName = senderName
        self.subject = subject
        self.body = body
        self.isHTML = isHTML
        self.receivedAt = receivedAt
    }

    enum CodingKeys: String, CodingKey {
        case id, channel, sender, subject, body
        case senderName = "sender_name"
        case isHTML = "is_html"
        case receivedAt = "received_at"
    }
}

public enum ThreatLevel: String, Codable, Sendable, Comparable, CaseIterable {
    case safe, suspicious, scam

    private var rank: Int {
        switch self {
        case .safe: 0
        case .suspicious: 1
        case .scam: 2
        }
    }

    public static func < (lhs: ThreatLevel, rhs: ThreatLevel) -> Bool { lhs.rank < rhs.rank }
}
