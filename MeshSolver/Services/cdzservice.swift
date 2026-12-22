import Foundation
import SwiftUI
import UIKit

// MARK: - Ошибки ЦДЗ

enum CdzError: LocalizedError {
    case invalidChallengeURL
    case unauthorized
    case httpError(code: Int, message: String)
    case emptyTasks
    case invalidAIResponse(String)
    case missingSession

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
        case .missingSession:
            return "Нет cookie-сессии МЭШ. Войди в МЭШ заново."
        }
    }
}

// MARK: - Модели заданий и ответов ЦДЗ

struct CdzOption: Identifiable, Equatable {
    let id: String
    let text: String
    let imageURL: String
    let description: String
    let source: Bool
    let isGroup: Bool

    init(
        id: String,
        text: String,
        imageURL: String = "",
        description: String = "",
        source: Bool = false,
        isGroup: Bool = false
    ) {
        self.id = id
        self.text = text
        self.imageURL = imageURL
        self.description = description
        self.source = source
        self.isGroup = isGroup
    }

    var displayText: String {
        let base = text.isEmpty ? description : text
        return base.isEmpty ? id : base
    }
}

struct CdzInlineGap: Equatable {
    let textId: String
    let positionId: String
    let options: [CdzOption]
}

struct CdzGapInput: Equatable {
    let textId: String
    let positionId: String
}

struct CdzOrderGroup: Equatable {
    let groupId: String
    let options: [CdzOption]
}

struct CdzTaskItem: Identifiable, Equatable {
    let id: Int64
    let number: Int
    let type: String
    let questionText: String
    let options: [CdzOption]
    let imageURLs: [String]
    let inlineGaps: [CdzInlineGap]
    let gapInputs: [CdzGapInput]
    let orderGroups: [CdzOrderGroup]

    static func == (lhs: CdzTaskItem, rhs: CdzTaskItem) -> Bool {
        lhs.id == rhs.id &&
        lhs.number == rhs.number &&
        lhs.type == rhs.type &&
        lhs.questionText == rhs.questionText &&
        lhs.options == rhs.options &&
        lhs.imageURLs == rhs.imageURLs
    }
}

struct CdzSolvedAnswer: Identifiable, Equatable {
    let id: Int64
    let taskNumber: Int
    let questionPreview: String
    let answerText: String
    let rawAnswer: String
}

struct CdzTaskSendResult: Identifiable, Equatable {
    let id: Int64
    let taskNumber: Int
    let ok: Bool
    let message: String
}

struct CdzBatchSendReport: Equatable {
    let sent: Int
    let failed: Int
    let totalInScript: Int
    let warnings: [String]
    let results: [CdzTaskSendResult]
}

struct CdzAiParseResult {
    let answersByTaskId: [Int64: [String: Any]]
    let displayByTaskId: [Int64: String]
    let totalInScript: Int
    let warnings: [String]
    let error: String?
}

struct CdzSessionAuth {
    var token: String
    var userId: String
    var profileId: String
    var profileJSON: String
    var cookies: [String: String]
}

struct CdzAttemptSession {
    let challengeID: String
    let pageURL: String
    let attemptID: Int64
    let title: String
    let tasks: [CdzTaskItem]
    let solvedTaskIDs: Set<Int64>
    var auth: CdzSessionAuth
}

// MARK: - Хранилище cookie для сессии ЦДЗ

enum CdzCookieJar {
    static func parse(header: String) -> [String: String] {
        var out: [String: String] = [:]
        for part in header.split(separator: ";") {
            let trimmed = part.trimmingCharacters(in: .whitespacesAndNewlines)
            guard let eq = trimmed.firstIndex(of: "=") else { continue }
            let k = String(trimmed[..<eq]).trimmingCharacters(in: .whitespaces)
            let v = String(trimmed[trimmed.index(after: eq)...]).trimmingCharacters(in: .whitespaces)
            if !k.isEmpty, !v.isEmpty { out[k] = v }
        }
        return out
    }

    static func parse(jsonOrHeader raw: String) -> [String: String] {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return [:] }
        if trimmed.hasPrefix("{"),
           let data = trimmed.data(using: .utf8),
           let dict = try? JSONSerialization.jsonObject(with: data) as? [String: String] {
            return dict
        }
        return parse(header: trimmed)
    }

    static func header(from cookies: [String: String]) -> String {
        cookies.map { "\($0.key)=\($0.value)" }.joined(separator: "; ")
    }

    static func storeSetCookies(from response: HTTPURLResponse, into cookies: inout [String: String]) {
        guard let url = response.url else { return }
        var headers: [String: String] = [:]
        for (k, v) in response.allHeaderFields {
            if let ks = k as? String, let vs = v as? String {
                headers[ks] = vs
            }
        }
        let parsed = HTTPCookie.cookies(withResponseHeaderFields: headers, for: url)
        for c in parsed where !c.name.isEmpty {
            if c.value.isEmpty {
                cookies.removeValue(forKey: c.name)
            } else {
                cookies[c.name] = c.value
            }
        }
    }

    static func hasSessionCookies(_ cookies: [String: String]) -> Bool {
        let keys = ["aupd_token", "Session-Id-External", "Session-Eom-Profile", "aet", "auth_token"]
        return keys.contains { !(cookies[$0]?.isEmpty ?? true) }
    }
}

private final class CdzNoRedirectDelegate: NSObject, URLSessionTaskDelegate {
    func urlSession(
        _ session: URLSession,
        task: URLSessionTask,
        willPerformHTTPRedirection response: HTTPURLResponse,
        newRequest request: URLRequest,
        completionHandler: @escaping (URLRequest?) -> Void
    ) {
        completionHandler(nil)
    }
}

// MARK: - Сервис ЦДЗ (uchebnik.mos.ru + JSON-промпт + AIService)

enum CdzService {
    private static let baseURL = "https://uchebnik.mos.ru"

    private static let schoolOrigin = "https://school.mos.ru"
    private static let userAgent = "Mozilla/5.0 (iPhone; CPU iPhone OS 17_0 like Mac OS X) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/17.0 Mobile/15E148 Safari/604.1"

    static func derivePageURL(from startURL: String) -> String? {
        let trimmed = startURL.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }
        if let comps = URLComponents(string: trimmed),
           let items = comps.queryItems,
           let activity = items.first(where: { $0.name == "activity_url" })?.value,
           activity.hasPrefix("http://") || activity.hasPrefix("https://") {
            let rest = items.filter { $0.name != "activity_url" }
            if rest.isEmpty { return activity }
            var actComps = URLComponents(string: activity)
            var merged = actComps?.queryItems ?? []
            merged.append(contentsOf: rest)
            actComps?.queryItems = merged
            return actComps?.string ?? activity
        }
        if extractChallengeID(from: trimmed) != nil {
            if trimmed.hasPrefix("http://") || trimmed.hasPrefix("https://") {
                return trimmed
            }
            if let id = extractChallengeID(from: trimmed) {
                return "\(baseURL)/exam/challenge/\(id)"
            }
        }
        return nil
    }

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

    // MARK: - SSO-сессия uchebnik.mos.ru (CdzSessionBootstrap)

    static func establishSession(
        referer: String,
        fallbackToken: String,
        rawCookies: String
    ) async -> CdzSessionAuth? {
        var jar = CdzCookieJar.parse(jsonOrHeader: rawCookies)
        var eomToken: String? = nil
        var profileIdOverride: String? = nil
        var refreshedOK = false

        if CdzCookieJar.hasSessionCookies(jar),
           let refreshed = await refreshOnce(referer: referer, cookies: &jar),
           let t = refreshed.token, !t.isEmpty {
            eomToken = t
            if let p = refreshed.profileId, !p.isEmpty { profileIdOverride = p }
            refreshedOK = true
        }

        if !refreshedOK, !jar.isEmpty {
            jar.removeValue(forKey: "Session-Id-External")
            jar.removeValue(forKey: "Session-Eom-Profile")
            if let boot = await bootstrapSSO(cookies: &jar) {
                if let t = boot, !t.isEmpty { eomToken = t }
                if let refreshed = await refreshOnce(referer: referer, cookies: &jar) {
                    if let t = refreshed.token, !t.isEmpty { eomToken = t }
                    if let p = refreshed.profileId, !p.isEmpty { profileIdOverride = p }
                }
            }
        }

        let cleanFallback = fallbackToken
            .replacingOccurrences(of: "Bearer ", with: "")
            .trimmingCharacters(in: .whitespacesAndNewlines)

        let accessToken = eomToken
            ?? jar["aupd_token"]
            ?? (cleanFallback.isEmpty ? nil : cleanFallback)

        guard let finalToken = accessToken, !finalToken.isEmpty else { return nil }

        let claims = jwtClaims(from: finalToken)
        let userId = jsonString(claims["usr"])
            .ifEmpty(jsonString(claims["sub"]))
            .ifEmpty(jar["obr_id"] ?? "")
            .ifEmpty(KeychainHelper.load(for: "mesh_person_id"))
            .ifEmpty(KeychainHelper.load(for: "mesh_student_id"))
            .ifEmpty(KeychainHelper.load(for: "mesh_profile_id"))

        let profiles = (claims["prf"] as? [[String: Any]]) ?? []
        let chosenProfile: [String: Any]? = {
            if let pref = profileIdOverride, !pref.isEmpty {
                return profiles.first { jsonString($0["id"]) == pref }
                    ?? profiles.first { jsonString($0["type"]) == "student" }
                    ?? profiles.first
            }
            return profiles.first { jsonString($0["type"]) == "student" }
                ?? profiles.first
        }()

        let profileId = (profileIdOverride ?? "")
            .ifEmpty(jsonString(chosenProfile?["id"]))
            .ifEmpty(KeychainHelper.load(for: "mesh_student_id"))
            .ifEmpty(KeychainHelper.load(for: "mesh_profile_id"))

        let profileJSON: String = {
            if let cp = chosenProfile, !jsonString(cp["id"]).isEmpty,
               let data = try? JSONSerialization.data(withJSONObject: cp),
               let s = String(data: data, encoding: .utf8) {
                return s
            }
            let stub: [String: Any] = ["id": profileId, "type": "student"]
            if let data = try? JSONSerialization.data(withJSONObject: stub),
               let s = String(data: data, encoding: .utf8) {
                return s
            }
            return "{\"id\":\"\(profileId)\",\"type\":\"student\"}"
        }()

        persistCookies(jar)

        return CdzSessionAuth(
            token: finalToken,
            userId: userId,
            profileId: profileId,
            profileJSON: profileJSON,
            cookies: jar
        )
    }

    private static func bootstrapSSO(cookies: inout [String: String]) async -> String? {
        guard !cookies.isEmpty else { return nil }
        let state = UUID().uuidString.replacingOccurrences(of: "-", with: "")
        var redirectComps = URLComponents(string: "\(baseURL)/authenticate")
        redirectComps?.queryItems = [
            URLQueryItem(name: "backurl", value: "/exam/"),
            URLQueryItem(name: "role", value: "student"),
            URLQueryItem(name: "rgn", value: "77")
        ]
        var authComps = URLComponents(string: "\(schoolOrigin)/v1/oauth/sudir/authorize")
        authComps?.queryItems = [
            URLQueryItem(name: "client_id", value: "library"),
            URLQueryItem(name: "scope", value: "email phone profile oic_given_name oic_family_name oic_middle_name oic_birthdate"),
            URLQueryItem(name: "response_type", value: "code"),
            URLQueryItem(name: "response_mode", value: "query"),
            URLQueryItem(name: "redirect_uri", value: redirectComps?.string ?? "\(baseURL)/authenticate"),
            URLQueryItem(name: "state", value: state)
        ]
        guard var current = authComps?.string else { return nil }

        let delegate = CdzNoRedirectDelegate()
        let session = URLSession(configuration: .ephemeral, delegate: delegate, delegateQueue: nil)
        defer { session.finishTasksAndInvalidate() }

        var capturedCode: String? = nil
        var capturedState: String? = nil

        for _ in 0..<8 {
            guard let url = URL(string: current) else { return nil }
            var req = URLRequest(url: url)
            req.timeoutInterval = 20
            req.setValue(userAgent, forHTTPHeaderField: "User-Agent")
            req.setValue("text/html,application/xhtml+xml,application/xml;q=0.9,*/*;q=0.8", forHTTPHeaderField: "Accept")
            req.setValue("ru-RU,ru;q=0.9", forHTTPHeaderField: "Accept-Language")
            req.setValue("\(baseURL)/exam/", forHTTPHeaderField: "Referer")
            if let host = url.host,
               host.contains("school.mos.ru") || host.contains("login.mos.ru"),
               let bearer = cookies["aet"] ?? cookies["auth_token"],
               !bearer.isEmpty {
                req.setValue("Bearer \(bearer)", forHTTPHeaderField: "Authorization")
            }
            if !cookies.isEmpty {
                req.setValue(CdzCookieJar.header(from: cookies), forHTTPHeaderField: "Cookie")
            }

            guard let (data, resp) = try? await session.data(for: req),
                  let http = resp as? HTTPURLResponse else {
                return nil
            }
            CdzCookieJar.storeSetCookies(from: http, into: &cookies)
            guard (200...399).contains(http.statusCode) else { return nil }

            let location = http.value(forHTTPHeaderField: "Location")
            let body = String(data: data, encoding: .utf8) ?? ""
            guard let nextRaw = location ?? metaRefreshURL(in: body) else { return nil }
            let resolved = resolveRelativeURL(base: current, location: nextRaw)

            if let comps = URLComponents(string: resolved),
               comps.host?.lowercased() == "uchebnik.mos.ru",
               comps.path.hasPrefix("/authenticate") {
                let code = comps.queryItems?.first(where: { $0.name == "code" })?.value ?? ""
                let st = comps.queryItems?.first(where: { $0.name == "state" })?.value ?? ""
                guard !code.isEmpty, !st.isEmpty else { return nil }
                capturedCode = code
                capturedState = st
                break
            }
            current = resolved
        }

        guard let code = capturedCode,
              let st = capturedState,
              st == state else {
            return nil
        }

        var cbComps = URLComponents(string: "\(baseURL)/acl/api/session/callback")
        cbComps?.queryItems = [
            URLQueryItem(name: "state", value: st),
            URLQueryItem(name: "code", value: code),
            URLQueryItem(name: "rgn", value: "77"),
            URLQueryItem(name: "aupd_current_role", value: "student")
        ]
        guard let cbURL = cbComps?.url else { return nil }
        var cbReq = URLRequest(url: cbURL)
        cbReq.timeoutInterval = 20
        cbReq.setValue(userAgent, forHTTPHeaderField: "User-Agent")
        cbReq.setValue("application/json, text/plain, */*", forHTTPHeaderField: "Accept")
        cbReq.setValue("\(baseURL)/exam/", forHTTPHeaderField: "Referer")
        if !cookies.isEmpty {
            cbReq.setValue(CdzCookieJar.header(from: cookies), forHTTPHeaderField: "Cookie")
        }

        guard let (cbData, cbResp) = try? await session.data(for: cbReq),
              let cbHTTP = cbResp as? HTTPURLResponse,
              (200...299).contains(cbHTTP.statusCode) else {
            return nil
        }
        CdzCookieJar.storeSetCookies(from: cbHTTP, into: &cookies)
        let raw = (String(data: cbData, encoding: .utf8) ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        if looksLikeJWT(raw) { return raw }
        if let obj = try? JSONSerialization.jsonObject(with: cbData) as? [String: Any],
           let eom = obj["accessTokenEom"] as? String, !eom.isEmpty {
            return eom
        }
        return CdzCookieJar.hasSessionCookies(cookies) ? "" : nil
    }

    private static func refreshOnce(
        referer: String,
        cookies: inout [String: String]
    ) async -> (token: String?, profileId: String?)? {
        guard let url = URL(string: "\(baseURL)/acl/api/session/v2/refresh") else { return nil }
        var req = URLRequest(url: url)
        req.httpMethod = "POST"
        req.timeoutInterval = 20
        req.httpBody = Data("null".utf8)
        req.setValue(userAgent, forHTTPHeaderField: "User-Agent")
        req.setValue("application/json;charset=UTF-8", forHTTPHeaderField: "Accept")
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        req.setValue("testw", forHTTPHeaderField: "X-Mes-Subsystem")
        req.setValue(baseURL, forHTTPHeaderField: "Origin")
        req.setValue(referer, forHTTPHeaderField: "Referer")
        if !cookies.isEmpty {
            req.setValue(CdzCookieJar.header(from: cookies), forHTTPHeaderField: "Cookie")
        }
        guard let (data, resp) = try? await URLSession.shared.data(for: req),
              let http = resp as? HTTPURLResponse else {
            return nil
        }
        CdzCookieJar.storeSetCookies(from: http, into: &cookies)
        guard (200...299).contains(http.statusCode) else { return nil }

        let text = (String(data: data, encoding: .utf8) ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        if looksLikeJWT(text) { return (text, nil) }
        if let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any] {
            let tok = (obj["accessTokenEom"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines)
            let pid = (obj["profileId"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines)
            return (tok?.isEmpty == true ? nil : tok, pid?.isEmpty == true ? nil : pid)
        }
        return nil
    }

    private static func persistCookies(_ cookies: [String: String]) {
        guard !cookies.isEmpty,
              let data = try? JSONSerialization.data(withJSONObject: cookies),
              let str = String(data: data, encoding: .utf8) else { return }
        KeychainHelper.save(str, for: "mesh_auth_cookies")
    }

    // MARK: - Сетевые запросы к uchebnik.mos.ru

    static func startAttempt(
        rawInput: String,
        fallbackToken: String,
        rawCookies: String
    ) async throws -> CdzAttemptSession {
        guard let pageURL = derivePageURL(from: rawInput),
              let challengeID = extractChallengeID(from: pageURL) else {
            throw CdzError.invalidChallengeURL
        }

        guard var auth = await establishSession(
            referer: pageURL,
            fallbackToken: fallbackToken,
            rawCookies: rawCookies
        ) else {
            throw CdzError.missingSession
        }

        let personId = auth.userId
            .ifEmpty(KeychainHelper.load(for: "mesh_person_id"))
            .ifEmpty(KeychainHelper.load(for: "mesh_student_id"))
            .ifEmpty("0")

        let comps = URLComponents(string: pageURL)
        let paramValue: (String) -> String = { name in
            comps?.queryItems?.first(where: { $0.name == name })?.value ?? ""
        }
        let actorRaw = paramValue("actor").removingPercentEncoding ?? paramValue("actor")
        let actorStr: String = {
            let t = actorRaw.trimmingCharacters(in: .whitespacesAndNewlines)
            if t.hasPrefix("{") { return t }
            let stub: [String: Any] = ["objectType": "Agent", "account": ["name": "77:\(personId)"]]
            if let d = try? JSONSerialization.data(withJSONObject: stub),
               let s = String(data: d, encoding: .utf8) {
                return s
            }
            return "{\"objectType\":\"Agent\",\"account\":{\"name\":\"77:\(personId)\"}}"
        }()

        let regParam = paramValue("registration")
        let activityIdParam = paramValue("activityId").ifEmpty("\(baseURL)/exam/challenge/\(challengeID)")
        let contextParam = paramValue("context")
        let isCorrupted = challengeID.isEmpty || actorStr.isEmpty || regParam.isEmpty || activityIdParam.isEmpty || contextParam.isEmpty

        let payload: [String: Any] = [
            "actorParam": actorStr,
            "registrationParam": regParam,
            "activityIdParam": activityIdParam,
            "resultOverviewUrl": "\(baseURL)/exam/challenge/\(challengeID)/attempt/{attemptId}",
            "resultManagementUrl": "\(baseURL)/exam/challenge/\(challengeID)/context/{assignmentContextId}/attempt/{attemptId}",
            "context": contextParam,
            "contextCorrupted": isCorrupted
        ]
        let bodyData = try JSONSerialization.data(withJSONObject: payload)

        let data = try await executeWithRetry(
            method: "POST",
            urlString: "\(baseURL)/webtests/exam/rest/secure/challenge/\(challengeID)/start-attempt",
            referer: pageURL,
            auth: &auth,
            bodyData: bodyData,
            contentType: "application/json",
            fallbackToken: fallbackToken,
            rawCookies: rawCookies
        )

        guard let root = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            throw CdzError.emptyTasks
        }
        let attemptID = int64(from: root["id"])
            ?? int64(from: root["attempt_id"])
            ?? 0
        let title = (root["title"] as? String)
            ?? (root["name"] as? String)
            ?? ((root["challenge"] as? [String: Any])?["title"] as? String)
            ?? "ЦДЗ #\(challengeID)"
        let parsed = parseTasks(from: root)
        guard !parsed.tasks.isEmpty else {
            throw CdzError.emptyTasks
        }
        return CdzAttemptSession(
            challengeID: challengeID,
            pageURL: pageURL,
            attemptID: attemptID,
            title: title,
            tasks: parsed.tasks,
            solvedTaskIDs: parsed.solvedIDs,
            auth: auth
        )
    }

    static func sendAnswer(
        taskID: Int64,
        attemptID: Int64,
        answerDict: [String: Any],
        pageURL: String,
        auth: inout CdzSessionAuth,
        fallbackToken: String,
        rawCookies: String
    ) async throws -> String {
        let payload: [String: Any] = [
            "challenge_task_id": taskID,
            "challenge_attempt_id": attemptID,
            "answer": answerDict
        ]
        let requestData = try JSONSerialization.data(withJSONObject: payload)
        let boundary = "----MeshBoundary\(UUID().uuidString.replacingOccurrences(of: "-", with: ""))"
        var body = Data()
        body.append("--\(boundary)\r\n".data(using: .utf8)!)
        body.append("Content-Disposition: form-data; name=\"request\"; filename=\"blob\"\r\n".data(using: .utf8)!)
        body.append("Content-Type: application/json\r\n\r\n".data(using: .utf8)!)
        body.append(requestData)
        body.append("\r\n--\(boundary)--\r\n".data(using: .utf8)!)

        let data = try await executeWithRetry(
            method: "POST",
            urlString: "\(baseURL)/webtests/exam/rest/secure/challenge/task/answer",
            referer: pageURL,
            auth: &auth,
            bodyData: body,
            contentType: "multipart/form-data; boundary=\(boundary)",
            fallbackToken: fallbackToken,
            rawCookies: rawCookies
        )
        return String(data: data, encoding: .utf8) ?? ""
    }

    static func completeAttempt(
        challengeID: String,
        pageURL: String,
        auth: inout CdzSessionAuth,
        fallbackToken: String,
        rawCookies: String
    ) async throws -> String {
        let payload: [String: Any] = ["challenge_id": Int64(challengeID) ?? 0]
        let bodyData = try JSONSerialization.data(withJSONObject: payload)
        let data = try await executeWithRetry(
            method: "POST",
            urlString: "\(baseURL)/webtests/exam/rest/secure/challenge/\(challengeID)/complete_attempt",
            referer: pageURL,
            auth: &auth,
            bodyData: bodyData,
            contentType: "application/json",
            fallbackToken: fallbackToken,
            rawCookies: rawCookies
        )
        return String(data: data, encoding: .utf8) ?? ""
    }

    // MARK: - Генератор JSON-промпта (CdzAiScriptRunner.kt)

    static func buildJsonPrompt(
        title: String,
        tasks: [CdzTaskItem],
        onlyUnsolved: Bool,
        solvedIDs: Set<Int64>,
        textbookContext: String = ""
    ) -> String {
        let targetTasks = onlyUnsolved
            ? tasks.filter { !solvedIDs.contains($0.id) }
            : tasks

        var lines: [String] = []
        lines.append("Реши задания из ЦДЗ (тема: \(title.ifEmpty("ЦДЗ"))) и верни JSON со СВОИМИ РЕШЁННЫМИ ОТВЕТАМИ для автозаполнения.")
        lines.append("Никаких заглушек: сначала прочитай вопрос и варианты каждого задания, затем вычисли правильный ответ и запиши его в поле \"answer\".")
        lines.append("Выводи только валидный JSON (можно внутри ```json ... ```).")
        lines.append("")
        lines.append("СТРУКТУРА JSON:")
        lines.append("{")
        lines.append("  \"answers\": [")
        lines.append("    { \"task\": <номер_задания>, \"answer\": <вычисленный_ответ> }")
        lines.append("  ]")
        lines.append("}")
        lines.append("")
        lines.append("ТИПЫ ПОЛЯ \"answer\":")
        lines.append("- single: одна буква верного варианта (например \"a\")")
        lines.append("- multiple: массив букв всех верных вариантов (например [\"a\", \"c\"])")
        lines.append("- number: число (например 42 или 3.14)")
        lines.append("- number/interval: строка интервала (например \"[x; y)\")")
        lines.append("- string / free: строка с текстом ответа")
        lines.append("- order: массив букв в нужном порядке")
        lines.append("- match: объект {\"a\": \"1\", \"b\": \"2\"}")
        lines.append("- groups: объект {\"G1\": [\"a\"], \"G2\": [\"b\"]}")
        lines.append("- inline / gap (выбор): объект {\"1\": \"a\", \"2\": \"b\"}")
        lines.append("- gap/text/input (ввод): объект {\"1\": \"текст\"}")
        lines.append("")

        if !textbookContext.isEmpty {
            lines.append("Контекст из учебника:")
            lines.append(textbookContext)
            lines.append("")
        }

        lines.append("=== ЗАДАНИЯ ===")
        lines.append("")

        for task in targetTasks {
            lines.append("Задание \(task.number) [\(shortTypeHint(task.type))]:")
            if !task.questionText.isEmpty {
                lines.append(task.questionText)
            }
            for (imgIdx, imgURL) in task.imageURLs.enumerated() {
                lines.append("  [Изображение \(imgIdx + 1): \(imgURL)]")
            }

            if task.type == "answer/match" || task.type.hasPrefix("answer/match/") {
                let left = task.options.filter { $0.source }
                let right = task.options.filter { !$0.source }
                lines.append("  Левый столбец:")
                for (i, opt) in left.enumerated() {
                    lines.append("    \(indexToLetter(i))) \(opt.displayText)")
                }
                lines.append("  Правый столбец:")
                for (i, opt) in right.enumerated() {
                    lines.append("    \(i + 1)) \(opt.displayText)")
                }
                let lastLeft = indexToLetter(max(0, left.count - 1))
                lines.append("  Тип answer: словарь {\"a..\(lastLeft)\": \"1..\(max(1, right.count))\"}")
            } else if task.type == "answer/groups" {
                let groups = task.options.filter { $0.isGroup }
                let items = task.options.filter { !$0.isGroup }
                lines.append("  Группы:")
                for (i, g) in groups.enumerated() {
                    lines.append("    G\(i + 1): \(g.displayText)")
                }
                lines.append("  Элементы:")
                for (i, item) in items.enumerated() {
                    lines.append("    \(indexToLetter(i))) \(item.displayText)")
                }
                let lastItem = indexToLetter(max(0, items.count - 1))
                let hints = groups.indices.map { "\"G\($0 + 1)\": [\"буквы a..\(lastItem)\"]" }.joined(separator: ", ")
                lines.append("  Тип answer: словарь {\(hints)}")
            } else if isInlineChoice(task.type), !task.inlineGaps.isEmpty {
                for (gIdx, gap) in task.inlineGaps.enumerated() {
                    let opts = gap.options.enumerated().map { "\(indexToLetter($0.offset))) \($0.element.displayText)" }.joined(separator: " | ")
                    lines.append("  Пропуск \(gIdx + 1): \(opts)")
                }
                let hints = task.inlineGaps.indices.map { "\"\($0 + 1)\": \"буква\"" }.joined(separator: ", ")
                lines.append("  Тип answer: словарь {\(hints)}")
            } else if isGapTextInput(task.type), !task.gapInputs.isEmpty {
                lines.append("  Пропуски для ввода: \(task.gapInputs.count) шт.")
                let hints = task.gapInputs.indices.map { "\"\($0 + 1)\": \"текст\"" }.joined(separator: ", ")
                lines.append("  Тип answer: словарь {\(hints)}")
            } else if task.type == "answer/order/multiple", !task.orderGroups.isEmpty {
                for (gIdx, group) in task.orderGroups.enumerated() {
                    let opts = group.options.enumerated().map { "\(indexToLetter($0.offset))) \($0.element.displayText)" }.joined(separator: " | ")
                    lines.append("  Цепочка G\(gIdx + 1): \(opts)")
                }
                let hints = task.orderGroups.indices.map { "\"G\($0 + 1)\": [\"буквы\"]" }.joined(separator: ", ")
                lines.append("  Тип answer: словарь {\(hints)}")
            } else if !task.options.isEmpty {
                lines.append("  Варианты:")
                for (i, opt) in task.options.enumerated() {
                    lines.append("    \(indexToLetter(i))) \(opt.displayText)")
                }
                let lastLetter = indexToLetter(task.options.count - 1)
                let hint: String = {
                    switch task.type {
                    case "answer/multiple": return "массив верных букв (a..\(lastLetter))"
                    case "answer/order": return "массив всех букв a..\(lastLetter) в верном порядке"
                    default: return "одна верная буква (a..\(lastLetter))"
                    }
                }()
                lines.append("  Тип answer: \(hint)")
            } else {
                let hint: String = {
                    switch task.type {
                    case "answer/number": return "одно число"
                    case "answer/number/interval": return "строка интервала (например \"[x; y)\")"
                    default: return "строка с ответом"
                    }
                }()
                lines.append("  Тип answer: \(hint)")
            }
            lines.append("")
        }
        return lines.joined(separator: "\n").trimmingCharacters(in: .whitespacesAndNewlines)
    }

    static func solveWithAI(
        title: String,
        tasks: [CdzTaskItem],
        onlyUnsolved: Bool,
        solvedIDs: Set<Int64>,
        subject: String,
        textbookContext: String,
        config: AIConfig
    ) async throws -> (rawJSON: String, modelUsed: String) {
        let prompt = buildJsonPrompt(
            title: title,
            tasks: tasks,
            onlyUnsolved: onlyUnsolved,
            solvedIDs: solvedIDs,
            textbookContext: textbookContext
        )
        let system = """
        Ты школьный репетитор, решающий ЦДЗ МЭШ (\(subject)).
        Верни строго валидный JSON-объект вида {"answers": [{"task": 1, "answer": ...}]}.
        Не добавляй лишних пояснений вне JSON.
        """
        let res = try await AIService.sendChat(
            messages: [ChatPayloadMessage(role: "user", content: prompt)],
            systemPrompt: system,
            config: config
        )
        let extracted = extractJsonPayload(from: res.text) ?? res.text.trimmingCharacters(in: .whitespacesAndNewlines)
        return (extracted, res.modelUsed)
    }

    // MARK: - Парсинг JSON-ответа и конвертация в формат API МЭШ

    static func extractJsonPayload(from raw: String) -> String? {
        let pattern = #"```(?:json|javascript|js|ts)?\s*([\s\S]*?)```"#
        if let regex = try? NSRegularExpression(pattern: pattern, options: .caseInsensitive) {
            let range = NSRange(raw.startIndex..., in: raw)
            for match in regex.matches(in: raw, range: range) {
                if let r = Range(match.range(at: 1), in: raw) {
                    let candidate = String(raw[r]).trimmingCharacters(in: .whitespacesAndNewlines)
                    if candidate.hasPrefix("{") || candidate.hasPrefix("[") {
                        return candidate
                    }
                }
            }
        }
        guard let startObj = raw.firstIndex(of: "{"),
              let startArr = raw.firstIndex(of: "[") else {
            if let s = raw.firstIndex(of: "{") { return balancedJSON(in: raw, from: s) }
            if let s = raw.firstIndex(of: "[") { return balancedJSON(in: raw, from: s) }
            return nil
        }
        return balancedJSON(in: raw, from: min(startObj, startArr))
    }

    private static func balancedJSON(in raw: String, from start: String.Index) -> String? {
        let openChar = raw[start]
        let closeChar: Character = openChar == "{" ? "}" : "]"
        var depth = 0
        var inString = false
        var escaped = false
        var idx = start
        while idx < raw.endIndex {
            let ch = raw[idx]
            if escaped { escaped = false }
            else if ch == "\\" && inString { escaped = true }
            else if ch == "\"" { inString.toggle() }
            else if !inString {
                if ch == openChar { depth += 1 }
                else if ch == closeChar {
                    depth -= 1
                    if depth == 0 {
                        return String(raw[start...idx])
                    }
                }
            }
            idx = raw.index(after: idx)
        }
        return nil
    }

    static func parseAiScriptResponse(rawScript: String, tasks: [CdzTaskItem]) -> CdzAiParseResult {
        guard let jsonText = extractJsonPayload(from: rawScript),
              let data = jsonText.data(using: .utf8),
              let parsed = try? JSONSerialization.jsonObject(with: data) else {
            return CdzAiParseResult(
                answersByTaskId: [:],
                displayByTaskId: [:],
                totalInScript: 0,
                warnings: [],
                error: "В тексте не найден валидный JSON."
            )
        }

        var entries: [(Int, Any)] = []
        if let arr = parsed as? [[String: Any]] {
            for (i, obj) in arr.enumerated() {
                let num = extractTaskNumber(obj) ?? (i + 1)
                if let ans = obj["answer"] ?? obj["value"] ?? obj["ans"] {
                    entries.append((num, ans))
                }
            }
        } else if let dict = parsed as? [String: Any] {
            if let arr = (dict["answers"] as? [[String: Any]])
                ?? (dict["tasks"] as? [[String: Any]])
                ?? (dict["solutions"] as? [[String: Any]]) {
                for (i, obj) in arr.enumerated() {
                    let num = extractTaskNumber(obj) ?? (i + 1)
                    if let ans = obj["answer"] ?? obj["value"] ?? obj["ans"] {
                        entries.append((num, ans))
                    }
                }
            } else {
                for (k, v) in dict {
                    if let num = Int(k.trimmingCharacters(in: .whitespaces)) {
                        entries.append((num, v))
                    }
                }
                entries.sort { $0.0 < $1.0 }
            }
        }

        var result: [Int64: [String: Any]] = [:]
        var displays: [Int64: String] = [:]
        var warnings: [String] = []

        for (taskNum, rawVal) in entries {
            guard taskNum >= 1, taskNum <= tasks.count else {
                warnings.append("Задание \(taskNum): такого номера нет в тесте")
                continue
            }
            let task = tasks[taskNum - 1]
            let converted = convertTaskAnswer(taskNum: taskNum, task: task, raw: rawVal)
            if let built = converted.payload {
                result[task.id] = built
                displays[task.id] = String(describing: rawVal)
            } else {
                warnings.append(converted.error ?? "Задание \(taskNum): не удалось распознать ответ")
            }
        }

        if result.isEmpty && warnings.isEmpty {
            return CdzAiParseResult(
                answersByTaskId: [:],
                displayByTaskId: [:],
                totalInScript: 0,
                warnings: [],
                error: "В JSON не найдено ни одного ответа."
            )
        }
        return CdzAiParseResult(
            answersByTaskId: result,
            displayByTaskId: displays,
            totalInScript: entries.count,
            warnings: warnings,
            error: nil
        )
    }

    private static func convertTaskAnswer(
        taskNum: Int,
        task: CdzTaskItem,
        raw: Any
    ) -> (payload: [String: Any]?, error: String?) {
        switch task.type {
        case "answer/single":
            let picked: Any = (raw as? [Any])?.first ?? raw
            guard let opt = resolveOption(picked, in: task.options) else {
                return (nil, "Задание \(taskNum): вариант '\(picked)' не найден")
            }
            return (["@answer_type": task.type, "id": opt.id], nil)

        case "answer/multiple":
            let items = toItemList(raw)
            var ids: [String] = []
            for item in items {
                if let opt = resolveOption(item, in: task.options), !ids.contains(opt.id) {
                    ids.append(opt.id)
                }
            }
            guard !ids.isEmpty else {
                return (nil, "Задание \(taskNum): ни один вариант не распознан")
            }
            return (["@answer_type": task.type, "ids": ids], nil)

        case "answer/free":
            let text = String(describing: raw).trimmingCharacters(in: .whitespacesAndNewlines)
            guard !text.isEmpty else { return (nil, "Задание \(taskNum): пустой ответ") }
            return (["@answer_type": task.type, "string": text, "files": [Any]()], nil)

        case "answer/number":
            let s = String(describing: raw).replacingOccurrences(of: ",", with: ".").trimmingCharacters(in: .whitespacesAndNewlines)
            guard let num = Double(s) else {
                return (nil, "Задание \(taskNum): '\(s)' не число")
            }
            let val: Any = num.truncatingRemainder(dividingBy: 1) == 0 ? Int64(num) : num
            return (["@answer_type": task.type, "number": [val]], nil)

        case "answer/number/interval":
            let text = String(describing: raw).trimmingCharacters(in: .whitespacesAndNewlines)
            guard !text.isEmpty else { return (nil, "Задание \(taskNum): пустой интервал") }
            return (["@answer_type": task.type, "number": text], nil)

        case "answer/string":
            let text: String = {
                if let arr = raw as? [Any], let first = arr.first {
                    return String(describing: first).trimmingCharacters(in: .whitespacesAndNewlines)
                }
                return String(describing: raw).trimmingCharacters(in: .whitespacesAndNewlines)
            }()
            guard !text.isEmpty else { return (nil, "Задание \(taskNum): пустой ответ") }
            return (["@answer_type": task.type, "string": [text], "caseSensitive": false], nil)

        case "answer/string/multiple":
            let arr: [String] = (raw as? [Any])?.map { String(describing: $0).trimmingCharacters(in: .whitespacesAndNewlines) }.filter { !$0.isEmpty }
                ?? [String(describing: raw).trimmingCharacters(in: .whitespacesAndNewlines)].filter { !$0.isEmpty }
            guard !arr.isEmpty else { return (nil, "Задание \(taskNum): пустой ответ") }
            let answersArr: [[String: Any]] = arr.enumerated().map { idx, s in
                ["id": UUID().uuidString.lowercased(), "strings": [s], "num": idx, "group": 0]
            }
            return (["@answer_type": task.type, "answers": answersArr, "case_sensitive": false, "with_order": false], nil)

        case "answer/order":
            var resolved: [String] = []
            for item in toItemList(raw) {
                if let opt = resolveOption(item, in: task.options), !resolved.contains(opt.id) {
                    resolved.append(opt.id)
                }
            }
            guard !resolved.isEmpty else { return (nil, "Задание \(taskNum): порядок не распознан") }
            for opt in task.options where !resolved.contains(opt.id) {
                resolved.append(opt.id)
            }
            return (["@answer_type": task.type, "ids_order": resolved], nil)

        case "answer/match", "answer/match/timeline", "answer/match/rebus":
            let left = task.options.filter { $0.source }
            let right = task.options.filter { !$0.source }
            guard let dict = raw as? [String: Any] else {
                return (nil, "Задание \(taskNum): ожидается объект {\"a\": \"1\"}")
            }
            var pairs: [String: [String]] = [:]
            for (k, v) in dict {
                guard let lOpt = resolveOption(k, in: left),
                      let rOpt = resolveOption(v, in: right) else { continue }
                pairs[lOpt.id] = [rOpt.id]
            }
            guard !pairs.isEmpty else {
                return (nil, "Задание \(taskNum): не удалось сопоставить пары")
            }
            return (["@answer_type": task.type, "match": pairs], nil)

        case "answer/groups":
            let groups = task.options.filter { $0.isGroup }
            let items = task.options.filter { !$0.isGroup }
            guard let dict = raw as? [String: Any] else {
                return (nil, "Задание \(taskNum): ожидается объект {\"G1\": [\"a\"]}")
            }
            var groupEntries: [[String: Any]] = []
            for (gKey, gVal) in dict {
                let gOpt = resolveGroup(gKey, in: groups)
                guard let group = gOpt else { continue }
                var assigned: [String] = []
                for it in toItemList(gVal) {
                    if let opt = resolveOption(it, in: items), !assigned.contains(opt.id) {
                        assigned.append(opt.id)
                    }
                }
                if !assigned.isEmpty {
                    groupEntries.append(["group_id": group.id, "options_ids": assigned])
                }
            }
            guard !groupEntries.isEmpty else {
                return (nil, "Задание \(taskNum): группы не распознаны")
            }
            return (["@answer_type": task.type, "groups": groupEntries], nil)

        case let t where isInlineChoice(t):
            var selections: [[String: Any]] = []
            if let dict = raw as? [String: Any] {
                for (k, v) in dict {
                    let gap: CdzInlineGap? = {
                        if let i = Int(k.trimmingCharacters(in: .whitespaces)), i >= 1, i <= task.inlineGaps.count {
                            return task.inlineGaps[i - 1]
                        }
                        return task.inlineGaps.first { $0.positionId == k }
                    }()
                    guard let g = gap, let opt = resolveOption(v, in: g.options) else { continue }
                    selections.append(["text_id": g.textId, "position_id": g.positionId, "id": opt.id])
                }
            } else if let arr = raw as? [Any] {
                for (idx, g) in task.inlineGaps.enumerated() where idx < arr.count {
                    guard let opt = resolveOption(arr[idx], in: g.options) else { continue }
                    selections.append(["text_id": g.textId, "position_id": g.positionId, "id": opt.id])
                }
            }
            guard !selections.isEmpty else {
                return (nil, "Задание \(taskNum): пропуски не распознаны")
            }
            return (["@answer_type": task.type, "text_position_answer": selections], nil)

        case let t where isGapTextInput(t):
            var entries: [[String: Any]] = []
            if let dict = raw as? [String: Any] {
                for (k, v) in dict {
                    let gap: CdzGapInput? = {
                        if let i = Int(k.trimmingCharacters(in: .whitespaces)), i >= 1, i <= task.gapInputs.count {
                            return task.gapInputs[i - 1]
                        }
                        return task.gapInputs.first { $0.positionId == k }
                    }()
                    let txt = String(describing: v).trimmingCharacters(in: .whitespacesAndNewlines)
                    guard let g = gap, !txt.isEmpty else { continue }
                    entries.append(["text_id": g.textId, "position_id": g.positionId, "string": txt])
                }
            } else if let arr = raw as? [Any] {
                for (idx, g) in task.gapInputs.enumerated() where idx < arr.count {
                    let txt = String(describing: arr[idx]).trimmingCharacters(in: .whitespacesAndNewlines)
                    guard !txt.isEmpty else { continue }
                    entries.append(["text_id": g.textId, "position_id": g.positionId, "string": txt])
                }
            }
            guard !entries.isEmpty else {
                return (nil, "Задание \(taskNum): пропуски ввода пустые")
            }
            return (["@answer_type": task.type, "text_position_answer": entries], nil)

        default:
            let text = String(describing: raw).trimmingCharacters(in: .whitespacesAndNewlines)
            if !task.options.isEmpty, let opt = resolveOption(raw, in: task.options) {
                return (["@answer_type": task.type, "id": opt.id], nil)
            }
            if !text.isEmpty {
                return (["@answer_type": task.type, "string": text], nil)
            }
            return (nil, "Задание \(taskNum): тип '\(task.type)' пока не поддерживается")
        }
    }

    // MARK: - Парсинг заданий из ответа start-attempt

    static func parseTasks(from root: [String: Any]) -> (tasks: [CdzTaskItem], solvedIDs: Set<Int64>) {
        let rawTasks: [[String: Any]] = {
            if let t = root["tasks"] as? [[String: Any]] { return t }
            if let t = root["items"] as? [[String: Any]] { return t }
            if let v = root["variant"] as? [String: Any], let t = v["tasks"] as? [[String: Any]] { return t }
            if let g = root["groups"] as? [[String: Any]] {
                return g.flatMap { ($0["challenge_tasks"] as? [[String: Any]]) ?? ($0["tasks"] as? [[String: Any]]) ?? [] }
            }
            return []
        }()

        var result: [CdzTaskItem] = []
        var solvedIDs: Set<Int64> = []

        for (idx, dict) in rawTasks.enumerated() {
            let id = int64(from: dict["id"]) ?? Int64(idx + 1)
            let answerObj = dict["answer"] as? [String: Any]
            let type = (answerObj?["@answer_type"] as? String)
                ?? (dict["type"] as? String)
                ?? (dict["task_type"] as? String)
                ?? "answer/free"

            if let ua = dict["user_answer"] as? [String: Any], !ua.isEmpty {
                solvedIDs.insert(id)
            }

            let rawQ = (dict["question"] as? String)
                ?? (dict["text"] as? String)
                ?? extractText(from: dict["question_elements"])
                ?? "Задание \(idx + 1)"
            let qText = stripHTML(rawQ)

            var images: [String] = []
            collectImages(from: dict["question_elements"], into: &images)

            let rawOpts: [[String: Any]] = (answerObj?["options"] as? [[String: Any]])
                ?? (dict["options"] as? [[String: Any]])
                ?? (dict["answers"] as? [[String: Any]])
                ?? []

            let opts: [CdzOption] = rawOpts.enumerated().map { optIdx, optDict in
                let oid = (optDict["id"] as? String)
                    ?? (optDict["id"] as? NSNumber)?.stringValue
                    ?? "\(optIdx + 1)"
                let otext = stripHTML((optDict["text"] as? String) ?? (optDict["value"] as? String) ?? "")
                let desc = stripHTML((optDict["description"] as? String) ?? "")
                let img = absoluteURL((optDict["image_url"] as? String) ?? (optDict["url"] as? String) ?? "")
                if !img.isEmpty, !images.contains(img) { images.append(img) }
                let src = (optDict["source"] as? Bool) ?? (optDict["is_source"] as? Bool) ?? false
                let isGrp = (optDict["type"] as? String) == "group" || (optDict["is_group"] as? Bool) == true
                return CdzOption(id: oid, text: otext, imageURL: img, description: desc, source: src, isGroup: isGrp)
            }

            let inlineGaps = parseInlineGaps(from: answerObj)
            let gapInputs = parseGapInputs(from: answerObj)
            let orderGroups = parseOrderGroups(from: answerObj)

            result.append(
                CdzTaskItem(
                    id: id,
                    number: idx + 1,
                    type: type,
                    questionText: qText,
                    options: opts,
                    imageURLs: images,
                    inlineGaps: inlineGaps,
                    gapInputs: gapInputs,
                    orderGroups: orderGroups
                )
            )
        }
        return (result, solvedIDs)
    }

    // MARK: - HTTP-клиент с повтором при 401/403/500

    private static func executeWithRetry(
        method: String,
        urlString: String,
        referer: String,
        auth: inout CdzSessionAuth,
        bodyData: Data? = nil,
        contentType: String? = nil,
        fallbackToken: String,
        rawCookies: String
    ) async throws -> Data {
        do {
            return try await executeOnce(
                method: method,
                urlString: urlString,
                referer: referer,
                auth: &auth,
                bodyData: bodyData,
                contentType: contentType
            )
        } catch let CdzError.httpError(code, _) where code == 401 || code == 403 || code == 500 {
            if let renewed = await establishSession(
                referer: referer,
                fallbackToken: fallbackToken,
                rawCookies: CdzCookieJar.header(from: auth.cookies).ifEmpty(rawCookies)
            ) {
                auth = renewed
                return try await executeOnce(
                    method: method,
                    urlString: urlString,
                    referer: referer,
                    auth: &auth,
                    bodyData: bodyData,
                    contentType: contentType
                )
            }
            throw CdzError.unauthorized
        } catch CdzError.unauthorized {
            if let renewed = await establishSession(
                referer: referer,
                fallbackToken: fallbackToken,
                rawCookies: CdzCookieJar.header(from: auth.cookies).ifEmpty(rawCookies)
            ) {
                auth = renewed
                return try await executeOnce(
                    method: method,
                    urlString: urlString,
                    referer: referer,
                    auth: &auth,
                    bodyData: bodyData,
                    contentType: contentType
                )
            }
            throw CdzError.unauthorized
        }
    }

    private static func executeOnce(
        method: String,
        urlString: String,
        referer: String,
        auth: inout CdzSessionAuth,
        bodyData: Data? = nil,
        contentType: String? = nil
    ) async throws -> Data {
        guard let url = URL(string: urlString) else {
            throw CdzError.httpError(code: 0, message: "Некорректный URL")
        }
        var req = URLRequest(url: url)
        req.httpMethod = method
        req.timeoutInterval = 30
        req.setValue(userAgent, forHTTPHeaderField: "User-Agent")
        req.setValue("application/json;charset=UTF-8", forHTTPHeaderField: "Accept")
        req.setValue(baseURL, forHTTPHeaderField: "Origin")
        req.setValue(referer, forHTTPHeaderField: "Referer")
        req.setValue("testw", forHTTPHeaderField: "X-Mes-Subsystem")
        if !auth.userId.isEmpty { req.setValue(auth.userId, forHTTPHeaderField: "User-Id") }
        if !auth.profileId.isEmpty { req.setValue(auth.profileId, forHTTPHeaderField: "Profile-Id") }
        req.setValue(auth.profileJSON, forHTTPHeaderField: "Profile")
        if !auth.token.isEmpty {
            req.setValue("Bearer \(auth.token)", forHTTPHeaderField: "Authorization")
        }
        if !auth.cookies.isEmpty {
            req.setValue(CdzCookieJar.header(from: auth.cookies), forHTTPHeaderField: "Cookie")
        }
        if let contentType { req.setValue(contentType, forHTTPHeaderField: "Content-Type") }
        if let bodyData { req.httpBody = bodyData }

        let (data, response) = try await URLSession.shared.data(for: req)
        if let http = response as? HTTPURLResponse {
            CdzCookieJar.storeSetCookies(from: http, into: &auth.cookies)
            persistCookies(auth.cookies)
            let status = http.statusCode
            if status == 401 || status == 403 {
                throw CdzError.unauthorized
            }
            guard (200...299).contains(status) else {
                let txt = String(data: data, encoding: .utf8)?.prefix(180) ?? ""
                throw CdzError.httpError(code: status, message: String(txt))
            }
        }
        return data
    }

    // MARK: - Вспомогательные функции

    private static func isInlineChoice(_ type: String) -> Bool {
        type.contains("inline") || type.contains("gap/choice") || type.contains("gap/select") || type.contains("gap/drag")
    }

    private static func isGapTextInput(_ type: String) -> Bool {
        type.contains("gap/text") || type.contains("text/input")
    }

    private static func shortTypeHint(_ type: String) -> String {
        let clean = type.replacingOccurrences(of: "answer/", with: "")
        return clean.isEmpty ? "free" : clean
    }

    private static func indexToLetter(_ idx: Int) -> String {
        let letters = Array("abcdefghijklmnopqrstuvwxyz")
        guard idx >= 0, idx < letters.count else { return "\(idx + 1)" }
        return String(letters[idx])
    }

    private static func resolveOption(_ raw: Any, in options: [CdzOption]) -> CdzOption? {
        let s = String(describing: raw).trimmingCharacters(in: .whitespacesAndNewlines)
        guard !s.isEmpty else { return nil }
        let low = s.lowercased()
        if let exact = options.first(where: { $0.id == s }) { return exact }
        let eng = Array("abcdefghijklmnopqrstuvwxyz")
        let rus = Array("абвгдеёжзийклмнопрстуфхцчшщъыьэюя")
        if low.count == 1, let ch = low.first {
            if let i = eng.firstIndex(of: ch), i < options.count { return options[i] }
            if let i = rus.firstIndex(of: ch), i < options.count { return options[i] }
        }
        if let num = Int(low), num >= 1, num <= options.count { return options[num - 1] }
        return options.first { $0.displayText.lowercased() == low }
            ?? options.first { $0.displayText.lowercased().contains(low) && low.count >= 2 }
    }

    private static func resolveGroup(_ key: String, in groups: [CdzOption]) -> CdzOption? {
        let k = key.trimmingCharacters(in: .whitespacesAndNewlines)
        if let exact = groups.first(where: { $0.id == k }) { return exact }
        let stripped = k.uppercased().replacingOccurrences(of: "G", with: "")
        if let i = Int(stripped), i >= 1, i <= groups.count { return groups[i - 1] }
        return groups.first { $0.displayText.lowercased() == k.lowercased() }
    }

    private static func toItemList(_ raw: Any) -> [Any] {
        if let arr = raw as? [Any] { return arr }
        if let dict = raw as? [String: Any] {
            return dict.compactMap { k, v in
                if let b = v as? Bool, b { return k }
                if let s = v as? String, s.lowercased() == "true" { return k }
                return nil
            }
        }
        let s = String(describing: raw).trimmingCharacters(in: .whitespacesAndNewlines)
        if s.isEmpty { return [] }
        if s.contains(";") || s.contains("\n") {
            return s.components(separatedBy: CharacterSet(charactersIn: ";\n")).map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
        }
        if s.contains(",") {
            return s.components(separatedBy: ",").map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
        }
        return [s]
    }

    private static func extractTaskNumber(_ obj: [String: Any]) -> Int? {
        for key in ["task", "number", "num", "index"] {
            if let i = obj[key] as? Int { return i }
            if let s = obj[key] as? String, let i = Int(s.trimmingCharacters(in: .whitespaces)) { return i }
        }
        return nil
    }

    private static func parseInlineGaps(from answerObj: [String: Any]?) -> [CdzInlineGap] {
        guard let arr = answerObj?["text_position"] as? [[String: Any]] else { return [] }
        var out: [CdzInlineGap] = []
        for item in arr {
            let textId = (item["text_id"] as? String) ?? ""
            let posId = (item["position_id"] as? String) ?? ""
            let rawOpts = (item["options"] as? [[String: Any]]) ?? []
            let opts = rawOpts.enumerated().map { idx, o in
                CdzOption(
                    id: (o["id"] as? String) ?? "\(idx + 1)",
                    text: stripHTML((o["text"] as? String) ?? (o["value"] as? String) ?? "")
                )
            }
            if !opts.isEmpty { out.append(CdzInlineGap(textId: textId, positionId: posId, options: opts)) }
        }
        return out
    }

    private static func parseGapInputs(from answerObj: [String: Any]?) -> [CdzGapInput] {
        guard let arr = answerObj?["text_position"] as? [[String: Any]] else { return [] }
        return arr.map {
            CdzGapInput(textId: ($0["text_id"] as? String) ?? "", positionId: ($0["position_id"] as? String) ?? "")
        }
    }

    private static func parseOrderGroups(from answerObj: [String: Any]?) -> [CdzOrderGroup] {
        guard let arr = answerObj?["groups"] as? [[String: Any]] else { return [] }
        return arr.compactMap { g in
            let gid = (g["id"] as? String) ?? (g["group_id"] as? String) ?? ""
            let rawOpts = (g["options"] as? [[String: Any]]) ?? []
            let opts = rawOpts.enumerated().map { idx, o in
                CdzOption(
                    id: (o["id"] as? String) ?? "\(idx + 1)",
                    text: stripHTML((o["text"] as? String) ?? (o["value"] as? String) ?? "")
                )
            }
            return opts.isEmpty ? nil : CdzOrderGroup(groupId: gid, options: opts)
        }
    }

    private static func collectImages(from raw: Any?, into out: inout [String]) {
        if let arr = raw as? [Any] {
            for item in arr { collectImages(from: item, into: &out) }
        } else if let dict = raw as? [String: Any] {
            for key in ["image_url", "src", "url"] {
                if let val = dict[key] as? String {
                    let abs = absoluteURL(val)
                    if (abs.contains(".png") || abs.contains(".jpg") || abs.contains(".jpeg") || abs.contains(".svg") || abs.contains(".webp") || abs.contains("/image") || abs.contains("/media")),
                       !out.contains(abs) {
                        out.append(abs)
                    }
                }
            }
            if let content = dict["content"] { collectImages(from: content, into: &out) }
        }
    }

    private static func absoluteURL(_ raw: String) -> String {
        let t = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        if t.isEmpty { return "" }
        if t.hasPrefix("http://") || t.hasPrefix("https://") { return t }
        if t.hasPrefix("/") { return "\(baseURL)\(t)" }
        return "\(baseURL)/\(t)"
    }

    private static func metaRefreshURL(in html: String) -> String? {
        let patterns = [
            #"<meta[^>]+http-equiv\s*=\s*["']?refresh["']?[^>]*content\s*=\s*["']([^"']+)["']"#,
            #"<meta[^>]+content\s*=\s*["']([^"']+)["'][^>]*http-equiv\s*=\s*["']?refresh["']?"#
        ]
        for p in patterns {
            if let r = try? NSRegularExpression(pattern: p, options: .caseInsensitive),
               let m = r.firstMatch(in: html, range: NSRange(html.startIndex..., in: html)),
               let rg = Range(m.range(at: 1), in: html) {
                let content = String(html[rg])
                if let ur = try? NSRegularExpression(pattern: #"url\s*=\s*(.+)$"#, options: .caseInsensitive),
                   let um = ur.firstMatch(in: content, range: NSRange(content.startIndex..., in: content)),
                   let urg = Range(um.range(at: 1), in: content) {
                    return String(content[urg])
                        .trimmingCharacters(in: .whitespacesAndNewlines)
                        .replacingOccurrences(of: "&amp;", with: "&")
                }
            }
        }
        return nil
    }

    private static func resolveRelativeURL(base: String, location: String) -> String {
        if location.hasPrefix("http://") || location.hasPrefix("https://") { return location }
        guard let comps = URLComponents(string: base),
              let scheme = comps.scheme,
              let host = comps.host else { return location }
        let origin = "\(scheme)://\(host)"
        if location.hasPrefix("/") { return "\(origin)\(location)" }
        let dir = (comps.path as NSString).deletingLastPathComponent
        return "\(origin)\(dir)/\(location)"
    }

    private static func jwtClaims(from token: String) -> [String: Any] {
        let parts = token.split(separator: ".")
        guard parts.count == 3 else { return [:] }
        var b64 = String(parts[1]).replacingOccurrences(of: "-", with: "+").replacingOccurrences(of: "_", with: "/")
        while b64.count % 4 != 0 { b64 += "=" }
        guard let data = Data(base64Encoded: b64),
              let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else { return [:] }
        return obj
    }

    private static func looksLikeJWT(_ s: String) -> Bool {
        s.filter { $0 == "." }.count == 2 && s.count > 40
    }

    private static func jsonString(_ raw: Any?) -> String {
        if let s = raw as? String { return s.trimmingCharacters(in: .whitespacesAndNewlines) }
        if let n = raw as? NSNumber { return n.stringValue }
        return ""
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

private extension String {
    func ifEmpty(_ fallback: String) -> String {
        isEmpty ? fallback : self
    }
}

// MARK: - Экран решения ЦДЗ (шторка в стиле Nothing OS)

struct CdzSolverSheetView: View {
    @EnvironmentObject private var store: AppStore
    @Environment(\.dismiss) private var dismiss

    @State private var challengeInput: String = ""
    @State private var subject: String = SampleData.subjects[0]
    @State private var session: CdzAttemptSession? = nil
    @State private var onlyUnsolved: Bool = false
    @State private var useDelay: Bool = true
    @State private var scriptText: String = ""
    @State private var isLoading: Bool = false
    @State private var isSolvingAI: Bool = false
    @State private var isSending: Bool = false
    @State private var isCompleting: Bool = false
    @State private var showCompleteConfirm: Bool = false
    @State private var statusText: String = "Вставь ссылку или ID теста ЦДЗ"
    @State private var errorText: String? = nil
    @State private var modelUsed: String? = nil
    @State private var report: CdzBatchSendReport? = nil

    private var totalImagesCount: Int {
        session?.tasks.reduce(0) { $0 + $1.imageURLs.count } ?? 0
    }

    private var unsolvedCount: Int {
        guard let s = session else { return 0 }
        return s.tasks.filter { !s.solvedTaskIDs.contains($0.id) }.count
    }

    var body: some View {
        NavigationStack {
            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: 14) {
                    inputSection
                    if let errorText {
                        Text(errorText)
                            .font(.system(size: 12))
                            .foregroundStyle(Color(hex: 0xEF4444))
                    } else {
                        Text(statusText)
                            .font(.system(size: 12))
                            .foregroundStyle(DesignTokens.textMuted)
                    }

                    if let s = session {
                        loadedChallengeSection(s)
                        jsonScriptSection(s)
                    }

                    if let report {
                        reportSection(report)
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
            .alert("Завершить попытку?", isPresented: $showCompleteConfirm) {
                Button("Отмена", role: .cancel) {}
                Button("Завершить", role: .destructive) {
                    Task { await runCompleteAttempt() }
                }
            } message: {
                Text("После завершения МЭШ зафиксирует отправленные ответы и закроет попытку.")
            }
        }
        .preferredColorScheme(.dark)
    }

    private var inputSection: some View {
        VStack(alignment: .leading, spacing: 10) {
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

            Button {
                Task { await loadChallenge() }
            } label: {
                HStack(spacing: 8) {
                    if isLoading {
                        ProgressView().tint(store.theme.accent.onColor)
                    }
                    Text(isLoading ? "Загружаю ЦДЗ..." : (session == nil ? "Загрузить ЦДЗ" : "Обновить задания"))
                        .font(.system(size: 14, weight: .bold))
                }
                .foregroundStyle(store.theme.accent.onColor)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 12)
                .background(store.theme.accent.color)
                .clipShape(Capsule())
            }
            .buttonStyle(.plain)
            .disabled(isLoading || isSending || isCompleting)
        }
    }

    private func loadedChallengeSection(_ s: CdzAttemptSession) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text(s.title)
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundStyle(.white)
                        .lineLimit(2)
                    Text("ЗАДАНИЙ: \(s.tasks.count) · НЕРЕШЁННЫХ: \(unsolvedCount)\(totalImagesCount > 0 ? " · ФОТО: \(totalImagesCount)" : "")")
                        .font(.system(size: 10, weight: .semibold, design: .monospaced))
                        .foregroundStyle(DesignTokens.textMuted)
                }
                Spacer()
            }

            if !s.solvedTaskIDs.isEmpty {
                Toggle(isOn: $onlyUnsolved) {
                    Text("Только нерешённые")
                        .font(.system(size: 12, weight: .medium))
                        .foregroundStyle(.white)
                }
                .tint(store.theme.accent.color)
            }

            HStack(spacing: 8) {
                Button {
                    copyJsonPrompt(for: s)
                } label: {
                    HStack(spacing: 6) {
                        Image(systemName: "doc.on.doc")
                            .font(.system(size: 12, weight: .semibold))
                        Text("JSON-промпт")
                            .font(.system(size: 12, weight: .bold))
                    }
                    .foregroundStyle(store.theme.accent.onColor)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 10)
                    .background(store.theme.accent.color)
                    .clipShape(Capsule())
                }
                .buttonStyle(.plain)

                Button {
                    Task { await runBuiltinAI(for: s) }
                } label: {
                    HStack(spacing: 6) {
                        if isSolvingAI {
                            ProgressView().tint(.white).scaleEffect(0.8)
                        } else {
                            Image(systemName: "sparkles")
                                .font(.system(size: 12, weight: .semibold))
                        }
                        Text(isSolvingAI ? "Думаю..." : "Решить ИИ")
                            .font(.system(size: 12, weight: .bold))
                    }
                    .foregroundStyle(.white)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 10)
                    .background(Color.white.opacity(0.12))
                    .clipShape(Capsule())
                }
                .buttonStyle(.plain)
                .disabled(isSolvingAI || isSending)
            }

            if let m = modelUsed {
                Text("Модель: \(m)")
                    .font(.system(size: 10, design: .monospaced))
                    .foregroundStyle(DesignTokens.textMuted)
            }
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .oledCard(theme: store.theme, radius: 14)
    }

    private func jsonScriptSection(_ s: CdzAttemptSession) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("ОТВЕТ JSON ОТ ИИ")
                    .font(.system(size: 10, weight: .bold, design: .monospaced))
                    .foregroundStyle(store.theme.accent.color)
                Spacer()
                Button("Из буфера") {
                    if let str = UIPasteboard.general.string {
                        scriptText = str
                        errorText = nil
                        statusText = "JSON вставлен из буфера."
                    }
                }
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(store.theme.accent.color)

                if !scriptText.isEmpty {
                    Button("Очистить") {
                        scriptText = ""
                        report = nil
                    }
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(DesignTokens.textMuted)
                }
            }

            ZStack(alignment: .topLeading) {
                if scriptText.isEmpty {
                    Text("{\"answers\": [{\"task\": 1, \"answer\": \"a\"}]}")
                        .font(.system(size: 12, design: .monospaced))
                        .foregroundStyle(DesignTokens.textMuted.opacity(0.6))
                        .padding(10)
                }
                TextEditor(text: $scriptText)
                    .font(.system(size: 12, design: .monospaced))
                    .foregroundStyle(.white)
                    .scrollContentBackground(.hidden)
                    .frame(minHeight: 130, maxHeight: 220)
                    .padding(4)
            }
            .background(Color.white.opacity(0.06))
            .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))

            Toggle(isOn: $useDelay) {
                Text("Задержка между ответами (2 сек)")
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(.white)
            }
            .tint(store.theme.accent.color)

            HStack(spacing: 8) {
                Button {
                    Task { await applyScriptAndSend() }
                } label: {
                    HStack(spacing: 6) {
                        if isSending {
                            ProgressView().tint(store.theme.accent.onColor).scaleEffect(0.85)
                        }
                        Text(isSending ? "Отправляю..." : "Заполнить в МЭШ")
                            .font(.system(size: 13, weight: .bold))
                    }
                    .foregroundStyle(store.theme.accent.onColor)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 11)
                    .background(store.theme.accent.color)
                    .clipShape(Capsule())
                }
                .buttonStyle(.plain)
                .disabled(isSending || isCompleting || scriptText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)

                Button {
                    showCompleteConfirm = true
                } label: {
                    HStack(spacing: 4) {
                        if isCompleting {
                            ProgressView().tint(.white).scaleEffect(0.8)
                        }
                        Text("Завершить")
                            .font(.system(size: 12, weight: .bold))
                    }
                    .foregroundStyle(.white)
                    .padding(.horizontal, 14)
                    .padding(.vertical, 11)
                    .background(Color(hex: 0xEF4444).opacity(0.85))
                    .clipShape(Capsule())
                }
                .buttonStyle(.plain)
                .disabled(isSending || isCompleting)
            }
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .oledCard(theme: store.theme, radius: 14)
    }

    private func reportSection(_ rep: CdzBatchSendReport) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("ОТЧЁТ: \(rep.sent) ОТПРАВЛЕНО · \(rep.failed) ОШИБОК")
                .font(.system(size: 10, weight: .bold, design: .monospaced))
                .foregroundStyle(rep.failed == 0 ? store.theme.accent.color : Color(hex: 0xF59E0B))

            ForEach(rep.warnings, id: \.self) { warn in
                Text("• \(warn)")
                    .font(.system(size: 11))
                    .foregroundStyle(Color(hex: 0xF59E0B))
            }

            ForEach(rep.results) { item in
                HStack(alignment: .top, spacing: 8) {
                    Image(systemName: item.ok ? "checkmark.circle.fill" : "exclamationmark.triangle.fill")
                        .font(.system(size: 12))
                        .foregroundStyle(item.ok ? store.theme.accent.color : Color(hex: 0xEF4444))
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Задание \(item.taskNumber)")
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundStyle(.white)
                        Text(item.message)
                            .font(.system(size: 11))
                            .foregroundStyle(DesignTokens.textMuted)
                    }
                    Spacer()
                }
            }
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .oledCard(theme: store.theme, radius: 14)
    }

    // MARK: - Действия

    @MainActor
    private func loadChallenge() async {
        guard !isLoading else { return }
        guard CdzService.extractChallengeID(from: challengeInput) != nil else {
            errorText = CdzError.invalidChallengeURL.localizedDescription
            return
        }

        isLoading = true
        errorText = nil
        report = nil
        statusText = "Открываю сессию uchebnik.mos.ru и загружаю задания..."
        defer { isLoading = false }

        do {
            let loaded = try await CdzService.startAttempt(
                rawInput: challengeInput,
                fallbackToken: store.meshToken(),
                rawCookies: store.meshCookies()
            )
            session = loaded
            statusText = "Загружено заданий: \(loaded.tasks.count). Скопируй JSON-промпт или реши через ИИ."
        } catch {
            errorText = error.localizedDescription
        }
    }

    private func copyJsonPrompt(for s: CdzAttemptSession) {
        let context = s.tasks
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

        let prompt = CdzService.buildJsonPrompt(
            title: s.title,
            tasks: s.tasks,
            onlyUnsolved: onlyUnsolved,
            solvedIDs: s.solvedTaskIDs,
            textbookContext: context
        )
        UIPasteboard.general.string = prompt
        errorText = nil
        statusText = "JSON-промпт скопирован! Кидай в любой ИИ и вставь ответ ниже."
        store.showToast("JSON-промпт скопирован")
    }

    @MainActor
    private func runBuiltinAI(for s: CdzAttemptSession) async {
        guard !isSolvingAI else { return }
        isSolvingAI = true
        errorText = nil
        statusText = "Решаю задания через встроенный ИИ..."
        defer { isSolvingAI = false }

        do {
            let context = s.tasks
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
                title: s.title,
                tasks: s.tasks,
                onlyUnsolved: onlyUnsolved,
                solvedIDs: s.solvedTaskIDs,
                subject: subject,
                textbookContext: context,
                config: store.aiConfig
            )
            scriptText = res.rawJSON
            modelUsed = res.modelUsed
            statusText = "Ответ ИИ готов — проверь и нажми «Заполнить в МЭШ»."
        } catch {
            errorText = error.localizedDescription
        }
    }

    @MainActor
    private func applyScriptAndSend() async {
        guard var active = session, !isSending else { return }
        let parsed = CdzService.parseAiScriptResponse(rawScript: scriptText, tasks: active.tasks)
        if let err = parsed.error {
            errorText = err
            return
        }

        isSending = true
        errorText = nil
        report = nil
        defer { isSending = false }

        var results: [CdzTaskSendResult] = []
        var sentCount = 0
        var failCount = 0
        let fallbackToken = store.meshToken()
        let rawCookies = store.meshCookies()

        let orderedTasks = active.tasks.filter { parsed.answersByTaskId[$0.id] != nil }
        for (idx, task) in orderedTasks.enumerated() {
            guard let ansDict = parsed.answersByTaskId[task.id] else { continue }
            statusText = "Отправляю задание \(task.number) (\(idx + 1)/\(orderedTasks.count))..."
            do {
                _ = try await CdzService.sendAnswer(
                    taskID: task.id,
                    attemptID: active.attemptID,
                    answerDict: ansDict,
                    pageURL: active.pageURL,
                    auth: &active.auth,
                    fallbackToken: fallbackToken,
                    rawCookies: rawCookies
                )
                sentCount += 1
                let preview = parsed.displayByTaskId[task.id] ?? "ok"
                results.append(CdzTaskSendResult(id: task.id, taskNumber: task.number, ok: true, message: "Сохранено: \(preview)"))
            } catch {
                failCount += 1
                results.append(CdzTaskSendResult(id: task.id, taskNumber: task.number, ok: false, message: error.localizedDescription))
            }

            if useDelay && idx < orderedTasks.count - 1 {
                try? await Task.sleep(nanoseconds: 2_000_000_000)
            }
        }

        session = active
        report = CdzBatchSendReport(
            sent: sentCount,
            failed: failCount,
            totalInScript: parsed.totalInScript,
            warnings: parsed.warnings,
            results: results
        )
        statusText = failCount == 0
            ? "Все ответы (\(sentCount)) отправлены в МЭШ!"
            : "Отправлено: \(sentCount), ошибок: \(failCount)."
    }

    @MainActor
    private func runCompleteAttempt() async {
        guard var active = session, !isCompleting else { return }
        isCompleting = true
        errorText = nil
        statusText = "Завершаю попытку #\(active.challengeID)..."
        defer { isCompleting = false }

        do {
            _ = try await CdzService.completeAttempt(
                challengeID: active.challengeID,
                pageURL: active.pageURL,
                auth: &active.auth,
                fallbackToken: store.meshToken(),
                rawCookies: store.meshCookies()
            )
            session = active
            statusText = "Попытка ЦДЗ завершена ✓"
            store.showToast("Попытка ЦДЗ завершена")
        } catch {
            errorText = error.localizedDescription
        }
    }
}