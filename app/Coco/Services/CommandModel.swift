import CocoCore
import Contacts
import Foundation
import Observation

struct ContactChoice: Identifiable, Hashable {
    let name: String
    let handle: String
    var id: String { name + "\u{0}" + handle }
}

/// Typed command → planner → contact → outbound guard → confirm sheet → sender.
@MainActor @Observable
final class CommandModel {
    enum Step: Equatable {
        case input
        case working
        case pick([ContactChoice])
        case confirm(name: String, message: OutboundMessage, token: ConfirmToken)
        case done(String)
        case failed(String)
    }

    var text = ""
    private(set) var step: Step = .input

    @ObservationIgnored private let app: AppModel
    @ObservationIgnored private var plan: Plan?
    @ObservationIgnored private var utterance = UserUtterance("")
    @ObservationIgnored private var request = UUID()

    init(app: AppModel) { self.app = app }

    func submit() async {
        let utterance = UserUtterance(text)
        let id = UUID()
        request = id
        step = .working
        guard let client = app.makeClient() else {
            step = .failed("Add a Claude key in Settings to use commands.")
            return
        }
        let plan = await Planner(client: client).plan(utterance)
        guard request == id else { return }
        if let reason = OutboundGuard.refusal(for: plan, utterance: utterance) {
            step = .failed(reason)
            return
        }
        self.plan = plan
        self.utterance = utterance
        let choices = await Self.contacts(matching: plan.recipientQuery, phonesOnly: plan.channel == .whatsapp)
        guard request == id else { return }
        switch choices {
        case nil: step = .failed("Coco needs access to Contacts to find “\(plan.recipientQuery)”. Allow it in System Settings › Privacy.")
        case let choices? where choices.isEmpty: step = .failed("No contact matches “\(plan.recipientQuery)”.")
        case let choices? where choices.count == 1: pick(choices[0])
        case let choices?: step = .pick(choices)
        }
    }

    func pick(_ choice: ContactChoice) {
        guard let plan else { return }
        // The token is taken over exactly what the confirm sheet shows, and only for a guarded plan.
        guard let confirmed = ConfirmToken.confirming(plan, to: choice.handle, utterance: utterance) else {
            step = .failed("Coco won't send that message.")
            return
        }
        step = .confirm(name: choice.name, message: confirmed.message, token: confirmed.token)
    }

    /// Only the confirm sheet calls this.
    func send() async {
        guard case let .confirm(_, message, token) = step else { return }
        let id = request
        step = .working
        let sender: any Sender = message.channel == .imessage ? MessagesSender() : WhatsAppSender()
        do {
            try await sender.send(message, token: token)
            guard request == id else { return }
            step = .done(message.channel == .imessage ? "Sent with Messages." : "Opened in WhatsApp. Press Send there.")
        } catch let SendError.failed(reason) {
            guard request == id else { return }
            step = .failed(reason)
        } catch {
            guard request == id else { return }
            step = .failed("Not sent: the message changed after you confirmed it.")
        }
    }

    /// Back to the text field; any change means planning again.
    func reset() {
        request = UUID()
        plan = nil
        step = .input
    }

    /// nil when Contacts access is denied.
    private nonisolated static func contacts(matching query: String, phonesOnly: Bool) async -> [ContactChoice]? {
        let store = CNContactStore()
        guard await (try? store.requestAccess(for: .contacts)) == true else { return nil }
        return await Task.detached {
            let keys: [CNKeyDescriptor] = [
                CNContactNicknameKey as CNKeyDescriptor, CNContactPhoneNumbersKey as CNKeyDescriptor,
                CNContactEmailAddressesKey as CNKeyDescriptor, CNContactFormatter.descriptorForRequiredKeys(for: .fullName),
            ]
            var out: [ContactChoice] = []
            try? store.enumerateContacts(with: CNContactFetchRequest(keysToFetch: keys)) { contact, _ in
                let name = CNContactFormatter.string(from: contact, style: .fullName) ?? contact.nickname
                guard [name, contact.nickname].contains(where: { $0.localizedCaseInsensitiveContains(query) }) else { return }
                let phones = contact.phoneNumbers.map(\.value.stringValue)
                let emails = phonesOnly ? [] : contact.emailAddresses.map { $0.value as String }
                out += (phones + emails).map { ContactChoice(name: name, handle: $0) }
            }
            return out
        }.value
    }
}
