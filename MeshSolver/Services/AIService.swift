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
            if code == 429 {
                return "Лимит запросов (429): подожди пару секунд, переключи модель (например, glm-4.5-flash) или задай резервный провайдер в Стиле. (\(msg))"
            }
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

private struct ThinkingConfig: Encodable {
    let type: String
}

private struct ChatRequest: Encodable {
    let model: String
    let messages: [ChatPayloadMessage]
    let max_tokens: Int?
    let max_completion_tokens: Int?
    let thinking: ThinkingConfig?
}

private struct ChatResponse: Decodable {
    struct Choice: Decodable {
        struct Msg: Decodable {
            let content: String?
            let reasoning_content: String?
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
    private static let fallbackStatusCodes: Set<Int> = [402, 429, 500, 502, 503, 504]

    static func sendChat(
        messages: [ChatPayloadMessage],
        systemPrompt: String,
        config: AIConfig
    ) async throws -> (text: String, modelUsed: String) {
        let primary = config.activeProvider
        do {
            return try await performWithRetry(
                provider: primary,
                messages: messages,
                systemPrompt: systemPrompt,
                config: config
            )
        } catch let error {
            guard shouldFallback(after: error),
                  let fallback = config.fallbackProvider,
                  fallback != primary else {
                throw error
            }
            let fbAccount = KeychainHelper.keyAccount(for: fallback)
            guard !KeychainHelper.load(for: fbAccount).isEmpty else {
                throw error
            }
            return try await performWithRetry(
                provider: fallback,
                messages: messages,
                systemPrompt: systemPrompt,
                config: config
            )
        }
    }

    private static func performWithRetry(
        provider: AIProvider,
        messages: [ChatPayloadMessage],
        systemPrompt: String,
        config: AIConfig,
        overrideKey: String? = nil
    ) async throws -> (text: String, modelUsed: String) {
        do {
            return try await perform(
                provider: provider,
                messages: messages,
                systemPrompt: systemPrompt,
                config: config,
                overrideKey: overrideKey
            )
        } catch AIServiceError.httpError(let code, _) where [429, 502, 503, 504].contains(code) {
            try? await Task.sleep(nanoseconds: 1_200_000_000)
            return try await perform(
                provider: provider,
                messages: messages,
                systemPrompt: systemPrompt,
                config: config,
                overrideKey: overrideKey
            )
        }
    }

    static func testConnection(
        provider: AIProvider,
        baseURL: String,
        model: String,
        apiKey: String
    ) async throws -> String {
        var tempConfig = AIConfig()
        tempConfig.activeProvider = provider
        tempConfig.setProfile(
            AIProfile(baseURL: baseURL, model: model),
            for: provider
        )
        let res = try await perform(
            provider: provider,
            messages: [ChatPayloadMessage(role: "user", content: "Ответь одним словом: ОК")],
            systemPrompt: "Отвечай максимально коротко.",
            config: tempConfig,
            overrideKey: apiKey
        )
        return "\(res.modelUsed): \(res.text)"
    }

    private static func shouldFallback(after error: Error) -> Bool {
        if let aiErr = error as? AIServiceError {
            switch aiErr {
            case .missingKey, .emptyResponse:
                return true
            case .httpError(let code, _):
                return fallbackStatusCodes.contains(code)
            case .invalidURL:
                return true
            }
        }
        return error is URLError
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
        config: AIConfig,
        overrideKey: String? = nil
    ) async throws -> (text: String, modelUsed: String) {
        let account = KeychainHelper.keyAccount(for: provider)
        let rawKey = overrideKey ?? KeychainHelper.load(for: account)
        let apiKey = rawKey.trimmingCharacters(in: .whitespacesAndNewlines)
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
        let isZai = (provider == .zai)
        let payload = ChatRequest(
            model: finalModel,
            messages: full,
            max_tokens: isOpenAI ? nil : 1536,
            max_completion_tokens: isOpenAI ? 1536 : nil,
            thinking: isZai ? ThinkingConfig(type: "disabled") : nil
        )

        var req = URLRequest(url: url)
        req.httpMethod = "POST"
        req.timeoutInterval = 45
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
                .prefix(220) ?? "нет ответа"
            let msg = apiErr?.error?.message ?? String(fallbackText)
            throw AIServiceError.httpError(code: code, message: msg)
        }

        let decoded = try JSONDecoder()
            .decode(ChatResponse.self, from: data)
        guard let msgObj = decoded.choices.first?.message else {
            throw AIServiceError.emptyResponse
        }
        let primaryText = (msgObj.content ?? "")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        let reasoningText = (msgObj.reasoning_content ?? "")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        let clean = !primaryText.isEmpty ? primaryText : reasoningText
        guard !clean.isEmpty else {
            throw AIServiceError.emptyResponse
        }
        return (clean, "\(provider.rawValue) · \(finalModel)")
    }
}
