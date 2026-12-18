import Foundation
import SwiftUI

// MARK: - Ошибки ЦДЗ

enum CdzError: LocalizedError {
    case invalidChallengeURL
    case unauthorized
    case httpError(code: Int, message: String)
    case emptyTasks
    case invalidAIResponse(String)

    var errorDescription: String? {
        switch self {
        case .invalidChallengeURL:
            return "Не удалось найти ID теста ЦДЗ в ссылке (/exam/challenge/...)."
        case .unauthorized:
            return "Сессия uchebnik.mos.ru истекла. Перезайди в МЭШ."
        case .httpError(let code, let msg):
            return "ЦДЗ HTTP \(code): \(msg)"
        case .emptyTasks:
            return "В ответе ЦДЗ не найдены задания."
        case .invalidAIResponse(let msg):
            return "Не удалось разобрать ответ ИИ: \(msg)"
        }
    }
}

// MARK: - Модели заданий и ответов ЦДЗ

struct CdzOption: Identifiable, Equatable {
    let id: String
    let text: String
}

struct CdzTaskItem: Identifiable, Equatable {
    let id: Int64
    let number: Int
    let type: String
    let questionText: String
    let options: [CdzOption]
}

struct CdzSolvedAnswer: Identifiable, Equatable {
    let id: Int64
    let taskNumber: Int
    let questionPreview: String
    let answerText: String
    let rawAnswer: String
}

struct CdzAttemptSession {
    let challengeID: String
    let attemptID: Int64
    let tasks: [CdzTaskItem]
}

// MARK: - Сервис ЦДЗ (uchebnik.mos.ru + AIService)

enum CdzService {
    private static let baseURL = "https://uchebnik.mos.ru"

    static func extractChallengeID(from raw: String) -> String? {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        if !trimmed.isEmpty, trimmed.allSatisfy(\.isNumber) {
            return trimmed
        }
        let pattern = #"/exam/challenge/([0-9]+)"#
        guard let regex = try? NSRegularExpression(pattern: pattern),
              let match = regex.firstMatch(
                  in: trimmed,
                  range: NSRange(trimmed.startIndex..., in: trimmed)
              ),
              let range = Range(match.range(at: 1), in: trimmed) else {
            return nil
        }
        return String(trimmed[range])
    }

    // MARK: - Сетевые запросы к uchebnik.mos.ru

    static func refreshSession(cookies: String) async throws -> [String: Any] {
        let data = try await executeJSON(
            method: "POST",
            urlString: "\(baseURL)/acl/api/session/v2/refresh",
            token: "",
            cookies: cookies,
            bodyData: Data("null".utf8),
            contentType: "application/json"
        )
        return (try? JSONSerialization.jsonObject(with: data) as? [String: Any]) ?? [:]
    }

    static func fetchChallengeInfo(
        challengeID: String,
        token: String,
        cookies: String
    ) async throws -> [String: Any] {
        let data = try await executeJSON(
            method: "GET",
            urlString: "\(baseURL)/webtests/exam/rest/secure/challenge/\(challengeID)/info",
            token: token,
            cookies: cookies
        )
        return (try? JSONSerialization.jsonObject(with: data) as? [String: Any]) ?? [:]
    }

    static func startAttempt(
        challengeID: String,
        token: String,
        cookies: String
    ) async throws -> CdzAttemptSession {
        let data = try await executeJSON(
            method: "POST",
            urlString: "\(baseURL)/webtests/exam/rest/secure/challenge/\(challengeID)/start-attempt",
            token: token,
            cookies: cookies,
            bodyData: Data("{}".utf8),
            contentType: "application/json"
        )
        guard let root = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            throw CdzError.emptyTasks
        }
        let attemptID = int64(from: root["id"])
            ?? int64(from: root["attempt_id"])
            ?? 0
        let tasks = parseTasks(from: root)
        guard !tasks.isEmpty else {
            throw CdzError.emptyTasks
        }
        return CdzAttemptSession(
            challengeID: challengeID,
            attemptID: attemptID,
            tasks: tasks
        )
    }

    static func sendAnswer(
        requestJSON: String,
        token: String,
        cookies: String
    ) async throws -> String {
        let boundary = "----MeshBoundary\(UUID().uuidString.replacingOccurrences(of: "-", with: ""))"
        var body = Data()
        body.append("--\(boundary)\r\n".data(using: .utf8)!)
        body.append("Content-Disposition: form-data; name=\"request\"\r\n".data(using: .utf8)!)
        body.append("Content-Type: application/json\r\n\r\n".data(using: .utf8)!)
        body.append(Data(requestJSON.utf8))
        body.append("\r\n--\(boundary)--\r\n".data(using: .utf8)!)

        let data = try await executeJSON(
            method: "POST",
            urlString: "\(baseURL)/webtests/exam/rest/secure/challenge/task/answer",
            token: token,
            cookies: cookies,
            bodyData: body,
            contentType: "multipart/form-data; boundary=\(boundary)"
        )
        return String(data: data, encoding: .utf8) ?? ""
    }

    static func completeAttempt(
        challengeID: String,
        attemptID: Int64,
        token: String,
        cookies: String
    ) async throws -> String {
        let payload: [String: Any] = ["attempt_id": attemptID]
        let bodyData = try JSONSerialization.data(withJSONObject: payload)
        let data = try await executeJSON(
            method: "POST",
            urlString: "\(baseURL)/webtests/exam/rest/secure/challenge/\(challengeID)/complete_attempt",
            token: token,
            cookies: cookies,
            bodyData: bodyData,
            contentType: "application/json"
        )
        return String(data: data, encoding: .utf8) ?? ""
    }

    static func fetchResult(
        challengeID: String,
        attemptID: Int64,
        token: String,
        cookies: String
    ) async throws -> [String: Any] {
        let data = try await executeJSON(
            method: "GET",
            urlString: "\(baseURL)/webtests/exam/rest/secure/challenge/\(challengeID)/attempt/\(attemptID)/result",
            token: token,
            cookies: cookies
        )
        return (try? JSONSerialization.jsonObject(with: data) as? [String: Any]) ?? [:]
    }

    // MARK: - Решение заданий через AIService + TextbookService (RAG)

    static func buildPrompt(
        tasks: [CdzTaskItem],
        subject: String,
        textbookContext: String
    ) -> String {
        var lines: [String] = []
        lines.append("Предмет: \(subject)")
        if !textbookContext.isEmpty {
            lines.append("Контекст из учебника:\n\(textbookContext)\n")
        }
        lines.append("Реши все задания ЦДЗ и верни СТРОГО JSON-массив без лишнего текста:")
        lines.append("[{\"task\": 1, \"answer\": \"краткий ответ\", \"explanation\": \"пояснение\"}]")
        lines.append("")

        for task in tasks {
            lines.append("Задание \(task.number) [\(task.type)]: \(task.questionText)")
            if !task.options.isEmpty {
                for (idx, opt) in task.options.enumerated() {
                    lines.append("  \(idx + 1)) \(opt.text)")
                }
            }
            lines.append("")
        }
        return lines.joined(separator: "\n")
    }

    static func solveWithAI(
        tasks: [CdzTaskItem],
        subject: String,
        textbookContext: String,
        config: AIConfig
    ) async throws -> (answers: [CdzSolvedAnswer], modelUsed: String) {
        let prompt = buildPrompt(
            tasks: tasks,
            subject: subject,
            textbookContext: textbookContext
        )
        let system = """
        Ты школьный репетитор, решающий ЦДЗ МЭШ.
        Отвечай строго валидным JSON-массивом объектов:
        [{"task": <номер>, "answer": "<точный ответ или текст/номер варианта>", "explanation": "<короткое объяснение>"}]
        Не добавляй текст до или после JSON.
        """

        let res = try await AIService.sendChat(
            messages: [ChatPayloadMessage(role: "user", content: prompt)],
            systemPrompt: system,
            config: config
        )

        let answers = try parseAIResponse(res.text, tasks: tasks)
        return (answers, res.modelUsed)
    }

    // MARK: - Парсинг заданий и ответов

    static func parseTasks(from root: [String: Any]) -> [CdzTaskItem] {
        let rawTasks = (root["tasks"] as? [[String: Any]])
            ?? (root["items"] as? [[String: Any]])
            ?? ((root["variant"] as? [String: Any])?["tasks"] as? [[String: Any]])
            ?? []

        var result: [CdzTaskItem] = []
        for (idx, dict) in rawTasks.enumerated() {
            let id = int64(from: dict["id"]) ?? Int64(idx + 1)
            let type = (dict["type"] as? String)
                ?? (dict["task_type"] as? String)
                ?? "question"

            let rawQ = (dict["question"] as? String)
                ?? (dict["text"] as? String)
                ?? extractText(from: dict["question_elements"])
                ?? "Задание \(idx + 1)"
            let qText = stripHTML(rawQ)

            let rawOpts = (dict["options"] as? [[String: Any]])
                ?? (dict["answers"] as? [[String: Any]])
                ?? []
            let opts: [CdzOption] = rawOpts.enumerated().map { optIdx, optDict in
                let oid = (optDict["id"] as? String)
                    ?? (optDict["id"] as? NSNumber)?.stringValue
                    ?? "\(optIdx + 1)"
                let otext = stripHTML(
                    (optDict["text"] as? String)
                    ?? (optDict["value"] as? String)
                    ?? ""
                )
                return CdzOption(id: oid, text: otext)
            }

            result.append(
                CdzTaskItem(
                    id: id,
                    number: idx + 1,
                    type: type,
                    questionText: qText,
                    options: opts
                )
            )
        }
        return result
    }

    static func parseAIResponse(
        _ raw: String,
        tasks: [CdzTaskItem]
    ) throws -> [CdzSolvedAnswer] {
        guard let start = raw.firstIndex(of: "["),
              let end = raw.lastIndex(of: "]"),
              start <= end else {
            throw CdzError.invalidAIResponse("В ответе не найден JSON-массив.")
        }
        let jsonStr = String(raw[start...end])
        guard let data = jsonStr.data(using: .utf8),
              let arr = try? JSONSerialization.jsonObject(with: data) as? [[String: Any]] else {
            throw CdzError.invalidAIResponse("Некорректный JSON от модели.")
        }

        var solved: [CdzSolvedAnswer] = []
        for entry in arr {
            let num = (entry["task"] as? Int)
                ?? Int((entry["task"] as? String) ?? "")
                ?? (solved.count + 1)
            let answer = String(describing: entry["answer"] ?? "")
                .trimmingCharacters(in: .whitespacesAndNewlines)
            let explanation = (entry["explanation"] as? String) ?? ""
            let matchedTask = tasks.first(where: { $0.number == num })
            let preview = matchedTask?.questionText ?? "Задание \(num)"

            let display = explanation.isEmpty
                ? answer
                : "\(answer)\n(\(explanation))"

            solved.append(
                CdzSolvedAnswer(
                    id: matchedTask?.id ?? Int64(num),
                    taskNumber: num,
                    questionPreview: String(preview.prefix(120)),
                    answerText: display,
                    rawAnswer: answer
                )
            )
        }
        return solved
    }

    // MARK: - Хелперы

    private static func executeJSON(
        method: String,
        urlString: String,
        token: String,
        cookies: String,
        bodyData: Data? = nil,
        contentType: String? = nil
    ) async throws -> Data {
        guard let url = URL(string: urlString) else {
            throw CdzError.httpError(code: 0, message: "Некорректный URL")
        }
        var req = URLRequest(url: url)
        req.httpMethod = method
        req.timeoutInterval = 25
        req.setValue("application/json", forHTTPHeaderField: "Accept")
        req.setValue(baseURL, forHTTPHeaderField: "Origin")
        if !token.isEmpty {
            req.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
            req.setValue(token, forHTTPHeaderField: "Auth-Token")
        }
        if !cookies.isEmpty {
            req.setValue(cookies, forHTTPHeaderField: "Cookie")
        }
        if let contentType {
            req.setValue(contentType, forHTTPHeaderField: "Content-Type")
        }
        if let bodyData {
            req.httpBody = bodyData
        }

        let (data, response) = try await URLSession.shared.data(for: req)
        let status = (response as? HTTPURLResponse)?.statusCode ?? 0
        if status == 401 || status == 403 {
            throw CdzError.unauthorized
        }
        guard (200...299).contains(status) else {
            let txt = String(data: data, encoding: .utf8)?.prefix(160) ?? ""
            throw CdzError.httpError(code: status, message: String(txt))
        }
        return data
    }

    private static func extractText(from raw: Any?) -> String? {
        guard let arr = raw as? [[String: Any]] else { return nil }
        let joined = arr
            .compactMap { $0["text"] as? String }
            .joined(separator: " ")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        return joined.isEmpty ? nil : joined
    }

    private static func stripHTML(_ s: String) -> String {
        s.replacingOccurrences(of: "<[^>]+>", with: " ", options: .regularExpression)
            .replacingOccurrences(of: "\\s+", with: " ", options: .regularExpression)
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private static func int64(from raw: Any?) -> Int64? {
        if let n = raw as? NSNumber { return n.int64Value }
        if let i = raw as? Int { return Int64(i) }
        if let i = raw as? Int64 { return i }
        if let s = raw as? String { return Int64(s) }
        return nil
    }
}

// MARK: - Экран решения ЦДЗ (шторка в стиле Nothing OS)

struct CdzSolverSheetView: View {
    @EnvironmentObject private var store: AppStore
    @Environment(\.dismiss) private var dismiss

    @State private var challengeInput: String = ""
    @State private var subject: String = SampleData.subjects[0]
    @State private var isLoading: Bool = false
    @State private var statusText: String = "Вставь ссылку или ID теста ЦДЗ"
    @State private var errorText: String? = nil
    @State private var solvedAnswers: [CdzSolvedAnswer] = []
    @State private var modelUsed: String? = nil

    var body: some View {
        NavigationStack {
            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: 14) {
                    TextField("Ссылка на ЦДЗ или числовой ID", text: $challengeInput)
                        .font(.system(size: 13))
                        .foregroundStyle(.white)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        .padding(12)
                        .background(Color.white.opacity(0.08))
                        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))

                    Picker("Предмет", selection: $subject) {
                        ForEach(SampleData.subjects, id: \.self) { sub in
                            Text(sub).tag(sub)
                        }
                    }
                    .tint(store.theme.accent.color)

                    Text(errorText ?? statusText)
                        .font(.system(size: 12))
                        .foregroundStyle(errorText == nil ? DesignTokens.textMuted : Color(hex: 0xEF4444))

                    Button {
                        Task { await runSolve() }
                    } label: {
                        HStack(spacing: 8) {
                            if isLoading {
                                ProgressView().tint(store.theme.accent.onColor)
                            }
                            Text(isLoading ? "Решаю ЦДЗ..." : "Загрузить и решить")
                                .font(.system(size: 14, weight: .bold))
                        }
                        .foregroundStyle(store.theme.accent.onColor)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 12)
                        .background(store.theme.accent.color)
                        .clipShape(Capsule())
                    }
                    .buttonStyle(.plain)
                    .disabled(isLoading)

                    if let m = modelUsed {
                        Text("Модель: \(m)")
                            .font(.system(size: 10, design: .monospaced))
                            .foregroundStyle(DesignTokens.textMuted)
                    }

                    ForEach(solvedAnswers) { item in
                        VStack(alignment: .leading, spacing: 6) {
                            Text("ЗАДАНИЕ \(item.taskNumber)")
                                .font(.system(size: 10, weight: .bold, design: .monospaced))
                                .foregroundStyle(store.theme.accent.color)
                            Text(item.questionPreview)
                                .font(.system(size: 12))
                                .foregroundStyle(DesignTokens.textMuted)
                                .lineLimit(2)
                            Text(item.answerText)
                                .font(.system(size: 14, weight: .semibold))
                                .foregroundStyle(.white)
                        }
                        .padding(12)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .oledCard(theme: store.theme, radius: 14)
                    }
                }
                .padding(16)
            }
            .background(Color.black)
            .navigationTitle("Решение ЦДЗ")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Закрыть") { dismiss() }
                        .foregroundStyle(store.theme.accent.color)
                }
            }
        }
        .preferredColorScheme(.dark)
    }

    @MainActor
    private func runSolve() async {
        guard !isLoading else { return }
        guard let challengeID = CdzService.extractChallengeID(from: challengeInput) else {
            errorText = CdzError.invalidChallengeURL.localizedDescription
            return
        }

        isLoading = true
        errorText = nil
        statusText = "Открываю попытку ЦДЗ #\(challengeID)..."
        defer { isLoading = false }

        do {
            let token = store.meshToken()
            let cookies = store.meshCookies()
            _ = try? await CdzService.refreshSession(cookies: cookies)

            let attempt = try await CdzService.startAttempt(
                challengeID: challengeID,
                token: token,
                cookies: cookies
            )

            statusText = "Найдено заданий: \(attempt.tasks.count). Решаю через ИИ..."
            let context = attempt.tasks
                .prefix(5)
                .map {
                    TextbookService.searchContext(
                        for: $0.questionText,
                        subject: subject,
                        chunks: store.textbookChunks
                    )
                }
                .filter { !$0.isEmpty }
                .joined(separator: "\n")

            let res = try await CdzService.solveWithAI(
                tasks: attempt.tasks,
                subject: subject,
                textbookContext: context,
                config: store.aiConfig
            )
            solvedAnswers = res.answers
            modelUsed = res.modelUsed
            statusText = "Готово! Решено заданий: \(res.answers.count)"
        } catch {
            errorText = error.localizedDescription
        }
    }
}