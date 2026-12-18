import Foundation
import SwiftUI
import WebKit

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

struct MeshLoginWebView: UIViewRepresentable {
    var extractTrigger: Int = 0
    let onSnapshot: (MeshSnapshot) -> Void
    let onError: (String) -> Void

    func makeCoordinator() -> Coordinator {
        Coordinator(onSnapshot: onSnapshot, onError: onError)
    }

    func makeUIView(context: Context) -> WKWebView {
        let cfg = WKWebViewConfiguration()
        cfg.websiteDataStore = .default()

        let webView = WKWebView(frame: .zero, configuration: cfg)
        webView.navigationDelegate = context.coordinator
        webView.customUserAgent =
            "Mozilla/5.0 (iPhone; CPU iPhone OS 17_0 like Mac OS X) "
            + "AppleWebKit/605.1.15 (KHTML, like Gecko) Version/17.0 Mobile/15E148 Safari/604.1"

        if let url = URL(string: "https://school.mos.ru") {
            webView.load(URLRequest(url: url))
        }
        return webView
    }

    func updateUIView(_ uiView: WKWebView, context: Context) {
        if context.coordinator.lastTrigger != extractTrigger {
            context.coordinator.lastTrigger = extractTrigger
            Task { @MainActor in
                await context.coordinator.extractSessionAndData(from: uiView, force: true)
            }
        }
    }

    final class Coordinator: NSObject, WKNavigationDelegate {
        private let onSnapshot: (MeshSnapshot) -> Void
        private let onError: (String) -> Void
        private var hasExtracted = false
        var lastTrigger: Int = 0

        init(
            onSnapshot: @escaping (MeshSnapshot) -> Void,
            onError: @escaping (String) -> Void
        ) {
            self.onSnapshot = onSnapshot
            self.onError = onError
        }

        func webView(
            _ webView: WKWebView,
            didFinish navigation: WKNavigation!
        ) {
            guard !hasExtracted else { return }
            let currentURL = webView.url?.absoluteString ?? ""
            guard currentURL.contains("school.mos.ru"),
                  !currentURL.contains("login"),
                  !currentURL.contains("esia") else {
                return
            }

            Task {
                try? await Task.sleep(nanoseconds: 1_200_000_000)
                await extractSessionAndData(from: webView, force: false)
            }
        }

        func webView(
            _ webView: WKWebView,
            didFailProvisionalNavigation navigation: WKNavigation!,
            withError error: Error
        ) {
            onError("Ошибка загрузки страницы: \(error.localizedDescription)")
        }

        @MainActor
        func extractSessionAndData(from webView: WKWebView, force: Bool) async {
            if !force && hasExtracted { return }

            let js = """
            (() => {
              const token = localStorage.getItem('auth_token')
                || localStorage.getItem('token')
                || localStorage.getItem('access_token')
                || sessionStorage.getItem('auth_token')
                || sessionStorage.getItem('token')
                || sessionStorage.getItem('access_token')
                || '';
              const bodyText = (document.body && document.body.innerText) ? document.body.innerText : '';
              return { token: String(token), text: bodyText.slice(0, 12000) };
            })();
            """

            let cookies = await webView.configuration.websiteDataStore
                .httpCookieStore.allCookies()
            let mosCookies = cookies.filter { $0.domain.contains("mos.ru") }
            let cookieHeader = mosCookies
                .map { "\($0.name)=\($0.value)" }
                .joined(separator: "; ")
            let aupdToken = mosCookies.first(where: { $0.name == "aupd_token" })?.value ?? ""

            webView.evaluateJavaScript(js) { [weak self] result, err in
                guard let self else { return }
                if let err {
                    self.onError("Ошибка чтения сессии: \(err.localizedDescription)")
                    return
                }

                let dict = result as? [String: Any]
                let lsToken = (dict?["token"] as? String) ?? ""
                let sessionToken: String
                if !lsToken.isEmpty {
                    sessionToken = lsToken
                } else if !aupdToken.isEmpty {
                    sessionToken = aupdToken
                } else {
                    sessionToken = cookieHeader
                }

                guard !sessionToken.isEmpty else {
                    if force {
                        self.onError("Не удалось найти активную сессию. Сначала войди в МЭШ.")
                    }
                    return
                }

                let pageText = (dict?["text"] as? String) ?? ""
                let parsedHW = MeshService.parseHomework(from: pageText)
                let parsedLessons = MeshService.parseLessons(from: pageText)
                let parsedGrades = MeshService.parseGrades(from: pageText)

                self.hasExtracted = true
                self.onSnapshot(
                    MeshSnapshot(
                        token: sessionToken,
                        cookies: cookieHeader,
                        homework: parsedHW,
                        lessons: parsedLessons,
                        grades: parsedGrades
                    )
                )
            }
        }
    }
}

enum MeshSyncError: LocalizedError {
    case missingSession
    case needsEndpointConfig

    var errorDescription: String? {
        switch self {
        case .missingSession:
            return "Нет активной сессии МЭШ. Войди заново."
        case .needsEndpointConfig:
            return "Сессия сохранена. Для фоновой синхронизации открой «МЭШ» → «Забрать данные»."
        }
    }
}

enum MeshService {
    static func syncFromAPI(token: String, cookies: String) async throws -> MeshSnapshot {
        let cleanToken = token.trimmingCharacters(in: .whitespacesAndNewlines)
        let cleanCookies = cookies.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !cleanToken.isEmpty || !cleanCookies.isEmpty else {
            throw MeshSyncError.missingSession
        }
        throw MeshSyncError.needsEndpointConfig
    }

    static func parseHomework(from rawText: String) -> [HomeworkItem] {
        let lines = rawText
            .components(separatedBy: .newlines)
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { $0.count >= 6 }

        var items: [HomeworkItem] = []
        for line in lines {
            let low = line.lowercased()
            let isCdz = low.contains("цдз") || low.contains("цифровое дз")
            let matchedSubject = SampleData.subjects.first {
                low.contains($0.lowercased())
            }
            if let sub = matchedSubject, line.count > sub.count + 3 {
                items.append(
                    HomeworkItem(
                        subject: sub,
                        shortSubject: SampleData.shortName(for: sub),
                        dueDate: SampleData.dayOffset(1),
                        text: line,
                        isCdz: isCdz
                    )
                )
            }
            if items.count >= 25 { break }
        }
        return items
    }

    static func parseLessons(from rawText: String) -> [LessonItem] {
        let lines = rawText
            .components(separatedBy: .newlines)
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }

        let timePattern = #"(\d{1,2}):(\d{2})\s*[-–—]\s*(\d{1,2}):(\d{2})"#
        let regex = try? NSRegularExpression(pattern: timePattern)
        let today = currentWeekDay()

        var items: [LessonItem] = []
        for (idx, line) in lines.enumerated() {
            let low = line.lowercased()
            guard let sub = SampleData.subjects.first(where: { low.contains($0.lowercased()) }),
                  let regex,
                  let match = regex.firstMatch(
                      in: line,
                      range: NSRange(line.startIndex..., in: line)
                  ),
                  match.numberOfRanges == 5 else {
                continue
            }

            func intGroup(_ n: Int) -> Int? {
                guard let r = Range(match.range(at: n), in: line) else { return nil }
                return Int(line[r])
            }
            guard let sh = intGroup(1), let sm = intGroup(2),
                  let eh = intGroup(3), let em = intGroup(4) else {
                continue
            }

            let rangeStr = String(
                format: "%02d:%02d–%02d:%02d",
                sh, sm, eh, em
            )
            let room = idx + 1 < lines.count && lines[idx + 1].count <= 12
                ? lines[idx + 1]
                : "—"

            items.append(
                LessonItem(
                    day: today,
                    number: items.count + 1,
                    subject: sub,
                    timeRange: rangeStr,
                    room: room,
                    startMinutes: sh * 60 + sm,
                    endMinutes: eh * 60 + em
                )
            )
            if items.count >= 10 { break }
        }
        return items
    }

    static func parseGrades(from rawText: String) -> [GradeItem] {
        let lines = rawText
            .components(separatedBy: .newlines)
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { $0.count >= 4 }

        let gradePattern = #"\b([2-5])\b"#
        let regex = try? NSRegularExpression(pattern: gradePattern)
        let today = currentWeekDay()

        var items: [GradeItem] = []
        for line in lines {
            let low = line.lowercased()
            guard let sub = SampleData.subjects.first(where: { low.contains($0.lowercased()) }),
                  let regex,
                  let match = regex.firstMatch(
                      in: line,
                      range: NSRange(line.startIndex..., in: line)
                  ),
                  let r = Range(match.range(at: 1), in: line),
                  let val = Int(line[r]) else {
                continue
            }

            items.append(
                GradeItem(
                    subject: sub,
                    value: val,
                    weight: low.contains("кр") || low.contains("контроль") ? 2 : 1,
                    day: today,
                    dateLabel: "МЭШ",
                    comment: line
                )
            )
            if items.count >= 30 { break }
        }
        return items
    }

    private static func currentWeekDay() -> WeekDay {
        let wd = Calendar.current.component(.weekday, from: Date())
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
