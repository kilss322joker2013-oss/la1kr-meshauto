import Security
import CryptoKit
import Foundation
import SwiftUI
import WebKit

// MARK: - Ошибки МЭШ

enum MeshSyncError: LocalizedError {
    case missingSession
    case unauthorized
    case oauthFailed(String)
    case missingStudentID
    case httpError(code: Int, message: String)

    var errorDescription: String? {
        switch self {
        case .missingSession:
            return "Нет активной сессии МЭШ. Войди через login.mos.ru."
        case .unauthorized:
            return "Сессия МЭШ истекла. Перезайди в МЭШ."
        case .oauthFailed(let msg):
            return msg
        case .missingStudentID:
            return "Не удалось определить ID ученика из профиля МЭШ."
        case .httpError(let code, let msg):
            return "МЭШ HTTP \(code): \(msg)"
        }
    }
}

// MARK: - Снимок данных МЭШ

struct MeshSnapshot {
    let token: String
    let cookies: String
    let homework: [HomeworkItem]
    let lessons: [LessonItem]
    let grades: [GradeItem]

    init(
        token: String,
        cookies: String = "",
        homework: [HomeworkItem],
        lessons: [LessonItem],
        grades: [GradeItem]
    ) {
        self.token = token
        self.cookies = cookies
        self.homework = homework
        self.lessons = lessons
        self.grades = grades
    }
}

// MARK: - Встроенный OAuth-вход (login.mos.ru → dnevnik-mes://oauth2redirect)

struct MeshLoginWebView: UIViewRepresentable {
    var extractTrigger: Int = 0
    let onSnapshot: (MeshSnapshot) -> Void
    let onError: (String) -> Void
    var onStatus: ((String) -> Void)? = nil

    func makeCoordinator() -> Coordinator {
        Coordinator(
            onSnapshot: onSnapshot,
            onError: onError,
            onStatus: onStatus
        )
    }

    func makeUIView(context: Context) -> WKWebView {
        let cfg = WKWebViewConfiguration()
        cfg.websiteDataStore = .default()

        let webView = WKWebView(frame: .zero, configuration: cfg)
        webView.navigationDelegate = context.coordinator
        webView.customUserAgent =
            "Mozilla/5.0 (iPhone; CPU iPhone OS 17_0 like Mac OS X) "
            + "AppleWebKit/605.1.15 (KHTML, like Gecko) Version/17.0 Mobile/15E148 Safari/604.1"

        context.coordinator.startOAuth(in: webView)
        return webView
    }

    func updateUIView(_ uiView: WKWebView, context: Context) {
        if context.coordinator.lastTrigger != extractTrigger {
            context.coordinator.lastTrigger = extractTrigger
            context.coordinator.manualSyncOrReload(in: uiView)
        }
    }

    final class Coordinator: NSObject, WKNavigationDelegate {
        private let onSnapshot: (MeshSnapshot) -> Void
        private let onError: (String) -> Void
        private let onStatus: ((String) -> Void)?

        private var codeVerifier: String = ""
        private var expectedState: String = ""
        private var isExchanging = false
        var lastTrigger: Int = 0

        init(
            onSnapshot: @escaping (MeshSnapshot) -> Void,
            onError: @escaping (String) -> Void,
            onStatus: ((String) -> Void)?
        ) {
            self.onSnapshot = onSnapshot
            self.onError = onError
            self.onStatus = onStatus
        }

        func startOAuth(in webView: WKWebView) {
            onStatus?("Подготовка входа mos.ru...")
            Task { @MainActor in
                do {
                    let (url, verifier, state) = try await MeshOAuth.buildAuthURL()
                    self.codeVerifier = verifier
                    self.expectedState = state
                    self.onStatus?("Войди через mos.ru — токен сохранится сам")
                    webView.load(URLRequest(url: url))
                } catch {
                    self.onError(error.localizedDescription)
                }
            }
        }

        func manualSyncOrReload(in webView: WKWebView) {
            let storedToken = KeychainHelper.load(for: MeshService.meshTokenAccount)
            if !storedToken.isEmpty {
                onStatus?("Загружаю ДЗ, уроки и оценки из МЭШ...")
                Task { @MainActor in
                    do {
                        let snap = try await MeshService.syncFromAPI(
                            token: storedToken,
                            cookies: KeychainHelper.load(for: MeshService.meshCookiesAccount)
                        )
                        self.onSnapshot(snap)
                    } catch {
                        self.onError(error.localizedDescription)
                    }
                }
            } else {
                startOAuth(in: webView)
            }
        }

        func webView(
            _ webView: WKWebView,
            decidePolicyFor navigationAction: WKNavigationAction,
            decisionHandler: @escaping (WKNavigationActionPolicy) -> Void
        ) {
            guard let url = navigationAction.request.url else {
                decisionHandler(.allow)
                return
            }

            let scheme = (url.scheme ?? "").lowercased()
            if scheme == "dnevnik-mes" || scheme == "diary-po" {
                decisionHandler(.cancel)
                handleRedirect(url: url, from: webView)
                return
            }

            decisionHandler(.allow)
        }

        func webView(
            _ webView: WKWebView,
            didFailProvisionalNavigation navigation: WKNavigation!,
            withError error: Error
        ) {
            let ns = error as NSError
            // Игнорируем отмену навигации при перехвате custom scheme
            if ns.domain == NSURLErrorDomain && ns.code == NSURLErrorCancelled { return }
            if ns.domain == "WebKitErrorDomain" && ns.code == 102 { return }
            onError("Ошибка загрузки: \(error.localizedDescription)")
        }

        private func handleRedirect(url: URL, from webView: WKWebView) {
            guard !isExchanging else { return }
            isExchanging = true
            onStatus?("Обмениваю код на токен МЭШ...")

            let verifier = codeVerifier
            let state = expectedState

            Task { @MainActor in
                defer { self.isExchanging = false }
                do {
                    let cookies = await webView.configuration.websiteDataStore
                        .httpCookieStore.allCookies()
                    let cookieHeader = cookies
                        .filter { $0.domain.contains("mos.ru") }
                        .map { "\($0.name)=\($0.value)" }
                        .joined(separator: "; ")
                    if !cookieHeader.isEmpty {
                        KeychainHelper.save(cookieHeader, for: MeshService.meshCookiesAccount)
                    }

                    let token = try await MeshOAuth.exchangeRedirect(
                        url: url,
                        codeVerifier: verifier,
                        expectedState: state
                    )

                    self.onStatus?("Загружаю ДЗ, расписание и оценки...")
                    do {
                        let snapshot = try await MeshService.syncFromAPI(
                            token: token,
                            cookies: cookieHeader
                        )
                        self.onSnapshot(snapshot)
                    } catch {
                        KeychainHelper.save(token, for: MeshService.meshTokenAccount)
                        self.onError("Вход выполнен, но данные не загрузились: \(error.localizedDescription)")
                    }
                } catch {
                    self.onError(error.localizedDescription)
                }
            }
        }
    }
}

// MARK: - OAuth и обновление токенов (mos.ru + МЭШ v3)

enum MeshOAuth {
    static let redirectURI = "dnevnik-mes://oauth2redirect"
    static let authEndpoint = "https://login.mos.ru/sps/oauth/ae"
    static let tokenEndpoint = "https://login.mos.ru/sps/oauth/te"
    static let registerEndpoint = "https://login.mos.ru/sps/oauth/register"
    static let meshAuthEndpoint = "https://school.mos.ru/v3/auth/sudir/auth"
    static let meshRefreshEndpoint = "https://school.mos.ru/v3/token/refresh"
    static let scopes = "birthday+contacts+openid+profile+snils+blitz_change_password+blitz_user_rights+blitz_qr_auth"

    private static let initialAccessToken =
        "ZPw1bweVJlJAGrRzXRTjPpToF53DOWCr2c5hGSUJQZvuE9MtLEOuQXGSFAAmiT5NlAYyzTwUaWbsaXLg7s0Pvg"

    private static let softwareStatement =
        "eyJraWQiOiJkZWZhdWx0IiwidHlwIjoiSldUIiwiYmxpdHo6a2luZCI6IlNPRlRfU1RNIiwiYWxnIjoiUlMyNTYifQ.eyJncmFudF90eXBlcyI6WyJhdXRob3JpemF0aW9uX2NvZGUiLCJjbGllbnRfY3JlZGVudGlhbHMiLCJyZWZyZXNoX3Rva2VuIiwidXJuOmlldGY6cGFyYW1zOm9hdXRoOmdyYW50LXR5cGU6dG9rZW4tZXhjaGFuZ2UiXSwic2NvcGUiOiJiaXJ0aGRheSBibGl0el9jaGFuZ2VfcGFzc3dvcmQgYmxpdHpfcXJfYXV0aCBibGl0el91c2VyX3JpZ2h0cyBjb250YWN0cyBvcGVuaWQgcHJvZmlsZSBzbmlscyIsImp0aSI6ImZmZjkwZWQ1LTZiZGQtNDU3OC1hYTMyLTc3YzQ0NTIwY2YzNSIsInNvZnR3YXJlX2lkIjoiZG5ldm5pay1tZXMiLCJzb2Z0d2FyZV92ZXJzaW9uIjoiMyIsInJlc3BvbnNlX3R5cGVzIjpbImNvZGUiXSwiaWF0IjoxNzg1OTI1NTMwLCJpc3MiOiJodHRwczovL2xvZ2luLm1vcy5ydSIsInJlZGlyZWN0X3VyaXMiOlsiZG5ldm5pay1tZXM6LyJdLCJhdWQiOlsiZG5ldm5pay1tZXMiXX0.MdwxLwmvFsGHAYYrq7EVR-uiMy7w3-cVc4UXCi2dU1uQjSFucgvVju4hl_EXlFHKbj6WHn_RRIM9RTku2h7FXhr0SmEv1Dm47oDb3CPhtcipSjPdQ0xKLU1dymM_HTsAYHGtlwIFdUmsPnFE2BOHjQ6HOr6lzLJ0mk7WxRkZDqkYehxhhT2ZV3b9SplggJBP92UId6X1Ad2QpRLATiPEKqViRbd1coEpdD907jYOE0lMwJ8f2S5C2mAsUKdTZrqHR7rnPvm5LTlIN0yBd3d92jkUYmgHBSMwki8YQb7gb736iZv1XZf6eN2CQP1jNDsuQeggUaMx_jws1D7t1qRSJg"

    private static let clientIDAccount = "mesh_oauth_client_id"
    private static let clientSecretAccount = "mesh_oauth_client_secret"
    private static let clientRegAtKey = "mesh_oauth_client_reg_at"
    private static let meshRefreshAccount = "mesh_refresh_token"
    private static let mosRefreshAccount = "mos_refresh_token"

    private static let clientTTL: TimeInterval = 3600

    static func buildAuthURL() async throws -> (URL, String, String) {
        let (clientID, _) = try await getOrRegisterClient(forceRefresh: false)
        let verifier = generateCodeVerifier()
        let challenge = generateCodeChallenge(from: verifier)
        let state = UUID().uuidString

        let raw = "\(authEndpoint)"
            + "?scope=\(scopes)"
            + "&access_type=offline"
            + "&response_type=code"
            + "&state=\(percentEncode(state))"
            + "&client_id=\(percentEncode(clientID))"
            + "&redirect_uri=\(percentEncode(redirectURI))"
            + "&prompt=login"
            + "&code_challenge=\(percentEncode(challenge))"
            + "&code_challenge_method=S256"

        guard let url = URL(string: raw) else {
            throw MeshSyncError.oauthFailed("Не удалось собрать URL авторизации mos.ru.")
        }
        return (url, verifier, state)
    }

    static func exchangeRedirect(
        url: URL,
        codeVerifier: String,
        expectedState: String
    ) async throws -> String {
        let comps = URLComponents(url: url, resolvingAgainstBaseURL: false)
        let items = comps?.queryItems ?? []

        if let err = items.first(where: { $0.name == "error" })?.value {
            throw MeshSyncError.oauthFailed("mos.ru отклонил вход: \(err)")
        }
        guard let code = items.first(where: { $0.name == "code" })?.value,
              !code.isEmpty else {
            throw MeshSyncError.oauthFailed("В ответе mos.ru отсутствует код авторизации.")
        }
        if !expectedState.isEmpty,
           let returnedState = items.first(where: { $0.name == "state" })?.value,
           returnedState != expectedState {
            throw MeshSyncError.oauthFailed("Не совпал параметр state. Попробуй войти снова.")
        }

        // 1. Обмен code -> mos access/refresh token (с 1 повтором при invalid_client)
        var mosAccessToken = ""
        var mosRefreshToken: String? = nil

        for attempt in 0...1 {
            let (clientID, clientSecret) = try await getOrRegisterClient(forceRefresh: attempt > 0)
            let basic = Data("\(clientID):\(clientSecret)".utf8).base64EncodedString()

            guard let teURL = URL(string: tokenEndpoint) else {
                throw MeshSyncError.oauthFailed("Некорректный TOKEN_ENDPOINT.")
            }
            var req = URLRequest(url: teURL)
            req.httpMethod = "POST"
            req.timeoutInterval = 20
            req.setValue("Basic \(basic)", forHTTPHeaderField: "Authorization")
            req.setValue("application/x-www-form-urlencoded", forHTTPHeaderField: "Content-Type")
            req.httpBody = formEncode([
                ("grant_type", "authorization_code"),
                ("code", code),
                ("redirect_uri", redirectURI),
                ("code_verifier", codeVerifier)
            ])

            let (data, response) = try await URLSession.shared.data(for: req)
            let status = (response as? HTTPURLResponse)?.statusCode ?? 0
            let bodyStr = String(data: data, encoding: .utf8) ?? ""

            if (200...299).contains(status),
               let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
               let access = obj["access_token"] as? String, !access.isEmpty {
                mosAccessToken = access
                mosRefreshToken = obj["refresh_token"] as? String
                break
            }

            let isClientRejected = (status == 400 || status == 401) && (
                bodyStr.localizedCaseInsensitiveContains("invalid_client")
                || bodyStr.localizedCaseInsensitiveContains("unauthorized_client")
            )
            if isClientRejected && attempt == 0 {
                clearClientCredentials()
                continue
            }
            throw MeshSyncError.oauthFailed("Ошибка обмена кода mos.ru (HTTP \(status)): \(bodyStr.prefix(160))")
        }

        // 2. Обмен mos_access_token -> mesh_access_token
        let (meshToken, meshRefresh, profileID) = try await exchangeMosTokenForMesh(mosAccessToken)

        KeychainHelper.save(meshToken, for: MeshService.meshTokenAccount)
        if let meshRefresh, !meshRefresh.isEmpty {
            KeychainHelper.save(meshRefresh, for: meshRefreshAccount)
        }
        if let mosRefreshToken, !mosRefreshToken.isEmpty {
            KeychainHelper.save(mosRefreshToken, for: mosRefreshAccount)
        }
        if let profileID, !profileID.isEmpty {
            KeychainHelper.save(profileID, for: MeshService.meshProfileIDAccount)
        }
        return meshToken
    }

    static func refreshTokens() async throws -> String {
        // Сначала пробуем прямой refresh МЭШ
        let meshRefresh = KeychainHelper.load(for: meshRefreshAccount)
        if !meshRefresh.isEmpty, let url = URL(string: meshRefreshEndpoint) {
            var req = URLRequest(url: url)
            req.httpMethod = "POST"
            req.timeoutInterval = 20
            req.setValue("application/x-www-form-urlencoded", forHTTPHeaderField: "Content-Type")
            req.httpBody = formEncode([("refresh_token", meshRefresh)])

            if let (data, response) = try? await URLSession.shared.data(for: req) {
                let status = (response as? HTTPURLResponse)?.statusCode ?? 0
                if (200...299).contains(status),
                   let parsed = parseMeshAuthJSON(data),
                   let newToken = parsed.token, !newToken.isEmpty {
                    KeychainHelper.save(newToken, for: MeshService.meshTokenAccount)
                    if let newRefresh = parsed.refresh, !newRefresh.isEmpty {
                        KeychainHelper.save(newRefresh, for: meshRefreshAccount)
                    }
                    return newToken
                } else if [400, 401, 403].contains(status) {
                    KeychainHelper.delete(for: meshRefreshAccount)
                }
            }
        }

        // Фолбэк: через mos_refresh_token
        let mosRefresh = KeychainHelper.load(for: mosRefreshAccount)
        guard !mosRefresh.isEmpty else {
            throw MeshSyncError.unauthorized
        }

        let (clientID, clientSecret) = try await getOrRegisterClient(forceRefresh: false)
        let basic = Data("\(clientID):\(clientSecret)".utf8).base64EncodedString()
        guard let teURL = URL(string: tokenEndpoint) else {
            throw MeshSyncError.unauthorized
        }

        var req = URLRequest(url: teURL)
        req.httpMethod = "POST"
        req.timeoutInterval = 20
        req.setValue("Basic \(basic)", forHTTPHeaderField: "Authorization")
        req.setValue("application/x-www-form-urlencoded", forHTTPHeaderField: "Content-Type")
        req.httpBody = formEncode([
            ("grant_type", "refresh_token"),
            ("refresh_token", mosRefresh)
        ])

        let (data, response) = try await URLSession.shared.data(for: req)
        let status = (response as? HTTPURLResponse)?.statusCode ?? 0
        guard (200...299).contains(status),
              let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let newMosAccess = obj["access_token"] as? String, !newMosAccess.isEmpty else {
            if status == 400 || status == 401 {
                KeychainHelper.delete(for: mosRefreshAccount)
            }
            throw MeshSyncError.unauthorized
        }
        if let newMosRefresh = obj["refresh_token"] as? String, !newMosRefresh.isEmpty {
            KeychainHelper.save(newMosRefresh, for: mosRefreshAccount)
        }

        let (meshToken, newMeshRefresh, profileID) = try await exchangeMosTokenForMesh(newMosAccess)
        KeychainHelper.save(meshToken, for: MeshService.meshTokenAccount)
        if let newMeshRefresh, !newMeshRefresh.isEmpty {
            KeychainHelper.save(newMeshRefresh, for: meshRefreshAccount)
        }
        if let profileID, !profileID.isEmpty {
            KeychainHelper.save(profileID, for: MeshService.meshProfileIDAccount)
        }
        return meshToken
    }

    static func clearTokens() {
        KeychainHelper.delete(for: meshRefreshAccount)
        KeychainHelper.delete(for: mosRefreshAccount)
        KeychainHelper.delete(for: MeshService.meshProfileIDAccount)
        KeychainHelper.delete(for: MeshService.meshStudentIDAccount)
        KeychainHelper.delete(for: MeshService.meshPersonIDAccount)
    }

    private static func exchangeMosTokenForMesh(_ mosAccessToken: String) async throws -> (String, String?, String?) {
        guard let url = URL(string: meshAuthEndpoint) else {
            throw MeshSyncError.oauthFailed("Некорректный MESH_AUTH_ENDPOINT.")
        }
        let bodyDict: [String: Any] = [
            "user_authentication_for_mobile_request": [
                "mos_access_token": mosAccessToken
            ]
        ]
        var req = URLRequest(url: url)
        req.httpMethod = "POST"
        req.timeoutInterval = 20
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        req.httpBody = try JSONSerialization.data(withJSONObject: bodyDict)

        let (data, response) = try await URLSession.shared.data(for: req)
        let status = (response as? HTTPURLResponse)?.statusCode ?? 0
        guard (200...299).contains(status),
              let parsed = parseMeshAuthJSON(data),
              let token = parsed.token, !token.isEmpty else {
            let txt = String(data: data, encoding: .utf8) ?? ""
            throw MeshSyncError.oauthFailed(mapAupdErrorMessage(httpCode: status, body: txt))
        }
        return (token, parsed.refresh, parsed.profileID)
    }

    private static func mapAupdErrorMessage(httpCode: Int, body: String) -> String {
        let errorCode: String? = {
            guard let data = body.data(using: .utf8),
                  let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
                  let code = obj["error"] as? String else {
                return nil
            }
            return code.trimmingCharacters(in: .whitespacesAndNewlines)
        }()
        switch errorCode {
        case "E1105":
            return "Ошибка отсутствия СНИЛС (E1105): проверь на mos.ru наличие и корректность СНИЛС."
        case "E1112":
            return "Учётная запись МЭШ не найдена (E1112): проверь на mos.ru ФИО, СНИЛС, телефон и почту."
        case "E1110":
            return "Доступ ограничен (E1110): учётная запись ЕСИА неполная или временно не может быть применена в МЭШ."
        default:
            let suffix = errorCode.flatMap { $0.isEmpty ? nil : "\($0), HTTP \(httpCode)" } ?? "HTTP \(httpCode)"
            return "МЭШ отклонил авторизацию (\(suffix)). Попробуй очистить сессию и войти заново."
        }
    }

    private static func parseMeshAuthJSON(_ data: Data) -> (token: String?, refresh: String?, profileID: String?)? {
        guard let root = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            return nil
        }
        let target = (root["user_authentication_for_mobile_response"] as? [String: Any]) ?? root
        let token = (target["mesh_access_token"] as? String)
            ?? (target["token"] as? String)
            ?? (target["access_token"] as? String)
        let refresh = (target["mesh_refresh_token"] as? String)
            ?? (target["refreshToken"] as? String)
            ?? (target["refresh_token"] as? String)
        let profileIDRaw = target["profile_id"] ?? root["profile_id"]
        let profileID: String?
        if let n = profileIDRaw as? NSNumber {
            profileID = n.stringValue
        } else if let s = profileIDRaw as? String {
            profileID = s
        } else {
            profileID = nil
        }
        return (token, refresh, profileID)
    }

    private static func getOrRegisterClient(forceRefresh: Bool) async throws -> (String, String) {
        let savedID = KeychainHelper.load(for: clientIDAccount)
        let savedSecret = KeychainHelper.load(for: clientSecretAccount)
        let regAt = UserDefaults.standard.double(forKey: clientRegAtKey)
        let now = Date().timeIntervalSince1970

        if !forceRefresh,
           !savedID.isEmpty,
           !savedSecret.isEmpty,
           (now - regAt) < clientTTL {
            return (savedID, savedSecret)
        }

        guard let url = URL(string: registerEndpoint) else {
            throw MeshSyncError.oauthFailed("Некорректный REGISTER_ENDPOINT.")
        }
        let body: [String: String] = [
            "software_id": "dnevnik-mes",
            "device_type": "ios",
            "software_statement": softwareStatement
        ]

        var req = URLRequest(url: url)
        req.httpMethod = "POST"
        req.timeoutInterval = 20
        req.setValue("Bearer \(initialAccessToken)", forHTTPHeaderField: "Authorization")
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        req.httpBody = try JSONEncoder().encode(body)

        let (data, response) = try await URLSession.shared.data(for: req)
        let status = (response as? HTTPURLResponse)?.statusCode ?? 0
        guard (200...299).contains(status),
              let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let clientID = obj["client_id"] as? String,
              let clientSecret = obj["client_secret"] as? String else {
            let txt = String(data: data, encoding: .utf8)?.prefix(160) ?? ""
            throw MeshSyncError.oauthFailed("Ошибка регистрации клиента OAuth (HTTP \(status)): \(txt)")
        }

        KeychainHelper.save(clientID, for: clientIDAccount)
        KeychainHelper.save(clientSecret, for: clientSecretAccount)
        UserDefaults.standard.set(now, forKey: clientRegAtKey)
        return (clientID, clientSecret)
    }

    private static func clearClientCredentials() {
        KeychainHelper.delete(for: clientIDAccount)
        KeychainHelper.delete(for: clientSecretAccount)
        UserDefaults.standard.removeObject(forKey: clientRegAtKey)
    }

    private static func generateCodeVerifier() -> String {
        var bytes = [UInt8](repeating: 0, count: 32)
        _ = SecRandomCopyBytes(kSecRandomDefault, bytes.count, &bytes)
        return base64URLEncode(Data(bytes))
    }

    private static func generateCodeChallenge(from verifier: String) -> String {
        let digest = SHA256.hash(data: Data(verifier.utf8))
        return base64URLEncode(Data(digest))
    }

    private static func base64URLEncode(_ data: Data) -> String {
        data.base64EncodedString()
            .replacingOccurrences(of: "+", with: "-")
            .replacingOccurrences(of: "/", with: "_")
            .replacingOccurrences(of: "=", with: "")
    }

    private static func percentEncode(_ string: String) -> String {
        let allowed = CharacterSet(charactersIn: "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789-._~")
        return string.addingPercentEncoding(withAllowedCharacters: allowed) ?? string
    }

    private static func formEncode(_ pairs: [(String, String)]) -> Data? {
        pairs
            .map { "\(percentEncode($0.0))=\(percentEncode($0.1))" }
            .joined(separator: "&")
            .data(using: .utf8)
    }
}

// MARK: - API-синхронизация МЭШ (school.mos.ru/api/family/mobile/v1/)

enum MeshService {
    static let meshTokenAccount = "mesh_auth_token"
    static let meshCookiesAccount = "mesh_auth_cookies"
    static let meshProfileIDAccount = "mesh_profile_id"
    static let meshStudentIDAccount = "mesh_student_id"
    static let meshPersonIDAccount = "mesh_person_id"

    private static let mobileBase = "https://school.mos.ru/api/family/mobile/v1"

    static func syncFromAPI(token: String, cookies: String) async throws -> MeshSnapshot {
        var activeToken = token.trimmingCharacters(in: .whitespacesAndNewlines)
        let cleanCookies = cookies.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !activeToken.isEmpty else {
            throw MeshSyncError.missingSession
        }

        // Если получили 401/403 — один раз обновляем токен через refreshTokens()
        do {
            return try await performFullSync(token: activeToken, cookies: cleanCookies)
        } catch MeshSyncError.unauthorized {
            activeToken = try await MeshOAuth.refreshTokens()
            return try await performFullSync(token: activeToken, cookies: cleanCookies)
        }
    }

    private static func performFullSync(token: String, cookies: String) async throws -> MeshSnapshot {
        var profileID = KeychainHelper.load(for: meshProfileIDAccount)
        if profileID.isEmpty {
            profileID = decodeJWTProfileID(from: token) ?? ""
        }

        let (studentID, personID, resolvedProfileID) = try await fetchProfile(
            token: token,
            profileID: profileID,
            cookies: cookies
        )
        if !resolvedProfileID.isEmpty {
            profileID = resolvedProfileID
            KeychainHelper.save(resolvedProfileID, for: meshProfileIDAccount)
        }
        KeychainHelper.save(String(studentID), for: meshStudentIDAccount)
        KeychainHelper.save(personID, for: meshPersonIDAccount)

        let cal = Calendar(identifier: .gregorian)
        let now = Date()
        let df = isoDateFormatter()

        let hwFrom = df.string(from: cal.date(byAdding: .day, value: -3, to: now) ?? now)
        let hwTo = df.string(from: cal.date(byAdding: .day, value: 14, to: now) ?? now)
        let marksFrom = df.string(from: cal.date(byAdding: .day, value: -90, to: now) ?? now)
        let marksTo = df.string(from: now)

        let currentProfileID = profileID
        var endpointErrors: [String] = []

        async let hwRes: Result<[HomeworkItem], Error> = {
            do {
                return .success(try await fetchHomeworksShort(
                    token: token,
                    profileID: currentProfileID,
                    studentID: studentID,
                    from: hwFrom,
                    to: hwTo,
                    cookies: cookies
                ))
            } catch {
                return .failure(error)
            }
        }()

        async let marksRes: Result<[GradeItem], Error> = {
            do {
                return .success(try await fetchMarks(
                    token: token,
                    profileID: currentProfileID,
                    studentID: studentID,
                    from: marksFrom,
                    to: marksTo,
                    cookies: cookies
                ))
            } catch {
                return .failure(error)
            }
        }()

        async let lessonsRes: Result<[LessonItem], Error> = {
            do {
                return .success(try await fetchWeekLessons(
                    token: token,
                    profileID: currentProfileID,
                    studentID: studentID,
                    personID: personID,
                    referenceDate: now,
                    cookies: cookies
                ))
            } catch {
                return .failure(error)
            }
        }()

        let (hwOut, marksOut, lessonsOut) = await (hwRes, marksRes, lessonsRes)

        let hw: [HomeworkItem]
        switch hwOut {
        case .success(let items): hw = items
        case .failure(let err):
            if case MeshSyncError.unauthorized = err { throw err }
            hw = []
            endpointErrors.append("ДЗ: \(err.localizedDescription)")
        }

        let grades: [GradeItem]
        switch marksOut {
        case .success(let items): grades = items
        case .failure(let err):
            if case MeshSyncError.unauthorized = err { throw err }
            grades = []
            endpointErrors.append("Оценки: \(err.localizedDescription)")
        }

        let lessons: [LessonItem]
        switch lessonsOut {
        case .success(let items): lessons = items
        case .failure(let err):
            if case MeshSyncError.unauthorized = err { throw err }
            lessons = []
            endpointErrors.append("Уроки: \(err.localizedDescription)")
        }

        if endpointErrors.count == 3 {
            throw MeshSyncError.httpError(code: 400, message: endpointErrors.joined(separator: " | "))
        }

        return MeshSnapshot(
            token: token,
            cookies: cookies,
            homework: hw,
            lessons: lessons,
            grades: grades
        )
    }

    private static func getJSON(
        urlString: String,
        token: String,
        profileID: String,
        cookies: String
    ) async throws -> Any {
        guard let url = URL(string: urlString) else {
            throw MeshSyncError.httpError(code: 0, message: "Некорректный URL")
        }
        var req = URLRequest(url: url)
        req.httpMethod = "GET"
        req.timeoutInterval = 20
        req.setValue("application/json", forHTTPHeaderField: "Accept")
        req.setValue(token, forHTTPHeaderField: "Authorization")
        if let numericPID = Int64(profileID.trimmingCharacters(in: .whitespacesAndNewlines)), numericPID > 0 {
            req.setValue(String(numericPID), forHTTPHeaderField: "Profile-Id")
        }
        req.setValue("familymp", forHTTPHeaderField: "x-mes-subsystem")
        req.setValue("diary-mobile", forHTTPHeaderField: "client-type")

        let (data, response) = try await URLSession.shared.data(for: req)
        let status = (response as? HTTPURLResponse)?.statusCode ?? 0
        if status == 401 || status == 403 {
            throw MeshSyncError.unauthorized
        }
        guard (200...299).contains(status) else {
            let endpoint = url.path.components(separatedBy: "/").suffix(2).joined(separator: "/")
            let txt = String(data: data, encoding: .utf8)?.prefix(240) ?? ""
            throw MeshSyncError.httpError(code: status, message: "[\(endpoint)] \(txt)")
        }
        return try JSONSerialization.jsonObject(with: data)
    }

    private static func fetchProfile(
        token: String,
        profileID: String,
        cookies: String
    ) async throws -> (studentID: Int64, personID: String, profileID: String) {
        let obj = try await getJSON(
            urlString: "\(mobileBase)/profile",
            token: token,
            profileID: profileID,
            cookies: cookies
        )
        guard let dict = obj as? [String: Any] else {
            throw MeshSyncError.missingStudentID
        }

        let resolvedProfileID: String
        if let profile = dict["profile"] as? [String: Any],
           let pid = int64(from: profile["id"]) {
            resolvedProfileID = String(pid)
        } else {
            resolvedProfileID = profileID
        }

        if let children = dict["children"] as? [[String: Any]],
           let first = children.first,
           let sid = int64(from: first["id"]) {
            let person = (first["contingent_guid"] as? String)
                ?? (first["person_id"] as? String)
                ?? String(sid)
            return (sid, person, resolvedProfileID)
        }
        if let sid = int64(from: resolvedProfileID), sid > 0 {
            let profile = dict["profile"] as? [String: Any]
            let person = (profile?["contingent_guid"] as? String)
                ?? (profile?["person_id"] as? String)
                ?? resolvedProfileID
            return (sid, person, resolvedProfileID)
        }
        throw MeshSyncError.missingStudentID
    }

    private static func fetchHomeworksShort(
        token: String,
        profileID: String,
        studentID: Int64,
        from: String,
        to: String,
        cookies: String
    ) async throws -> [HomeworkItem] {
        let urlStr = "\(mobileBase)/homeworks/short"
            + "?student_id=\(studentID)"
            + "&from=\(from)&to=\(to)"
            + "&sort_column=date&sort_direction=asc"

        let obj = try await getJSON(
            urlString: urlStr,
            token: token,
            profileID: profileID,
            cookies: cookies
        )
        guard let dict = obj as? [String: Any],
              let payload = dict["payload"] as? [[String: Any]] else {
            return []
        }

        let df = isoDateFormatter()
        var result: [HomeworkItem] = []

        for entry in payload {
            let subject = (entry["subject_name"] as? String) ?? "Предмет"
            let rawText = (entry["description"] as? String) ?? ""
            let text = rawText.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !text.isEmpty else { continue }

            let dateStr = String(((entry["date"] as? String) ?? "").prefix(10))
            let dueDate = df.date(from: dateStr) ?? SampleData.dayOffset(1)
            let isDone = (entry["is_done"] as? Bool) ?? false

            let low = text.lowercased()
            let hasMaterials = ((entry["materials_amount"] as? Int) ?? 0) > 0
            let isCdz = hasMaterials || low.contains("цдз") || low.contains("цифровое дз")

            result.append(
                HomeworkItem(
                    subject: subject,
                    shortSubject: SampleData.shortName(for: subject),
                    dueDate: dueDate,
                    text: text,
                    isSolved: isDone,
                    isCdz: isCdz
                )
            )
        }
        return result
    }

    private static func fetchMarks(
        token: String,
        profileID: String,
        studentID: Int64,
        from: String,
        to: String,
        cookies: String
    ) async throws -> [GradeItem] {
        let urlStr = "\(mobileBase)/marks?student_id=\(studentID)&from=\(from)&to=\(to)"

        let obj = try await getJSON(
            urlString: urlStr,
            token: token,
            profileID: profileID,
            cookies: cookies
        )
        guard let dict = obj as? [String: Any],
              let payload = dict["payload"] as? [[String: Any]] else {
            return []
        }

        let df = isoDateFormatter()
        let outDF = DateFormatter()
        outDF.locale = Locale(identifier: "ru_RU")
        outDF.dateFormat = "d MMM"

        var result: [GradeItem] = []
        for entry in payload {
            let subject = (entry["subject_name"] as? String) ?? "Предмет"
            let valStr = (entry["value"] as? String)
                ?? (entry["value"] as? NSNumber)?.stringValue
                ?? ""
            guard let val = Int(valStr), (1...5).contains(val) else { continue }

            let rawWeight = (entry["weight"] as? Double)
                ?? (entry["weight"] as? NSNumber)?.doubleValue
                ?? 1.0
            let weight = max(1, Int(rawWeight.rounded()))

            let dateStr = String(((entry["date"] as? String) ?? "").prefix(10))
            let markDate = df.date(from: dateStr) ?? Date()
            let comment = (entry["comment"] as? String)
                ?? (entry["control_form_name"] as? String)
                ?? "Оценка"

            result.append(
                GradeItem(
                    subject: subject,
                    value: val,
                    weight: weight,
                    day: weekDay(for: markDate),
                    dateLabel: outDF.string(from: markDate),
                    comment: comment
                )
            )
        }
        return result
    }

    private static func fetchWeekLessons(
        token: String,
        profileID: String,
        studentID: Int64,
        personID: String,
        referenceDate: Date,
        cookies: String
    ) async throws -> [LessonItem] {
        let cal = Calendar(identifier: .gregorian)
        let weekday = cal.component(.weekday, from: referenceDate)
        let offsetToMonday = weekday == 1 ? -6 : (2 - weekday)
        guard let monday = cal.date(byAdding: .day, value: offsetToMonday, to: referenceDate) else {
            return []
        }

        let df = isoDateFormatter()
        let dayEntries: [(WeekDay, String)] = (0..<6).compactMap { offset in
            guard let dayDate = cal.date(byAdding: .day, value: offset, to: monday) else { return nil }
            return (weekDay(for: dayDate), df.string(from: dayDate))
        }

        let dayOrder: [WeekDay: Int] = [
            .mon: 0, .tue: 1, .wed: 2, .thu: 3, .fri: 4, .sat: 5
        ]

        var all: [LessonItem] = []
        try await withThrowingTaskGroup(of: [LessonItem].self) { group in
            for (wDay, dayStr) in dayEntries {
                group.addTask {
                    let urlStr = "\(mobileBase)/lesson_schedule_items"
                        + "?student_id=\(studentID)&person_id=\(personID)&date=\(dayStr)"
                    let obj = try await getJSON(
                        urlString: urlStr,
                        token: token,
                        profileID: profileID,
                        cookies: cookies
                    )
                    guard let items = obj as? [[String: Any]] else {
                        return []
                    }

                    var dayLessons: [LessonItem] = []
                    var number = 1
                    for item in items {
                        let subject = (item["subject_name"] as? String) ?? "Урок"
                        let begin = extractHHMM((item["begin_time"] as? String) ?? "")
                        let end = extractHHMM((item["end_time"] as? String) ?? "")
                        let room = (item["room_number"] as? String)
                            ?? (item["room_name"] as? String)
                            ?? "—"

                        let startMins = minutes(fromHHMM: begin) ?? (number * 60)
                        let endMins = minutes(fromHHMM: end) ?? (startMins + 45)
                        let rangeStr = (!begin.isEmpty && !end.isEmpty) ? "\(begin)–\(end)" : "—"

                        dayLessons.append(
                            LessonItem(
                                day: wDay,
                                number: number,
                                subject: subject,
                                timeRange: rangeStr,
                                room: room,
                                startMinutes: startMins,
                                endMinutes: endMins
                            )
                        )
                        number += 1
                    }
                    return dayLessons
                }
            }

            for try await dayLessons in group {
                all.append(contentsOf: dayLessons)
            }
        }

        return all.sorted {
            let d0 = dayOrder[$0.day] ?? 0
            let d1 = dayOrder[$1.day] ?? 0
            if d0 != d1 { return d0 < d1 }
            return $0.number < $1.number
        }
    }

    // MARK: - Хелперы

    private static func int64(from raw: Any?) -> Int64? {
        if let n = raw as? NSNumber { return n.int64Value }
        if let i = raw as? Int { return Int64(i) }
        if let i = raw as? Int64 { return i }
        if let s = raw as? String { return Int64(s) }
        return nil
    }

    private static func decodeJWTProfileID(from token: String) -> String? {
        let parts = token.split(separator: ".")
        guard parts.count >= 2 else { return nil }
        var b64 = String(parts[1])
            .replacingOccurrences(of: "-", with: "+")
            .replacingOccurrences(of: "_", with: "/")
        while b64.count % 4 != 0 { b64.append("=") }
        guard let data = Data(base64Encoded: b64),
              let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            return nil
        }
        if let pid = int64(from: json["profile_id"]), pid > 0 { return String(pid) }
        return nil
    }

    private static func isoDateFormatter() -> DateFormatter {
        let df = DateFormatter()
        df.calendar = Calendar(identifier: .gregorian)
        df.locale = Locale(identifier: "en_US_POSIX")
        df.dateFormat = "yyyy-MM-dd"
        return df
    }

    private static func extractHHMM(_ raw: String) -> String {
        if raw.count >= 16, raw.contains("T") {
            let start = raw.index(raw.startIndex, offsetBy: 11)
            let end = raw.index(start, offsetBy: 5)
            return String(raw[start..<end])
        }
        if raw.count >= 5, raw.contains(":") {
            return String(raw.prefix(5))
        }
        return ""
    }

    private static func minutes(fromHHMM hhmm: String) -> Int? {
        let parts = hhmm.split(separator: ":")
        guard parts.count == 2,
              let h = Int(parts[0]),
              let m = Int(parts[1]) else {
            return nil
        }
        return h * 60 + m
    }

    private static func weekDay(for date: Date) -> WeekDay {
        let wd = Calendar.current.component(.weekday, from: date)
        switch wd {
        case 2: return .mon
        case 3: return .tue
        case 4: return .wed
        case 5: return .thu
        case 6: return .fri
        case 7: return .sat
        default: return .mon
        }
    }
}