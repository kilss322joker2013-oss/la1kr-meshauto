import Foundation
import SwiftUI
import WebKit

struct MeshSnapshot {
    let token: String
    let homework: [HomeworkItem]
    let lessons: [LessonItem]
    let grades: [GradeItem]
}

struct MeshLoginWebView: UIViewRepresentable {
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

    func updateUIView(_ uiView: WKWebView, context: Context) {}

    final class Coordinator: NSObject, WKNavigationDelegate {
        private let onSnapshot: (MeshSnapshot) -> Void
        private let onError: (String) -> Void
        private var hasExtracted = false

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
                await extractSessionAndData(from: webView)
            }
        }

        @MainActor
        private func extractSessionAndData(from webView: WKWebView) async {
            guard !hasExtracted else { return }

            let js = """
            (() => {
              const token = localStorage.getItem('auth_token')
                || localStorage.getItem('token')
                || localStorage.getItem('access_token')
                || '';
              const bodyText = (document.body && document.body.innerText) ? document.body.innerText : '';
              return { token: String(token), text: bodyText.slice(0, 8000) };
            })();
            """

            let cookies = await webView.configuration.websiteDataStore
                .httpCookieStore.allCookies()
            let cookieHeader = cookies
                .filter { $0.domain.contains("mos.ru") }
                .map { "\($0.name)=\($0.value)" }
                .joined(separator: "; ")

            webView.evaluateJavaScript(js) { [weak self] result, err in
                guard let self else { return }
                if let err {
                    self.onError("Ошибка чтения сессии: \(err.localizedDescription)")
                    return
                }

                let dict = result as? [String: Any]
                let lsToken = (dict?["token"] as? String) ?? ""
                let sessionToken = !lsToken.isEmpty ? lsToken : cookieHeader
                guard !sessionToken.isEmpty else { return }

                let pageText = (dict?["text"] as? String) ?? ""
                let parsedHW = MeshService.parseHomework(from: pageText)

                self.hasExtracted = true
                self.onSnapshot(
                    MeshSnapshot(
                        token: sessionToken,
                        homework: parsedHW,
                        lessons: [],
                        grades: []
                    )
                )
            }
        }
    }
}

enum MeshService {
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
}