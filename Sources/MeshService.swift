import Foundation
import PDFKit
import UIKit

// MARK: - Модели данных
struct HomeworkItem: Identifiable, Codable, Equatable {
    let id: String
    let subject: String
    let task: String
    let dateStr: String
    var solution: String
    var isCompleted: Bool
    var attachedPageImages: [Data]

    var isErrorSolution: Bool {
        solution.hasPrefix("⚠️") ||
        solution.contains("Не удалось получить ответ") ||
        solution.contains("Ошибка")
    }

    var shortSubject: String {
        let lower = subject.lowercased()
        if lower.contains("русск") { return "Рус" }
        if lower.contains("литерат") { return "Лит" }
        if lower.contains("географ") { return "Геогр" }
        if lower.contains("математ") || lower.contains("алгебр") { return "Мат" }
        if lower.contains("геометр") { return "Геом" }
        if lower.contains("англ") { return "Англ" }
        if lower.contains("истор") { return "ВИ" }
        if lower.contains("физик") { return "Физ" }
        if lower.contains("хими") { return "Хим" }
        if lower.contains("биолог") { return "Био" }
        if lower.contains("информ") { return "Инф" }
        if lower.contains("обществ") { return "Общ" }
        return String(subject.prefix(4))
    }

    var dueLabel: String {
        let fmt = DateFormatter()
        fmt.dateFormat = "yyyy-MM-dd"
        guard let target = fmt.date(from: dateStr) else { return "завтра" }
        let cal = Calendar.current
        let startToday = cal.startOfDay(for: Date())
        let startTarget = cal.startOfDay(for: target)
        let days = cal.dateComponents([.day], from: startToday, to: startTarget).day ?? 1
        if days <= 0 { return "сегодня" }
        if days == 1 { return "завтра" }
        return "\(days) дн"
    }

    var relativeDayBadge: String {
        let label = dueLabel
        if label == "сегодня" { return "СЕГОДНЯ" }
        if label == "завтра" { return "ЗАВТРА" }
        if label == "2 дн" { return "ПОСЛЕЗАВТРА" }
        return label.uppercased()
    }
}

struct TeacherAttachment: Codable, Equatable {
    let title: String
    let urlString: String
}

struct LessonItem: Identifiable, Codable {
    let id: String
    let number: Int
    let subject: String
    let startTime: String
    let endTime: String
    let room: String
    let teacher: String
}

struct MarkItem: Identifiable, Codable {
    let id: String
    let subject: String
    let value: Int
    let weight: Int
    let dateStr: String
    let comment: String
}

struct TextbookInfo: Identifiable, Codable {
    var id: String { subject }
    let subject: String
    let fileName: String
    let pageOffset: Int
}

struct ChatMessage: Identifiable, Equatable {
    let id = UUID()
    let isUser: Bool
    let text: String
}

// MARK: - Калькулятор взвешенного среднего балла МЭШ
struct GradeAnalytics {
    static func weightedAverage(for marks: [MarkItem]) -> Double {
        let totalWeight = marks.reduce(0) { $0 + max($1.weight, 1) }
        guard totalWeight > 0 else { return 0.0 }
        let weightedSum = marks.reduce(0) { $0 + ($1.value * max($1.weight, 1)) }
        return Double(weightedSum) / Double(totalWeight)
    }

    static func fivesNeeded(for marks: [MarkItem], target: Double) -> Int {
        let currentAvg = weightedAverage(for: marks)
        if currentAvg >= target { return 0 }
        let wSum = Double(marks.reduce(0) { $0 + ($1.value * max($1.weight, 1)) })
        let wTotal = Double(marks.reduce(0) { $0 + max($1.weight, 1) })
        let denominator = 5.0 - target
        guard denominator > 0.05 else { return 0 }
        let needed = ceil((target * wTotal - wSum) / denominator)
        return max(0, Int(needed))
    }

    static func averageAfterSimulating(marks: [MarkItem], newGrade: Int, weight: Int = 1) -> Double {
        let wSum = Double(marks.reduce(0) { $0 + ($1.value * max($1.weight, 1)) } + newGrade * weight)
        let wTotal = Double(marks.reduce(0) { $0 + max($1.weight, 1) } + weight)
        guard wTotal > 0 else { return 0 }
        return wSum / wTotal
    }
}

// MARK: - Главный сервис приложения
@MainActor
final class MeshService: ObservableObject {
    static let shared = MeshService()

    // Умный роутинг: текст -> DeepSeek V3 (быстро без размышлений), фото/PDF -> Qwen 2.5 VL 72B
    static let smartRouterId = "smart/deepseek-v3+qwen-vl"
    static let textFastModelId = "deepseek/deepseek-chat-v3-0324:free"
    static let visionSmartModelId = "qwen/qwen-2.5-vl-72b-instruct:free"
    static let fallbackFreeModelId = "openrouter/free"

    static let availableModes: [(name: String, id: String)] = [
        ("Умный автовыбор (DeepSeek V3 + Qwen VL)", smartRouterId),
        ("DeepSeek V3 (Макс. скорость · текст)", textFastModelId),
        ("Qwen 2.5 VL 72B (Фото и учебники)", visionSmartModelId),
        ("OpenRouter Auto Free (Резервный)", fallbackFreeModelId)
    ]

    static let schoolJokes: [String] = [
        "Уроки окончены. Выжили без потерь.",
        "Нейросеть прогрета и готова списывать.",
        "Главное правило: не списывай слово в слово с ошибками.",
        "Если спросят у доски — скажи, что решал в уме.",
        "МЭШ загружен. Уровень стресса: контролируемый.",
        "Алгебра сама себя не решит, а вот Qwen с DeepSeek — легко."
    ]

    static let excuseBank: [String] = [
        "МЭШ вчера вечером выдавал ошибку 502, карточка с заданием так и не прогрузилась.",
        "Прикреплённый файл в электронном дневнике не открывался на телефоне из-за формата.",
        "Дома отключили интернет до поздней ночи, поэтому не смог открыть задание в МЭШ.",
        "Перепутал параграфы, потому что в бумажном учебнике и в МЭШ разная нумерация страниц.",
        "Сделал задание в черновике, но случайно оставил его на столе перед выходом."
    ]

    @Published var authToken: String {
        didSet { UserDefaults.standard.set(authToken, forKey: "mesh_token") }
    }
    @Published var studentId: Int {
        didSet { UserDefaults.standard.set(studentId, forKey: "mesh_student_id") }
    }
    @Published var apiKey: String {
        didSet {
            let clean = apiKey.trimmingCharacters(in: .whitespacesAndNewlines)
            if clean != apiKey {
                apiKey = clean
                return
            }
            UserDefaults.standard.set(clean, forKey: "openrouter_key")
        }
    }
    @Published var modelMode: String {
        didSet {
            let clean = modelMode.trimmingCharacters(in: .whitespacesAndNewlines)
            UserDefaults.standard.set(clean.isEmpty ? Self.smartRouterId : clean, forKey: "openrouter_model")
        }
    }

    @Published var homeworks: [HomeworkItem] = []
    @Published var scheduleByDay: [Int: [LessonItem]] = [:]
    @Published var marks: [MarkItem] = []
    @Published var textbooks: [TextbookInfo] = []

    @Published var chatMessages: [ChatMessage] = []
    @Published var isAssistantThinking: Bool = false

    @Published var isSolving: Bool = false
    @Published var solvingItemIds: Set<String> = []
    @Published var statusBanner: String = "Уроки окончены"
    @Published var lastUpdatedText: String = "не обновлялось"
    @Published var currentJoke: String = MeshService.schoolJokes[0]

    private var teacherAttachmentsByHwId: [String: [TeacherAttachment]] = [:]

    private var docsDir: URL {
        FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
    }

    init() {
        self.authToken = UserDefaults.standard.string(forKey: "mesh_token") ?? ""
        self.studentId = UserDefaults.standard.integer(forKey: "mesh_student_id")
        self.apiKey = (UserDefaults.standard.string(forKey: "openrouter_key") ?? "").trimmingCharacters(in: .whitespacesAndNewlines)

        let savedModel = UserDefaults.standard.string(forKey: "openrouter_model") ?? Self.smartRouterId
        if savedModel == "google/gemini-2.0-flash-exp:free" || savedModel.isEmpty {
            self.modelMode = Self.smartRouterId
        } else {
            self.modelMode = savedModel
        }

        self.currentJoke = Self.schoolJokes.randomElement() ?? Self.schoolJokes[0]
        loadCachedData()
        if homeworks.isEmpty && authToken.isEmpty {
            seedPreviewData()
        }
    }

    func nextJoke() {
        let candidates = Self.schoolJokes.filter { $0 != currentJoke }
        currentJoke = candidates.randomElement() ?? Self.schoolJokes[0]
    }

    func randomExcuse() -> String {
        Self.excuseBank.randomElement() ?? Self.excuseBank[0]
    }

    // Живой статус текущего урока / перемены
    func liveLessonStatusText() -> String {
        let cal = Calendar.current
        let weekday = cal.component(.weekday, from: Date())
        let dayIndex = ((weekday + 5) % 7) + 1
        guard let lessons = scheduleByDay[dayIndex], !lessons.isEmpty else {
            return currentJoke
        }

        let nowMins = cal.component(.hour, from: Date()) * 60 + cal.component(.minute, from: Date())

        for (idx, lesson) in lessons.enumerated() {
            let start = parseMinutes(lesson.startTime)
            let end = parseMinutes(lesson.endTime)
            if start > 0 && end > start {
                if nowMins >= start && nowMins < end {
                    return "\(lesson.subject) · осталось \(end - nowMins) мин"
                }
                if idx > 0 {
                    let prevEnd = parseMinutes(lessons[idx - 1].endTime)
                    if nowMins >= prevEnd && nowMins < start {
                        return "Перемена \(start - nowMins) мин · далее \(lesson.subject)"
                    }
                }
            }
        }
        return currentJoke
    }

    private func parseMinutes(_ hhmm: String) -> Int {
        let parts = hhmm.split(separator: ":").compactMap { Int($0) }
        guard parts.count == 2 else { return 0 }
        return parts[0] * 60 + parts[1]
    }

    // MARK: - Проверка ключа OpenRouter
    func testOpenRouterKey() async -> (ok: Bool, message: String) {
        let key = apiKey.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !key.isEmpty else {
            return (false, "Вставьте API-ключ (начинается с sk-or-...)")
        }

        let testModel = (modelMode == Self.smartRouterId) ? Self.textFastModelId : modelMode
        let res = await rawChatCompletion(
            model: testModel,
            messages: [["role": "user", "content": "Ответь одним словом: Работаю"]],
            maxTokens: 20
        )

        if let text = res.text, !text.isEmpty {
            return (true, "Связка работает! Ответ: \(text)")
        }

        let fallback = await rawChatCompletion(
            model: Self.fallbackFreeModelId,
            messages: [["role": "user", "content": "Ответь одним словом: Работаю"]],
            maxTokens: 20
        )
        if let text = fallback.text, !text.isEmpty {
            return (true, "Ключ рабочий (резервный роутер): \(text)")
        }
        return (false, res.error ?? "Не удалось подключиться к OpenRouter")
    }

    // MARK: - Авторизация МЭШ
    func verifyAndSaveToken(_ token: String) async -> Bool {
        guard let url = URL(string: "https://school.mos.ru/api/family/web/v1/profile") else { return false }
        var req = URLRequest(url: url)
        req.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        req.setValue("familyweb", forHTTPHeaderField: "X-Mes-Subsystem")

        do {
            let (data, resp) = try await URLSession.shared.data(for: req)
            guard (resp as? HTTPURLResponse)?.statusCode == 200,
                  let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
                statusBanner = "Ошибка входа МЭШ"
                return false
            }

            var foundId = 0
            if let children = json["children"] as? [[String: Any]], let first = children.first, let id = first["id"] as? Int {
                foundId = id
            } else if let profile = json["profile"] as? [String: Any], let id = profile["id"] as? Int {
                foundId = id
            }

            self.authToken = token
            self.studentId = foundId
            self.statusBanner = "МЭШ подключен"
            await syncAllAndSolve()
            return true
        } catch {
            statusBanner = "Ошибка сети МЭШ"
            return false
        }
    }

    // MARK: - Решение одного конкретного урока по 1 кнопке
    func solveSingleHomework(id: String) async {
        guard !solvingItemIds.contains(id),
              let idx = homeworks.firstIndex(where: { $0.id == id }) else { return }

        let key = apiKey.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !key.isEmpty else {
            homeworks[idx].solution = "⚠️ Сначала вставьте API-ключ OpenRouter в меню «+»."
            statusBanner = "Нужен ключ ИИ (+)"
            return
        }

        solvingItemIds.insert(id)
        statusBanner = "Решаю: \(homeworks[idx].shortSubject)..."

        let subject = homeworks[idx].subject
        let task = homeworks[idx].task

        let teacherContent = await fetchTeacherAttachmentContent(for: id)
        let bookPages = renderBookPages(subject: subject, taskText: task)
        let combinedImages = Array((teacherContent.images + bookPages).prefix(4))

        let answer = await solveWithSmartRouter(
            subject: subject,
            task: task,
            pageImages: combinedImages,
            attachmentTexts: teacherContent.texts
        )

        if let currentIdx = homeworks.firstIndex(where: { $0.id == id }) {
            homeworks[currentIdx].solution = answer
            homeworks[currentIdx].attachedPageImages = combinedImages
        }

        solvingItemIds.remove(id)
        saveCachedData()

        if solvingItemIds.isEmpty {
            statusBanner = answer.hasPrefix("⚠️") ? "Проверьте настройки ИИ" : "Готово: \(subject)"
        }
        if !answer.hasPrefix("⚠️") {
            ThemeManager.shared.hapticSuccess()
        }
    }

    // MARK: - Полная синхронизация и решение всех уроков
    func syncAllAndSolve() async {
        guard !isSolving else { return }
        guard !authToken.isEmpty, studentId != 0 else {
            statusBanner = "Войдите в МЭШ (+)"
            return
        }

        isSolving = true
        defer { isSolving = false }

        statusBanner = "Обновляю МЭШ..."
        await fetchHomeworksFromMesh()
        await fetchWeekScheduleFromMesh()
        await fetchMarksFromMesh()

        let nowFmt = DateFormatter()
        nowFmt.dateFormat = "HH:mm"
        lastUpdatedText = "обновлено в \(nowFmt.string(from: Date()))"

        guard !apiKey.isEmpty else {
            statusBanner = "Добавьте ключ ИИ (+)"
            saveCachedData()
            return
        }

        for item in homeworks {
            let needsSolve = item.solution.isEmpty || item.isErrorSolution
            let hasTeacherFiles = !(teacherAttachmentsByHwId[item.id]?.isEmpty ?? true)
            if needsSolve && (!item.task.lowercased().contains("не задано") || hasTeacherFiles) {
                await solveSingleHomework(id: item.id)
            }
        }

        saveCachedData()
        statusBanner = "Домашка готова"
    }

    func toggleHomeworkDone(_ id: String) {
        if let idx = homeworks.firstIndex(where: { $0.id == id }) {
            homeworks[idx].isCompleted.toggle()
            saveCachedData()
        }
    }

    // MARK: - Запросы к API school.mos.ru (ДЗ + вложения + расписание + оценки с весами)
    private func fetchHomeworksFromMesh() async {
        let fmt = DateFormatter()
        fmt.dateFormat = "yyyy-MM-dd"
        let fromDate = fmt.string(from: Date())
        let toDate = fmt.string(from: Calendar.current.date(byAdding: .day, value: 4, to: Date()) ?? Date())

        var comps = URLComponents(string: "https://school.mos.ru/api/family/web/v1/homeworks")!
        comps.queryItems = [
            URLQueryItem(name: "from", value: fromDate),
            URLQueryItem(name: "to", value: toDate),
            URLQueryItem(name: "student_id", value: String(studentId))
        ]

        var req = URLRequest(url: comps.url!)
        req.setValue("Bearer \(authToken)", forHTTPHeaderField: "Authorization")
        req.setValue("familyweb", forHTTPHeaderField: "X-Mes-Subsystem")

        guard let (data, resp) = try? await URLSession.shared.data(for: req),
              (resp as? HTTPURLResponse)?.statusCode == 200,
              let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let payload = json["payload"] as? [[String: Any]] else {
            return
        }

        let oldById = Dictionary(uniqueKeysWithValues: homeworks.map { ($0.id, $0) })
        var fetched: [HomeworkItem] = []

        for item in payload {
            let subject = item["subject_name"] as? String ?? "Предмет"
            let rawTask = (item["homework"] as? String ?? item["description"] as? String ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
            let attachments = parseTeacherAttachments(from: item)

            let task: String
            if !rawTask.isEmpty {
                if attachments.isEmpty {
                    task = rawTask
                } else {
                    let names = attachments.map(\.title).joined(separator: ", ")
                    task = "\(rawTask)\n[Файлы учителя: \(names)]"
                }
            } else if !attachments.isEmpty {
                let names = attachments.map(\.title).joined(separator: ", ")
                task = "Выполнить задание из файлов учителя: \(names)"
            } else {
                task = "Не задано"
            }

            let dateStr = String((item["date"] as? String ?? fromDate).prefix(10))
            let isDone = item["is_done"] as? Bool ?? false
            let uid = "\(dateStr)_\(subject)_\(task.prefix(20))"

            if !attachments.isEmpty {
                teacherAttachmentsByHwId[uid] = attachments
            }

            let existing = oldById[uid]
            fetched.append(HomeworkItem(
                id: uid,
                subject: subject,
                task: task,
                dateStr: dateStr,
                solution: existing?.solution ?? "",
                isCompleted: existing?.isCompleted ?? isDone,
                attachedPageImages: existing?.attachedPageImages ?? []
            ))
        }

        if !fetched.isEmpty {
            self.homeworks = fetched
        }
    }

    private func parseTeacherAttachments(from item: [String: Any]) -> [TeacherAttachment] {
        var result: [TeacherAttachment] = []

        func appendEntry(_ dict: [String: Any]) {
            let link = (dict["link"] as? String ??
                        dict["url"] as? String ??
                        dict["download_url"] as? String ??
                        dict["file_url"] as? String ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
            guard !link.isEmpty else { return }

            let title = (dict["title"] as? String ??
                         dict["file_name"] as? String ??
                         dict["name"] as? String ?? "Файл учителя").trimmingCharacters(in: .whitespacesAndNewlines)

            if !result.contains(where: { $0.urlString == link }) {
                result.append(TeacherAttachment(title: title, urlString: link))
            }
        }

        if let materials = item["additional_materials"] as? [[String: Any]] {
            for mat in materials {
                if let subItems = mat["items"] as? [[String: Any]] {
                    for sub in subItems { appendEntry(sub) }
                } else {
                    appendEntry(mat)
                }
            }
        }
        if let directAttachments = item["attachments"] as? [[String: Any]] {
            for att in directAttachments { appendEntry(att) }
        }
        if let directFiles = item["files"] as? [[String: Any]] {
            for f in directFiles { appendEntry(f) }
        }
        return result
    }

    private func fetchTeacherAttachmentContent(for homeworkId: String) async -> (images: [Data], texts: [String]) {
        guard let attachments = teacherAttachmentsByHwId[homeworkId], !attachments.isEmpty else {
            return ([], [])
        }

        var images: [Data] = []
        var texts: [String] = []

        for att in attachments.prefix(4) {
            let fullURLStr: String
            if att.urlString.hasPrefix("http://") || att.urlString.hasPrefix("https://") {
                fullURLStr = att.urlString
            } else if att.urlString.hasPrefix("/") {
                fullURLStr = "https://school.mos.ru\(att.urlString)"
            } else {
                fullURLStr = "https://school.mos.ru/\(att.urlString)"
            }

            guard let url = URL(string: fullURLStr) else { continue }
            var req = URLRequest(url: url)
            req.timeoutInterval = 25
            if let host = url.host?.lowercased(), host.contains("mos.ru"), !authToken.isEmpty {
                req.setValue("Bearer \(authToken)", forHTTPHeaderField: "Authorization")
                req.setValue("familyweb", forHTTPHeaderField: "X-Mes-Subsystem")
            }

            guard let (data, resp) = try? await URLSession.shared.data(for: req),
                  let http = resp as? HTTPURLResponse, (200...299).contains(http.statusCode),
                  !data.isEmpty else {
                continue
            }

            if let pdfDoc = PDFDocument(data: data) {
                var pdfTextParts: [String] = []
                for pIdx in 0..<min(pdfDoc.pageCount, 3) {
                    guard let page = pdfDoc.page(at: pIdx) else { continue }
                    if let pageText = page.string?.trimmingCharacters(in: .whitespacesAndNewlines), !pageText.isEmpty {
                        pdfTextParts.append(pageText)
                    }
                    let thumb = page.thumbnail(of: CGSize(width: 900, height: 1250), for: .mediaBox)
                    if let jpeg = thumb.jpegData(compressionQuality: 0.58) {
                        images.append(jpeg)
                    }
                }
                if !pdfTextParts.isEmpty {
                    texts.append("Файл «\(att.title)»:\n\(pdfTextParts.joined(separator: "\n"))")
                }
            } else if let uiImg = UIImage(data: data) {
                let resized = resizeImageIfNeeded(uiImg, maxDimension: 1200)
                if let jpeg = resized.jpegData(compressionQuality: 0.60) {
                    images.append(jpeg)
                }
            } else if let rawText = String(data: data, encoding: .utf8)?.trimmingCharacters(in: .whitespacesAndNewlines),
                      !rawText.isEmpty, !rawText.hasPrefix("<!DOCTYPE") {
                texts.append("Файл «\(att.title)»:\n\(String(rawText.prefix(3500)))")
            }
        }

        return (images, texts)
    }

    private func resizeImageIfNeeded(_ image: UIImage, maxDimension: CGFloat) -> UIImage {
        let size = image.size
        let maxSide = max(size.width, size.height)
        guard maxSide > maxDimension else { return image }

        let scale = maxDimension / maxSide
        let newSize = CGSize(width: size.width * scale, height: size.height * scale)
        let renderer = UIGraphicsImageRenderer(size: newSize)
        return renderer.image { _ in
            image.draw(in: CGRect(origin: .zero, size: newSize))
        }
    }

    private func fetchWeekScheduleFromMesh() async {
        let cal = Calendar.current
        let today = Date()
        let weekday = cal.component(.weekday, from: today)
        let daysFromMonday = (weekday + 5) % 7
        guard let monday = cal.date(byAdding: .day, value: -daysFromMonday, to: today) else { return }

        let fmt = DateFormatter()
        fmt.dateFormat = "yyyy-MM-dd"

        for dayOffset in 0..<6 {
            guard let dayDate = cal.date(byAdding: .day, value: dayOffset, to: monday) else { continue }
            let dateStr = fmt.string(from: dayDate)

            var comps = URLComponents(string: "https://school.mos.ru/api/family/web/v1/schedule")!
            comps.queryItems = [
                URLQueryItem(name: "student_id", value: String(studentId)),
                URLQueryItem(name: "date", value: dateStr)
            ]

            var req = URLRequest(url: comps.url!)
            req.setValue("Bearer \(authToken)", forHTTPHeaderField: "Authorization")
            req.setValue("familyweb", forHTTPHeaderField: "X-Mes-Subsystem")

            guard let (data, resp) = try? await URLSession.shared.data(for: req),
                  (resp as? HTTPURLResponse)?.statusCode == 200,
                  let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
                  let activities = json["activities"] as? [[String: Any]] else {
                continue
            }

            var lessons: [LessonItem] = []
            var counter = 1
            for act in activities where (act["type"] as? String) == "LESSON" {
                let lessonObj = act["lesson"] as? [String: Any] ?? [:]
                let subject = lessonObj["subject_name"] as? String ?? act["title"] as? String ?? "Урок"
                let begin = act["begin_time"] as? String ?? ""
                let end = act["end_time"] as? String ?? ""
                let room = act["room_number"] as? String ?? "-"
                let teacher = lessonObj["teacher"] as? String ?? ""

                lessons.append(LessonItem(
                    id: "\(dayOffset + 1)_\(counter)",
                    number: counter,
                    subject: subject,
                    startTime: begin,
                    endTime: end,
                    room: room,
                    teacher: teacher
                ))
                counter += 1
            }

            if !lessons.isEmpty {
                scheduleByDay[dayOffset + 1] = lessons
            }
        }
    }

    private func fetchMarksFromMesh() async {
        let fmt = DateFormatter()
        fmt.dateFormat = "yyyy-MM-dd"
        let toDate = fmt.string(from: Date())
        let fromDate = fmt.string(from: Calendar.current.date(byAdding: .day, value: -75, to: Date()) ?? Date())

        var comps = URLComponents(string: "https://school.mos.ru/api/family/web/v1/marks")!
        comps.queryItems = [
            URLQueryItem(name: "student_id", value: String(studentId)),
            URLQueryItem(name: "from", value: fromDate),
            URLQueryItem(name: "to", value: toDate)
        ]

        var req = URLRequest(url: comps.url!)
        req.setValue("Bearer \(authToken)", forHTTPHeaderField: "Authorization")
        req.setValue("familyweb", forHTTPHeaderField: "X-Mes-Subsystem")

        guard let (data, resp) = try? await URLSession.shared.data(for: req),
              (resp as? HTTPURLResponse)?.statusCode == 200,
              let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let payload = json["payload"] as? [[String: Any]] else {
            return
        }

        var loaded: [MarkItem] = []
        for (idx, item) in payload.enumerated() {
            let subject = item["subject_name"] as? String ?? "Предмет"
            let val = item["value"] as? Int ?? 5
            let weight = max(1, item["weight"] as? Int ?? 1)
            let dateStr = String((item["date"] as? String ?? toDate).prefix(10))
            let control = item["control_form_name"] as? String ?? (item["comment"] as? String ?? "")
            loaded.append(MarkItem(
                id: "m_\(idx)_\(dateStr)",
                subject: subject,
                value: val,
                weight: weight,
                dateStr: dateStr,
                comment: control
            ))
        }

        if !loaded.isEmpty {
            self.marks = loaded
        }
    }

    // MARK: - Работа с PDF-учебниками (быстрое сжатие для LTE)
    func addTextbook(subject: String, pageOffset: Int, sourceURL: URL) {
        guard sourceURL.startAccessingSecurityScopedResource() else { return }
        defer { sourceURL.stopAccessingSecurityScopedResource() }

        let fileName = UUID().uuidString + ".pdf"
        let dest = docsDir.appendingPathComponent(fileName)

        do {
            try FileManager.default.copyItem(at: sourceURL, to: dest)
            textbooks.removeAll { $0.subject.lowercased() == subject.lowercased() }
            textbooks.append(TextbookInfo(subject: subject.trimmingCharacters(in: .whitespaces), fileName: fileName, pageOffset: pageOffset))
            saveCachedData()
        } catch {
            statusBanner = "Ошибка сохранения PDF"
        }
    }

    func removeTextbook(_ book: TextbookInfo) {
        try? FileManager.default.removeItem(at: docsDir.appendingPathComponent(book.fileName))
        textbooks.removeAll { $0.id == book.id }
        saveCachedData()
    }

    private func renderBookPages(subject: String, taskText: String) -> [Data] {
        guard let book = textbooks.first(where: {
            subject.lowercased().contains($0.subject.lowercased()) ||
            $0.subject.lowercased().contains(subject.lowercased())
        }) else {
            return []
        }

        let pattern = #"(?:стр\.?|с\.|страниц[аы]?)\s*(\d+)"#
        guard let regex = try? NSRegularExpression(pattern: pattern, options: .caseInsensitive),
              let match = regex.firstMatch(in: taskText, range: NSRange(taskText.startIndex..., in: taskText)),
              let range = Range(match.range(at: 1), in: taskText),
              let bookPage = Int(taskText[range]) else {
            return []
        }

        let pdfURL = docsDir.appendingPathComponent(book.fileName)
        guard let doc = PDFDocument(url: pdfURL) else { return [] }

        let startIdx = max(0, bookPage + book.pageOffset - 1)
        var result: [Data] = []

        for idx in startIdx..<min(startIdx + 2, doc.pageCount) {
            if let page = doc.page(at: idx) {
                let img = page.thumbnail(of: CGSize(width: 900, height: 1250), for: .mediaBox)
                if let jpeg = img.jpegData(compressionQuality: 0.58) {
                    result.append(jpeg)
                }
            }
        }
        return result
    }

    // MARK: - Умный быстрый роутинг OpenRouter (DeepSeek V3 + Qwen 2.5 VL 72B)
    private func solveWithSmartRouter(subject: String, task: String, pageImages: [Data], attachmentTexts: [String]) async -> String {
        let extraTextBlock = attachmentTexts.isEmpty
            ? ""
            : "\n\nМатериалы учителя:\n\(attachmentTexts.joined(separator: "\n---\n"))"

        let prompt = """
        Выполни домашнее задание МАКСИМАЛЬНО КРАТКО, строго по шаблону и БЕЗ каких-либо обоснований, правил, вступлений и пояснений.
        Предмет: \(subject)
        Задание: \(task)\(extraTextBlock)

        Правила оформления:
        1. Никаких приветствий, комментариев, объяснений «почему так» и теории. Только чистое решение для переписывания в тетрадь.
        2. Если приложены фото/файлы учителя или страницы учебника — выполни каждое задание с них.
        3. Шаблон для математики, алгебры, геометрии, физики и химии (строго для каждого номера/примера):
           **№ / Пример**
           Решение: (по действиям 1) ... 2) ... или вычислениями в строку, без слов и обоснований)
           Ответ: (итоговый результат)
        4. Шаблон для русского и иностранных языков: сразу готовый исправленный текст / слова со вставленными буквами и знаками / перевод или заполненные пропуски.
        5. Шаблон для устных предметов (история, география, биология, литература, обществознание): строго «Пункт / вопрос — краткий ответ в 1–2 предложения».
        """

        if !pageImages.isEmpty {
            let visionModel = (modelMode == Self.smartRouterId) ? Self.visionSmartModelId : modelMode
            var content: [[String: Any]] = [["type": "text", "text": prompt]]
            for imgData in pageImages {
                content.append([
                    "type": "image_url",
                    "image_url": ["url": "data:image/jpeg;base64,\(imgData.base64EncodedString())"]
                ])
            }
            let visionMessages: [[String: Any]] = [["role": "user", "content": content]]

            let first = await rawChatCompletion(model: visionModel, messages: visionMessages, maxTokens: 950)
            if let okText = first.text, !okText.isEmpty { return okText }

            let second = await rawChatCompletion(model: Self.fallbackFreeModelId, messages: visionMessages, maxTokens: 950)
            if let okText = second.text, !okText.isEmpty { return okText }

            // Откат на текстовую модель, если визуальная модель временно перегружена
            let textFallback = await rawChatCompletion(
                model: Self.textFastModelId,
                messages: [["role": "user", "content": prompt]],
                maxTokens: 900
            )
            if let okText = textFallback.text, !okText.isEmpty { return okText }
            return "⚠️ \(first.error ?? "Модель не ответила. Нажмите «Перерешать».")"
        } else {
            let textModel = (modelMode == Self.smartRouterId) ? Self.textFastModelId : modelMode
            let textMessages: [[String: Any]] = [["role": "user", "content": prompt]]

            let first = await rawChatCompletion(model: textModel, messages: textMessages, maxTokens: 900)
            if let okText = first.text, !okText.isEmpty { return okText }

            let fallback = await rawChatCompletion(model: Self.fallbackFreeModelId, messages: textMessages, maxTokens: 900)
            if let okText = fallback.text, !okText.isEmpty { return okText }

            return "⚠️ \(first.error ?? "Модель не ответила. Нажмите «Перерешать».")"
        }
    }

    private func rawChatCompletion(model: String, messages: [[String: Any]], maxTokens: Int) async -> (text: String?, error: String?) {
        guard let url = URL(string: "https://openrouter.ai/api/v1/chat/completions") else {
            return (nil, "Неверный URL")
        }

        let key = apiKey.trimmingCharacters(in: .whitespacesAndNewlines)
        let payload: [String: Any] = [
            "model": model,
            "messages": messages,
            "max_tokens": maxTokens,
            "temperature": 0.2,
            "reasoning": ["effort": "none"]
        ]

        var req = URLRequest(url: url)
        req.httpMethod = "POST"
        req.setValue("Bearer \(key)", forHTTPHeaderField: "Authorization")
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        req.setValue("https://github.com", forHTTPHeaderField: "HTTP-Referer")
        req.setValue("MeshSolver iOS", forHTTPHeaderField: "X-Title")
        req.timeoutInterval = 45
        req.httpBody = try? JSONSerialization.data(withJSONObject: payload)

        do {
            let (data, resp) = try await URLSession.shared.data(for: req)
            let code = (resp as? HTTPURLResponse)?.statusCode ?? 0

            if let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any] {
                if let choices = json["choices"] as? [[String: Any]],
                   let msg = choices.first?["message"] as? [String: Any],
                   let content = msg["content"] as? String {
                    let clean = content.trimmingCharacters(in: .whitespacesAndNewlines)
                    if !clean.isEmpty { return (clean, nil) }
                }
                if let err = json["error"] as? [String: Any],
                   let msg = err["message"] as? String {
                    return (nil, "OpenRouter (\(code)): \(msg)")
                }
            }
            return (nil, "Пустой ответ (HTTP \(code))")
        } catch {
            return (nil, "Сеть: \(error.localizedDescription)")
        }
    }

    func sendAssistantMessage(_ userText: String) async {
        let trimmed = userText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }

        chatMessages.append(ChatMessage(isUser: true, text: trimmed))
        isAssistantThinking = true
        defer { isAssistantThinking = false }

        let key = apiKey.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !key.isEmpty else {
            chatMessages.append(ChatMessage(isUser: false, text: "Добавьте API-ключ OpenRouter через кнопку «+» на главном экране."))
            return
        }

        let hwSummary = homeworks.map { "• \($0.subject) (\($0.dueLabel)): \($0.task)" }.joined(separator: "\n")
        let systemPrompt = """
        Ты быстрый школьный ассистент. Отвечай кратко, по делу и без воды.
        Если просят решить пример — строго по шаблону: Пример -> Решение (по действиям или в строку) -> Ответ.
        Текущие ДЗ ученика:
        \(hwSummary.isEmpty ? "Заданий пока нет." : hwSummary)
        """

        var messagesPayload: [[String: Any]] = [
            ["role": "system", "content": systemPrompt]
        ]
        for msg in chatMessages.suffix(8) {
            messagesPayload.append(["role": msg.isUser ? "user" : "assistant", "content": msg.text])
        }

        let activeChatModel = (modelMode == Self.smartRouterId) ? Self.textFastModelId : modelMode
        let res = await rawChatCompletion(model: activeChatModel, messages: messagesPayload, maxTokens: 700)
        if let reply = res.text {
            chatMessages.append(ChatMessage(isUser: false, text: reply))
            return
        }

        let fallback = await rawChatCompletion(model: Self.fallbackFreeModelId, messages: messagesPayload, maxTokens: 700)
        if let reply = fallback.text {
            chatMessages.append(ChatMessage(isUser: false, text: reply))
        } else {
            chatMessages.append(ChatMessage(isUser: false, text: res.error ?? "Не удалось получить ответ."))
        }
    }

    // MARK: - Локальное кэширование
    private func saveCachedData() {
        if let hwData = try? JSONEncoder().encode(homeworks) {
            try? hwData.write(to: docsDir.appendingPathComponent("hw_cache.json"))
        }
        if let attData = try? JSONEncoder().encode(teacherAttachmentsByHwId) {
            try? attData.write(to: docsDir.appendingPathComponent("teacher_att_cache.json"))
        }
        if let schData = try? JSONEncoder().encode(scheduleByDay) {
            try? schData.write(to: docsDir.appendingPathComponent("sch_cache.json"))
        }
        if let mData = try? JSONEncoder().encode(marks) {
            try? mData.write(to: docsDir.appendingPathComponent("marks_cache.json"))
        }
        if let tbData = try? JSONEncoder().encode(textbooks) {
            UserDefaults.standard.set(tbData, forKey: "saved_textbooks")
        }
    }

    private func loadCachedData() {
        if let data = try? Data(contentsOf: docsDir.appendingPathComponent("hw_cache.json")),
           let decoded = try? JSONDecoder().decode([HomeworkItem].self, from: data) {
            homeworks = decoded
        }
        if let data = try? Data(contentsOf: docsDir.appendingPathComponent("teacher_att_cache.json")),
           let decoded = try? JSONDecoder().decode([String: [TeacherAttachment]].self, from: data) {
            teacherAttachmentsByHwId = decoded
        }
        if let data = try? Data(contentsOf: docsDir.appendingPathComponent("sch_cache.json")),
           let decoded = try? JSONDecoder().decode([Int: [LessonItem]].self, from: data) {
            scheduleByDay = decoded
        }
        if let data = try? Data(contentsOf: docsDir.appendingPathComponent("marks_cache.json")),
           let decoded = try? JSONDecoder().decode([MarkItem].self, from: data) {
            marks = decoded
        }
        if let data = UserDefaults.standard.data(forKey: "saved_textbooks"),
           let decoded = try? JSONDecoder().decode([TextbookInfo].self, from: data) {
            textbooks = decoded
        }
    }

    private func seedPreviewData() {
        let fmt = DateFormatter()
        fmt.dateFormat = "yyyy-MM-dd"
        let inTwoDays = fmt.string(from: Calendar.current.date(byAdding: .day, value: 2, to: Date()) ?? Date())

        homeworks = [
            HomeworkItem(
                id: "demo_1",
                subject: "Математика",
                task: "№ 412: вычислить (3,5 + 2,1) * 4 - 1,4",
                dateStr: inTwoDays,
                solution: "",
                isCompleted: false,
                attachedPageImages: []
            ),
            HomeworkItem(
                id: "demo_2",
                subject: "Русский язык",
                task: "стр. 114, упр. 205 — выписать предложения с причастными оборотами.",
                dateStr: inTwoDays,
                solution: "",
                isCompleted: false,
                attachedPageImages: []
            )
        ]

        scheduleByDay[3] = [
            LessonItem(id: "s1", number: 1, subject: "Информатика", startTime: "8:15", endTime: "8:55", room: "304", teacher: "Дмитрий Александрович"),
            LessonItem(id: "s2", number: 2, subject: "Математика", startTime: "9:10", endTime: "9:50", room: "212", teacher: "Екатерина Сергеевна"),
            LessonItem(id: "s3", number: 3, subject: "Русский язык", startTime: "10:05", endTime: "10:45", room: "108", teacher: "Татьяна Демьяновна")
        ]

        marks = [
            MarkItem(id: "m1", subject: "Математика", value: 5, weight: 2, dateStr: inTwoDays, comment: "Контрольная работа"),
            MarkItem(id: "m2", subject: "Математика", value: 4, weight: 1, dateStr: inTwoDays, comment: "Самостоятельная"),
            MarkItem(id: "m3", subject: "Англ. яз.", value: 5, weight: 1, dateStr: inTwoDays, comment: "Устный ответ"),
            MarkItem(id: "m4", subject: "Англ. яз.", value: 4, weight: 2, dateStr: inTwoDays, comment: "Тест")
        ]
    }
}
