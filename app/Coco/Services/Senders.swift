import AppKit
import CocoCore

/// Sends through Messages with AppleScript. Only CommandModel.send (the confirm sheet) calls it.
struct MessagesSender: Sender {
    static func script(_ m: OutboundMessage) -> String {
        func quoted(_ s: String) -> String {
            "\"" + s.replacingOccurrences(of: "\\", with: "\\\\").replacingOccurrences(of: "\"", with: "\\\"") + "\""
        }
        let account = "(1st account whose service type = iMessage)"
        return "tell application \"Messages\" to send \(quoted(m.body)) to participant \(quoted(m.handle)) of \(account)"
    }

    func deliver(_ message: OutboundMessage) async throws {
        let source = Self.script(message)
        let failure: String? = await MainActor.run {
            var error: NSDictionary?
            NSAppleScript(source: source)?.executeAndReturnError(&error)
            return error.map { $0[NSAppleScript.errorMessage] as? String ?? "Messages refused the send." }
        }
        if let failure { throw SendError.failed(failure) }
    }
}

/// Opens WhatsApp with the text filled in; the user presses Send inside WhatsApp.
struct WhatsAppSender: Sender {
    static func url(_ m: OutboundMessage) -> URL? {
        var digits = m.handle.filter(\.isASCII).filter(\.isNumber)
        // shortcut: assumes Indian numbers when saved without a country code; use libphonenumber-style parsing if Coco leaves India.
        if digits.count == 10 { digits = "91" + digits }
        // Encode everything but unreserved ASCII, so "+", "&" and non-Latin text survive.
        let unreserved = CharacterSet(charactersIn: "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789-._~")
        guard !digits.isEmpty, let text = m.body.addingPercentEncoding(withAllowedCharacters: unreserved) else { return nil }
        return URL(string: "whatsapp://send?phone=\(digits)&text=\(text)")
    }

    func deliver(_ message: OutboundMessage) async throws {
        guard let url = Self.url(message) else { throw SendError.failed("WhatsApp needs a phone number.") }
        let opened = await MainActor.run { NSWorkspace.shared.open(url) }
        if !opened { throw SendError.failed("WhatsApp isn't installed.") }
    }
}
