import Foundation

enum AIServiceError: LocalizedError {
    case missingKey(AIProvider)
    case invalidURL(AIProvider)
    case httpError(code: Int, message: String)
    case emptyResponse

    var errorDescription: String? {
        switch self {
        case .missingKey(let p):
            return "Не задан API-ключ для \(p.rawValue)."
        case .invalidURL(let p):
            return "Некорректный Base URL для \(p.rawValue)."
        case .httpError(let code, let msg):
            return "Ошибка \(code): \(msg)"
        case .emptyResponse:
            return "Модель вернула пустой ответ."
        }
    }
}

struct ChatPayloadMessage: Codable {
    let role: String
    let content: String
}

private struct ChatRequest: Encodable {
    let model: String
    let messages: [ChatPayloadMessage]
    let max_tokens: Int?
    let max_completion_tokens: Int?
}

private struct ChatResponse: Decodable {
    struct Choice: Decodable {
        struct Msg: Decodable {
            let content: String?
        }
        let message: Msg
    }
    let choices: [Choice]
}

private struct APIErrorBody: Decodable {
    struct Inner: Decodable {
        let message: String?
    }
    let error: Inner?
}

enum AIService {
    static let cheatMarker = "---ШПАРГАЛКА---"

    static func sendChat(
        messages: [ChatPayloadMessage],
        systemPrompt: String,
        config: AIConfig
    ) async throws -> (text: String, modelUsed: String) {
        let primary = config.activeProvider
        do {
            return try await perform(
                provider: primary,
                messages: messages,
                systemPrompt: systemPrompt,
                config: config
            )
        } catch AIServiceError.httpError(let code, let msg)
            where code == 429 {
            guard let fallback = config.fallbackProvider,
                  fallback != primary else {
                throw AIServiceError.httpError(
                    code: code,
                    message: msg
                )
            }
            let fbAccount = KeychainHelper.keyAccount(for: fallback)
            guard !KeychainHelper.load(for: fbAccount).isEmpty else {
                throw AIServiceError.httpError(
                    code: code,
                    message: msg
                )
            }
            return try await perform(
                provider: fallback,
                messages: messages,
                systemPrompt: systemPrompt,
                config: config
            )
        }
    }

    static func solveHomework(
        subject: String,
        taskText: String,
        textbookContext: String,
        config: AIConfig
    ) async throws -> (
        solution: String,
        cheatSheet: String,
        modelUsed: String
    ) {
        let system = """
        Ты школьный репетитор. Решай чётко по-русски, \
        в школьном формате без лишней воды.
        В конце обязательно добавь строку \(cheatMarker) \
        и ниже напиши ультра-короткую шпаргалку (3–5 строк).
        """

        var user = "Предмет: \(subject)\nЗадание: \(taskText)"
        if !textbookContext.isEmpty {
            user += "\n\nФрагменты учебника:\n\(textbookContext)"
        }

        let res = try await sendChat(
            messages: [
                ChatPayloadMessage(role: "user", content: user)
            ],
            systemPrompt: system,
            config: config
        )

        let parts = res.text.components(separatedBy: cheatMarker)
        let solution = parts[0]
            .trimmingCharacters(in: .whitespacesAndNewlines)
        let cheat: String
        if parts.count > 1 {
            cheat = parts[1]
                .trimmingCharacters(in: .whitespacesAndNewlines)
        } else {
            cheat = String(solution.prefix(240))
        }
        return (solution, cheat, res.modelUsed)
    }

    private static func perform(
        provider: AIProvider,
        messages: [ChatPayloadMessage],
        systemPrompt: String,
        config: AIConfig
    ) async throws -> (text: String, modelUsed: String) {
        let account = KeychainHelper.keyAccount(for: provider)
        let apiKey = KeychainHelper.load(for: account)
        guard !apiKey.isEmpty else {
            throw AIServiceError.missingKey(provider)
        }

        let profile = config.profile(for: provider)
        guard let url = profile.chatCompletionsURL else {
            throw AIServiceError.invalidURL(provider)
        }

        let modelName = profile.model
            .trimmingCharacters(in: .whitespacesAndNewlines)
        let finalModel = modelName.isEmpty
            ? provider.defaultModel
            : modelName

        var full: [ChatPayloadMessage] = [
            ChatPayloadMessage(role: "system", content: systemPrompt)
        ]
        full.append(contentsOf: messages)

        let isOpenAI = (provider == .openai)
        let payload = ChatRequest(
            model: finalModel,
            messages: full,
            max_tokens: isOpenAI ? nil : 2048,
            max_completion_tokens: isOpenAI ? 2048 : nil
        )

        var req = URLRequest(url: url)
        req.httpMethod = "POST"
        req.timeoutInterval = 90
        req.setValue(
            "application/json",
            forHTTPHeaderField: "Content-Type"
        )
        req.setValue(
            "Bearer \(apiKey)",
            forHTTPHeaderField: "Authorization"
        )
        req.httpBody = try JSONEncoder().encode(payload)

        let (data, response) = try await URLSession.shared.data(
            for: req
        )
        let code = (response as? HTTPURLResponse)?.statusCode ?? 0

        guard (200...299).contains(code) else {
            let apiErr = try? JSONDecoder()
                .decode(APIErrorBody.self, from: data)
            let fallbackText = String(data: data, encoding: .utf8)?
                .prefix(180) ?? "нет ответа"
            let msg = apiErr?.error?.message ?? String(fallbackText)
            throw AIServiceError.httpError(code: code, message: msg)
        }

        let decoded = try JSONDecoder()
            .decode(ChatResponse.self, from: data)
        guard let raw = decoded.choices.first?.message.content else {
            throw AIServiceError.emptyResponse
        }
        let clean = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !clean.isEmpty else {
            throw AIServiceError.emptyResponse
        }
        return (clean, "\(provider.rawValue) · \(finalModel)")
    }
}