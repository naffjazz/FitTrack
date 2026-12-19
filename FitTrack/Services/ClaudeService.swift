import Foundation
import Observation

enum ClaudeError: LocalizedError, Equatable {
    case missingAPIKey
    case invalidAPIKey
    case rateLimited
    case overloaded
    case server(status: Int, message: String)
    case refusal
    case truncated
    case emptyResponse
    case decoding(String)
    case validation([String])
    case network(String)

    var errorDescription: String? {
        switch self {
        case .missingAPIKey: "Add your Anthropic API key in Settings → Claude API."
        case .invalidAPIKey: "Your API key was rejected. Check it in Settings → Claude API."
        case .rateLimited: "Too many requests right now. Try again in a minute."
        case .overloaded: "Claude is busy right now. Try again shortly."
        case .server(let status, let message): "Claude API error (\(status)): \(message)"
        case .refusal: "Claude declined this request. Try rewording it."
        case .truncated: "The response was cut off. Please try again."
        case .emptyResponse: "Claude returned an empty response."
        case .decoding(let detail): "Couldn't read Claude's response: \(detail)"
        case .validation(let problems): "The plan didn't pass checks: \(problems.prefix(3).joined(separator: "; "))"
        case .network(let detail): "Network problem: \(detail)"
        }
    }
}

/// Every Claude API call in the app goes through here.
/// Uses the Messages API over HTTPS (there is no official Swift SDK) with
/// structured outputs (`output_config.format`) so replies always match a JSON schema.
@MainActor
@Observable
final class ClaudeService {
    static let shared = ClaudeService()

    static let model = "claude-sonnet-5-5"
    private static let endpoint = URL(string: "https://api.anthropic.com/v1/messages")!
    private static let apiVersion = "2026-10-21"
    /// Opt-in server-side fallback: if a request is declined, the API retries it on another model.
    private static let fallbackBeta = "server-side-fallback-2026-07-01"

    private(set) var activeRequests = 0
    private(set) var lastError: ClaudeError?
    var isLoading: Bool { activeRequests > 0 }

    private let session: URLSession
    private let apiKeyProvider: () -> String?

    init(session: URLSession? = nil, apiKeyProvider: @escaping () -> String? = KeychainService.loadAPIKey) {
        if let session {
            self.session = session
        } else {
            let config = URLSessionConfiguration.default
            config.timeoutIntervalForRequest = 180   // plan generation can take a while
            config.timeoutIntervalForResource = 300
            self.session = URLSession(configuration: config)
        }
        self.apiKeyProvider = apiKeyProvider
    }

    // MARK: Public API

    /// Generates (or adjusts) a weekly plan and validates it. Retries once with the
    /// validation problems if the first answer breaks a rule.
    func generatePlan(prompt: String, profile: PlanProfileSnapshot) async throws -> WeeklyPlan {
        let schema = WorkoutPlanSchema.schema(allowedWeekdays: profile.trainingWeekdays)
        var plan: WeeklyPlan = try await sendStructured(system: PlanPromptBuilder.systemPrompt,
                                                        user: prompt, schema: schema,
                                                        effort: "medium", maxTokens: 16000)
        var problems = WorkoutPlanValidator.problems(in: plan, profile: profile)
        if !problems.isEmpty {
            let repair = PlanPromptBuilder.repairPrompt(original: prompt, plan: plan, problems: problems)
            plan = try await sendStructured(system: PlanPromptBuilder.systemPrompt, user: repair,
                                            schema: schema, effort: "medium", maxTokens: 16000)
            problems = WorkoutPlanValidator.problems(in: plan, profile: profile)
        }
        guard problems.isEmpty else { throw record(.validation(problems)) }
        return plan
    }

    func estimateMeal(_ description: String) async throws -> MealEstimate {
        let estimate: MealEstimate = try await sendStructured(
            system: MealEstimate.systemPrompt,
            user: "Estimate the nutrition for this meal:\n\(description)",
            schema: MealEstimate.schema, effort: "low", maxTokens: 4000)
        guard estimate.calories >= 0, estimate.calories < 10_000 else {
            throw record(.validation(["Calories out of range"]))
        }
        return estimate
    }

    /// Small request to check that the saved key works.
    func testConnection() async throws {
        let reply: ConnectionCheck = try await sendStructured(
            system: "Reply with ok set to true.", user: "Connection check",
            schema: ConnectionCheck.schema, effort: "low", maxTokens: 1000)
        guard reply.ok else { throw record(.emptyResponse) }
    }

    // MARK: Core request

    private func sendStructured<T: Decodable>(system: String, user: String, schema: [String: Any],
                                              effort: String, maxTokens: Int) async throws -> T {
        guard let apiKey = apiKeyProvider(), !apiKey.isEmpty else { throw record(.missingAPIKey) }

        activeRequests += 1
        defer { activeRequests -= 1 }

        let body: [String: Any] = [
            "model": Self.model,
            "max_tokens": maxTokens,
            "system": system,
            "messages": [["role": "user", "content": user]],
            "output_config": [
                "effort": effort,
                "format": ["type": "json_schema", "schema": schema],
            ],
            "fallbacks": "default",
        ]

        var request = URLRequest(url: Self.endpoint)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "content-type")
        request.setValue(apiKey, forHTTPHeaderField: "x-api-key")
        request.setValue(Self.apiVersion, forHTTPHeaderField: "anthropic-version")
        request.setValue(Self.fallbackBeta, forHTTPHeaderField: "anthropic-beta")
        request.httpBody = try JSONSerialization.data(withJSONObject: body)

        let data = try await perform(request)

        let response: MessagesResponse
        do {
            response = try JSONDecoder().decode(MessagesResponse.self, from: data)
        } catch {
            throw record(.decoding("unexpected response format"))
        }

        switch response.stopReason {
        case "refusal": throw record(.refusal)
        case "max_tokens": throw record(.truncated)
        default: break
        }

        let text = response.content.filter { $0.type == "text" }.compactMap(\.text).joined()
        guard !text.isEmpty, let json = text.data(using: .utf8) else { throw record(.emptyResponse) }
        do {
            let value = try JSONDecoder().decode(T.self, from: json)
            lastError = nil
            return value
        } catch {
            throw record(.decoding(String(describing: error)))
        }
    }

    /// Sends with up to two retries for rate limits, overload and server errors.
    private func perform(_ request: URLRequest) async throws -> Data {
        var attempt = 0
        while true {
            attempt += 1
            let data: Data
            let response: URLResponse
            do {
                (data, response) = try await session.data(for: request)
            } catch let error as URLError {
                if attempt < 3 && [.timedOut, .networkConnectionLost].contains(error.code) {
                    try await Task.sleep(for: .seconds(2 * attempt))
                    continue
                }
                throw record(.network(error.localizedDescription))
            }

            guard let http = response as? HTTPURLResponse else { throw record(.emptyResponse) }
            switch http.statusCode {
            case 200..<300:
                return data
            case 401, 403:
                throw record(.invalidAPIKey)
            case 429, 500..<600:
                let shouldRetry = http.value(forHTTPHeaderField: "x-should-retry") != "false"
                if attempt < 3 && shouldRetry {
                    let retryAfter = http.value(forHTTPHeaderField: "retry-after").flatMap(Double.init) ?? Double(2 * attempt)
                    try await Task.sleep(for: .seconds(min(retryAfter, 20)))
                    continue
                }
                if http.statusCode == 429 { throw record(.rateLimited) }
                if http.statusCode == 529 { throw record(.overloaded) }
                throw record(.server(status: http.statusCode, message: Self.errorMessage(from: data)))
            default:
                throw record(.server(status: http.statusCode, message: Self.errorMessage(from: data)))
            }
        }
    }

    @discardableResult
    private func record(_ error: ClaudeError) -> ClaudeError {
        lastError = error
        return error
    }

    private static func errorMessage(from data: Data) -> String {
        struct APIErrorBody: Decodable {
            struct Inner: Decodable { var message: String }
            var error: Inner
        }
        return (try? JSONDecoder().decode(APIErrorBody.self, from: data))?.error.message
            ?? String(data: data, encoding: .utf8)?.prefix(200).description
            ?? "Unknown error"
    }
}

// MARK: - Wire types

private struct MessagesResponse: Decodable {
    struct Block: Decodable {
        var type: String
        var text: String?
    }
    var content: [Block]
    var stopReason: String?

    enum CodingKeys: String, CodingKey {
        case content
        case stopReason = "stop_reason"
    }
}

private struct ConnectionCheck: Decodable {
    var ok: Bool
    static let schema: [String: Any] = [
        "type": "object",
        "additionalProperties": false,
        "required": ["ok"],
        "properties": ["ok": ["type": "boolean"]],
    ]
}

// MARK: - Meal estimate

struct MealEstimate: Codable, Equatable {
    struct Item: Codable, Equatable, Hashable {
        var name: String
        var portion: String
        var calories: Double
        var proteinG: Double
        var carbsG: Double
        var fatG: Double
    }
    var mealName: String
    var items: [Item]
    var calories: Double
    var proteinG: Double
    var carbsG: Double
    var fatG: Double
    var confidence: String
    var notes: String

    static let systemPrompt = """
    You are a nutrition estimator for a personal food log. Estimate calories and macros for the \
    meal described, using typical restaurant or home portions when sizes aren't given (for chain \
    restaurants, use their published standard portions). Break the meal into its components. \
    Totals must equal the sum of the items. Keep mealName short (under 40 characters). \
    confidence is "low", "medium" or "high". In notes, mention the assumptions that most affect the \
    estimate, in one or two short sentences.
    """

    static let schema: [String: Any] = {
        let number: [String: Any] = ["type": "number"]
        let item: [String: Any] = [
            "type": "object",
            "additionalProperties": false,
            "required": ["name", "portion", "calories", "proteinG", "carbsG", "fatG"],
            "properties": [
                "name": ["type": "string"], "portion": ["type": "string"],
                "calories": number, "proteinG": number, "carbsG": number, "fatG": number,
            ],
        ]
        return [
            "type": "object",
            "additionalProperties": false,
            "required": ["mealName", "items", "calories", "proteinG", "carbsG", "fatG", "confidence", "notes"],
            "properties": [
                "mealName": ["type": "string"],
                "items": ["type": "array", "items": item],
                "calories": number, "proteinG": number, "carbsG": number, "fatG": number,
                "confidence": ["type": "string", "enum": ["low", "medium", "high"]],
                "notes": ["type": "string"],
            ],
        ]
    }()
}
