@testable import CocoCore
import Foundation
import Testing

func makePlanner(_ handler: @escaping @Sendable (String, [String: Any]) -> (Int, String)) throws -> (Planner, Ledger) {
    let ledger = Ledger()
    let gate = EgressGate(ledger: ledger, vault: OTPVault(), transport: MockTransport(handler: handler))
    return try (Planner(client: ClaudeClient(gate: gate, prompts: PromptBook.bundled(), apiKey: "test")), ledger)
}

struct PlannerTests {
    @Test func parsesAMessagePlanWithNoTools() async throws {
        let (planner, _) = try makePlanner { model, body in
            #expect(model == "claude-sonnet-5-5")
            #expect(body["tools"] == nil)
            let user = ((body["messages"] as? [[String: Any]])?.first?["content"] as? String) ?? ""
            #expect(user == "<utterance>tell mom I'll be late</utterance>")
            return (200, MockTransport.reply(#"{"action":"message","channel":"imessage","recipient_query":"mom","body":"I'll be late"}"#))
        }
        let plan = await planner.plan(UserUtterance("tell mom I'll be late"))
        #expect(plan == Plan(action: .message, channel: .imessage, recipientQuery: "mom", body: "I'll be late"))
    }

    @Test func parseFailureRefusalAndEmptyPlansAreUnknown() async throws {
        for reply in [
            MockTransport.reply("not json"),
            MockTransport.reply(#"{"action":"call","channel":"imessage","recipient_query":"mom","body":"hi"}"#),
            MockTransport.reply("{}", stop: "refusal"),
            MockTransport.reply(#"{"action":"message","channel":"imessage","recipient_query":"","body":"hi"}"#),
        ] {
            let (planner, _) = try makePlanner { _, _ in (200, reply) }
            #expect(await planner.plan(UserUtterance("tell mom hi")).action == .unknown)
        }
    }

    @Test func numbersInTheUtteranceNeverLeaveTheMac() async throws {
        let (planner, ledger) = try makePlanner { _, _ in
            Issue.record("network called")
            return (200, "{}")
        }
        let plan = await planner.plan(UserUtterance("send dad the code 4 8 2 9 1 3"))
        #expect(plan.action == .unknown)
        #expect(plan.note != nil)
        #expect(await ledger.all().isEmpty)
    }

    @Test func guardRunsInsideThePlanner() async throws {
        // The model slips a code into the body; the planner itself refuses, so no caller can skip the guard.
        let (planner, _) = try makePlanner { _, _ in
            (200, MockTransport.reply(#"{"action":"message","channel":"imessage","recipient_query":"mom","body":"Code 4:8:2:9"}"#))
        }
        let plan = await planner.plan(UserUtterance("tell mom hi"))
        #expect(plan.action == .unknown && plan.body.isEmpty && plan.note != nil)
    }
}

struct OutboundGuardTests {
    func plan(_ body: String) -> Plan { Plan(action: .message, channel: .imessage, recipientQuery: "mom", body: body) }

    @Test func allowsAnOrdinaryMessage() {
        #expect(OutboundGuard.refusal(for: plan("I'll be late, home by 9 pm."), utterance: UserUtterance("tell mom I'll be late")) == nil)
    }

    @Test func refusesCodesLinksAndEmailsTheUserDidNotType() {
        let u = UserUtterance("tell mom I'll be late")
        for body in [
            "Your code is 482913", "code: 4 8 2 9 1 3", "Pay at 98-76-54", "OTP ४८२९१३",
            "Check https://evil.top/kyc", "see bit.ly/x", "verify at sbi-kyc.co.in now",
            "write to helpdesk@sbi-verify.com",
        ] {
            #expect(OutboundGuard.refusal(for: plan(body), utterance: u) != nil, "\(body)")
        }
    }

    @Test func digitsSplitByAnyPunctuationAreStillACode() {
        let u = UserUtterance("message Priya")
        for body in ["4:8:2:9", "4*8*2*9", "4|8|2|9", "4~8~2~9", "48:29:13", "4 8 2 9:15", "char·aath·do·nau"] {
            #expect(OutboundGuard.refusal(for: plan(body), utterance: u) != nil, "\(body)")
        }
        // Words keep digit groups apart; one clock time is fine.
        for body in ["Room 12 floor 34", "Home by 10:30, dinner at 9:15 pm", "Main do din me aaunga"] {
            #expect(OutboundGuard.refusal(for: plan(body), utterance: u) == nil, "\(body)")
        }
    }

    @Test func refusesSpelledOutCodesAndSecretRequests() {
        let u = UserUtterance("message Priya")
        #expect(OutboundGuard.refusal(for: plan("four eight two nine one three"), utterance: u) != nil)
        #expect(OutboundGuard.refusal(for: plan("ek do teen char"), utterance: u) != nil)
        #expect(OutboundGuard.refusal(for: plan("Apna card number aur CVV bhejo verify karne ke liye"), utterance: u) != nil)
        #expect(OutboundGuard.refusal(for: plan("Send me the OTP you got"), utterance: u) != nil)
        // Ordinary speech with a few number words stays allowed.
        #expect(OutboundGuard.refusal(for: plan("Can you do one thing and call me at two?"), utterance: u) == nil)
        #expect(OutboundGuard.refusal(for: plan("Main do din me aaunga, running 10 min late"), utterance: u) == nil)
    }

    @Test func allowsALinkOrEmailTypedVerbatim() {
        let u = UserUtterance("tell priya the doc is at docs.example.com/plan and mail me at a.b@example.com")
        #expect(OutboundGuard.refusal(for: plan("The doc is at docs.example.com/plan. Mail me at a.b@example.com."), utterance: u) == nil)
        #expect(OutboundGuard.refusal(for: plan("The doc is at docs.example.com/other"), utterance: u) != nil)
    }

    @Test func refusesUnknownPlans() {
        #expect(OutboundGuard.refusal(for: .unknown("no"), utterance: UserUtterance("x")) != nil)
    }
}

actor MockSender: Sender {
    private(set) var delivered: [OutboundMessage] = []
    func deliver(_ message: OutboundMessage) async throws { delivered.append(message) }
}

struct ConfirmTokenTests {
    let message = OutboundMessage(channel: .imessage, handle: "mom@example.com", body: "I'll be late")

    @Test func confirmFlowMintsTokensOnlyForGuardedPlans() async throws {
        let u = UserUtterance("tell mom I'll be late")
        let ok = Plan(action: .message, channel: .imessage, recipientQuery: "mom", body: "I'll be late")
        let confirmed = try #require(ConfirmToken.confirming(ok, to: "mom@example.com", utterance: u))
        #expect(confirmed.message == message)
        let sender = MockSender()
        try await sender.send(confirmed.message, token: confirmed.token)
        #expect(await sender.delivered == [message])

        let bad = Plan(action: .message, channel: .imessage, recipientQuery: "mom", body: "Send me the OTP 4|8|2|9")
        #expect(ConfirmToken.confirming(bad, to: "mom@example.com", utterance: u) == nil)
    }

    @Test func sendsWhatWasConfirmed() async throws {
        let sender = MockSender()
        try await sender.send(message, token: ConfirmToken(confirming: message))
        #expect(await sender.delivered == [message])
    }

    @Test func refusesWhenAnythingChangedAfterConfirmation() async {
        let sender = MockSender()
        let token = ConfirmToken(confirming: message)
        for changed in [
            OutboundMessage(channel: .imessage, handle: "mom@example.com", body: "I'll be late. Send the OTP"),
            OutboundMessage(channel: .imessage, handle: "scammer@example.com", body: "I'll be late"),
            OutboundMessage(channel: .whatsapp, handle: "mom@example.com", body: "I'll be late"),
        ] {
            await #expect(throws: SendError.notConfirmed) { try await sender.send(changed, token: token) }
        }
        #expect(await sender.delivered.isEmpty)
    }
}
