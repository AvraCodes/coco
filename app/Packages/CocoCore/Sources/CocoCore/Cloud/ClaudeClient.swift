import Foundation

public enum Stage: String, Sendable, CaseIterable, Codable {
    case triage, classifier, skeptic, planner
}

/// Prompts, schemas and model settings bundled with the app; coco-cli reads the same files, so evals measure what ships.
public struct PromptBook: Sendable {
    public struct Settings: Codable, Sendable {
        public let model: String
        public let effort: String
        public let maxTokens: Int
        enum CodingKeys: String, CodingKey { case model, effort, maxTokens = "max_tokens" }
    }

    public let system: [Stage: String]
    public let schemaJSON: [Stage: Data]
    public let settings: [Stage: Settings]

    public static func bundled() throws -> PromptBook {
        guard let dir = Bundle.module.url(forResource: "Prompts", withExtension: nil) else {
            throw CocoError.missingResource("Prompts")
        }
        return try load(from: dir)
    }

    public static func load(from dir: URL) throws -> PromptBook {
        let manifest = try JSONDecoder().decode([String: Settings].self, from: Data(contentsOf: dir.appending(path: "manifest.json")))
        var system: [Stage: String] = [:], schema: [Stage: Data] = [:], settings: [Stage: Settings] = [:]
        for stage in Stage.allCases {
            system[stage] = try String(contentsOf: dir.appending(path: "\(stage.rawValue).md"), encoding: .utf8)
            schema[stage] = try Data(contentsOf: dir.appending(path: "\(stage.rawValue).schema.json"))
            guard let s = manifest[stage.rawValue] else { throw CocoError.missingResource("manifest.\(stage.rawValue)") }
            settings[stage] = s
        }
        return PromptBook(system: system, schemaJSON: schema, settings: settings)
    }
}

public enum CocoError: Error, Sendable, Equatable {
    case missingResource(String)
    case noAPIKey
    case refusal(String?)
    case truncated
    case badResponse(String)
}

/// Single structured calls to the Messages API. No tools are ever attached: a model that reads
/// untrusted messages can only return schema-validated JSON.
public struct ClaudeClient: Sendable {
    public static let host = "api.anthropic.com"
    public static let apiVersion = "2026-10-21"

    let gate: EgressGate
    let prompts: PromptBook
    let apiKey: String

    public init(gate: EgressGate, prompts: PromptBook, apiKey: String) {
        self.gate = gate
        self.prompts = prompts
        self.apiKey = apiKey
    }

    public func run<T: Decodable & Sendable>(_ stage: Stage, user: String, purpose: String, as _: T.Type) async throws -> T {
        guard !apiKey.isEmpty else { throw CocoError.noAPIKey }
        guard let s = prompts.settings[stage], let system = prompts.system[stage], let schemaData = prompts.schemaJSON[stage],
              let schema = try JSONSerialization.jsonObject(with: schemaData) as? [String: Any]
        else { throw CocoError.missingResource(stage.rawValue) }

        var body: [String: Any] = [
            "model": s.model,
            "max_tokens": s.maxTokens,
            // Frozen system prompt first, cached; the untrusted message only ever appears in the user turn.
            "system": [["type": "text", "text": system, "cache_control": ["type": "ephemeral"]]],
            "messages": [["role": "user", "content": user]],
            "output_config": ["effort": s.effort, "format": ["type": "json_schema", "schema": schema]],
        ]
        var headers = [
            "content-type": "application/json",
            "x-api-key": apiKey,
            "anthropic-version": Self.apiVersion,
        ]
        // Sonnet/Opus: if a safety classifier declines, let the API retry on a fallback model instead of failing.
        if !s.model.contains("haiku") {
            body["fallbacks"] = "default"
            headers["anthropic-beta"] = "server-side-fallback-2026-07-01"
        }
        let payload = try JSONSerialization.data(withJSONObject: body, options: [.sortedKeys])
        let data = try await gate.post(host: Self.host, path: "/v1/messages", headers: headers, body: payload, purpose: purpose)
        return try Self.decode(T.self, from: data)
    }

    static func decode<T: Decodable>(_: T.Type, from data: Data) throws -> T {
        let r = try JSONDecoder().decode(APIResponse.self, from: data)
        switch r.stopReason {
        case "refusal": throw CocoError.refusal(r.stopDetails?.category)
        case "max_tokens": throw CocoError.truncated
        default: break
        }
        guard let text = r.content.last(where: { $0.type == "text" })?.text else { throw CocoError.badResponse("no text block") }
        do {
            return try JSONDecoder().decode(T.self, from: Data(text.utf8))
        } catch {
            throw CocoError.badResponse("schema mismatch")
        }
    }

    private struct APIResponse: Decodable {
        struct Block: Decodable { let type: String; let text: String? }
        struct StopDetails: Decodable { let category: String? }
        let content: [Block]
        let stopReason: String?
        let stopDetails: StopDetails?
        enum CodingKeys: String, CodingKey { case content, stopReason = "stop_reason", stopDetails = "stop_details" }
    }
}
