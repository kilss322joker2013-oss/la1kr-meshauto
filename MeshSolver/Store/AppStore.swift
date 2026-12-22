import Foundation
import SwiftUI

@MainActor
final class AppStore: ObservableObject {
    private static let themeKey = "ms_theme_v2"
    private static let aiKey = "ms_ai_v2"
    private static let hwKey = "ms_hw_v2"
    private static let lessonsKey = "ms_lessons_v2"
    private static let gradesKey = "ms_grades_v2"
    private static let chatKey = "ms_chat_v2"
    static let meshTokenAccount = "mesh_auth_token"

    @Published var selectedTab: MainTab = .wall
    @Published var tabDirection: Int = 1
    @Published var isTabBlurring: Bool = false
    @Published var canvasWarpBoost: Double = 0

    @Published var homeworkFilter: HomeworkFilter = .tomorrow
    @Published var selectedWeekDay: WeekDay = AppStore.todayWeekDay()
    @Published var gradesSubTab: GradesSubTab = .all
    @Published var selectedGradeDay: WeekDay? = nil
    @Published var gradeThresholdFive: Double = 4.50

    @Published var showAddHomework: Bool = false
    @Published var editingHomework: HomeworkItem? = nil
    @Published var selectedHomework: HomeworkItem? = nil
    @Published var showAssistant: Bool = false
    @Published var showMeshLogin: Bool = false
    @Published var showCdzSolver: Bool = false

    @Published var isSyncingMesh: Bool = false
    @Published var meshConnected: Bool = false
    @Published var lastMeshSyncAt: Date? = nil {
        didSet {
            if let date = lastMeshSyncAt {
                UserDefaults.standard.set(date.timeIntervalSince1970, forKey: "ms_last_mesh_sync_v1")
            } else {
                UserDefaults.standard.removeObject(forKey: "ms_last_mesh_sync_v1")
            }
        }
    }
    @Published var lastMeshSummary: String? = nil
    @Published var lastMeshError: String? = nil
    @Published var isBatchSolving: Bool = false
    @Published var isAssistantThinking: Bool = false
    @Published var isImportingTextbook: Bool = false
    @Published var solvingIDs: Set<UUID> = []
    @Published var lastSparkID: UUID? = nil
    @Published var statusToast: String? = nil
    @Published var excuseIndex: Int = 0
    private var meshAutoSyncTask: Task<Void, Never>? = nil

    @Published var theme: ThemeConfig {
        didSet { save(theme, for: Self.themeKey) }
    }
    @Published var aiConfig: AIConfig {
        didSet { save(aiConfig, for: Self.aiKey) }
    }
    @Published var homework: [HomeworkItem] {
        didSet { save(homework, for: Self.hwKey) }
    }
    @Published var lessons: [LessonItem] {
        didSet { save(lessons, for: Self.lessonsKey) }
    }
    @Published var grades: [GradeItem] {
        didSet { save(grades, for: Self.gradesKey) }
    }
    private static let chatThreadsKey = "ms_chat_threads_v1"
    private static let activeChatIDKey = "ms_active_chat_id_v1"

    @Published var chatThreads: [ChatThread] {
        didSet { save(chatThreads, for: Self.chatThreadsKey) }
    }
    @Published var activeChatID: UUID {
        didSet { UserDefaults.standard.set(activeChatID.uuidString, forKey: Self.activeChatIDKey) }
    }

    var chatMessages: [ChatMessage] {
        get {
            chatThreads.first(where: { $0.id == activeChatID })?.messages ?? []
        }
        set {
            if let idx = chatThreads.firstIndex(where: { $0.id == activeChatID }) {
                chatThreads[idx].messages = newValue
                chatThreads[idx].updatedAt = Date()
            } else {
                let thread = ChatThread(id: activeChatID, title: "Чат 1", messages: newValue)
                chatThreads.insert(thread, at: 0)
            }
        }
    }

    @Published var textbooks: [TextbookDoc] = []
    @Published var textbookChunks: [TextbookChunk] = []

    init() {
        self.theme = Self.load(for: Self.themeKey) ?? ThemeConfig()
        self.aiConfig = Self.load(for: Self.aiKey) ?? AIConfig()
        self.homework = Self.load(for: Self.hwKey)
            ?? SampleData.homework()
        self.lessons = Self.load(for: Self.lessonsKey)
            ?? SampleData.lessons()
        self.grades = Self.load(for: Self.gradesKey)
            ?? SampleData.grades()

        let threads: [ChatThread]
        let loadedThreads: [ChatThread]? = Self.load(for: Self.chatThreadsKey)
        if let loadedThreads, !loadedThreads.isEmpty {
            threads = loadedThreads
        } else {
            let legacyMessages: [ChatMessage] = Self.load(for: Self.chatKey) ?? []
            let firstTitle = legacyMessages.first(where: { $0.isUser })
                .map { String($0.text.prefix(28)) } ?? "Новый чат"
            threads = [ChatThread(title: firstTitle, messages: legacyMessages)]
        }

        self.chatThreads = threads
        if let savedIDStr = UserDefaults.standard.string(forKey: Self.activeChatIDKey),
           let savedID = UUID(uuidString: savedIDStr),
           threads.contains(where: { $0.id == savedID }) {
            self.activeChatID = savedID
        } else {
            self.activeChatID = threads[0].id
        }

        self.textbooks = TextbookService.loadDocs()
        self.textbookChunks = TextbookService.loadChunks()
        self.meshConnected = KeychainHelper.hasKey(
            for: Self.meshTokenAccount
        )
        let savedSync = UserDefaults.standard.double(forKey: "ms_last_mesh_sync_v1")
        if savedSync > 0 {
            self.lastMeshSyncAt = Date(timeIntervalSince1970: savedSync)
        }
    }

    // MARK: - Навигация и эффекты

    func selectTab(_ tab: MainTab) {
        guard tab != selectedTab else { return }
        tabDirection = tab.index >= selectedTab.index ? 1 : -1
        let speed = max(0.4, theme.animSpeed)
        isTabBlurring = true
        canvasWarpBoost = 1.0

        withAnimation(.spring(response: 0.36 / speed, dampingFraction: 0.84)) {
            selectedTab = tab
        }

        Task {
            try? await Task.sleep(nanoseconds: UInt64(180_000_000 / speed))
            withAnimation(.easeOut(duration: 0.22 / speed)) {
                isTabBlurring = false
            }
            try? await Task.sleep(nanoseconds: UInt64(240_000_000 / speed))
            withAnimation(.easeOut(duration: 0.35)) {
                canvasWarpBoost = 0
            }
        }
    }

    func showToast(_ text: String) {
        statusToast = text
        Task {
            try? await Task.sleep(nanoseconds: 2_600_000_000)
            if statusToast == text {
                statusToast = nil
            }
        }
    }

    func resetTheme() {
        withAnimation(.spring(response: 0.35, dampingFraction: 0.82)) {
            theme = ThemeConfig()
        }
        showToast("Стиль сброшен")
    }

    func nextExcuse() -> String {
        let list = SampleData.excuses
        let item = list[excuseIndex % list.count]
        excuseIndex += 1
        return item
    }

    // MARK: - МЭШ (хук под реальный клиент)

    func triggerMeshSync() {
        guard !isSyncingMesh else { return }
        if !meshConnected {
            showMeshLogin = true
            return
        }
        Task {
            await performMeshSync(silent: false)
        }
    }

    func startMeshAutoSync() {
        guard meshAutoSyncTask == nil else { return }
        meshAutoSyncTask = Task { [weak self] in
            while !Task.isCancelled {
                guard let self else { break }
                if self.meshConnected && !self.isSyncingMesh {
                    let needsSync: Bool
                    if let last = self.lastMeshSyncAt {
                        needsSync = Date().timeIntervalSince(last) >= 120
                    } else {
                        needsSync = true
                    }
                    if needsSync {
                        await self.performMeshSync(silent: true)
                    }
                }
                try? await Task.sleep(nanoseconds: 120_000_000_000)
            }
        }
    }

    func stopMeshAutoSync() {
        meshAutoSyncTask?.cancel()
        meshAutoSyncTask = nil
    }

    private func performMeshSync(silent: Bool) async {
        guard !isSyncingMesh else { return }
        let token = meshToken()
        let cookies = meshCookies()
        guard !token.isEmpty || !cookies.isEmpty else {
            meshConnected = false
            if !silent { showMeshLogin = true }
            return
        }

        isSyncingMesh = true
        defer { isSyncingMesh = false }

        do {
            let snapshot = try await MeshService.syncFromAPI(
                token: token,
                cookies: cookies
            )
            applyMeshSnapshot(
                homework: snapshot.homework,
                lessons: snapshot.lessons,
                grades: snapshot.grades,
                notify: !silent
            )
            lastMeshSyncAt = Date()
            lastMeshError = nil
            let summary = "ДЗ: \(snapshot.homework.count) · Уроки: \(snapshot.lessons.count) · Оценки: \(snapshot.grades.count)"
            lastMeshSummary = summary
            if !silent {
                showToast("МЭШ обновлён · \(summary)")
            }
        } catch MeshSyncError.unauthorized {
            meshConnected = false
            saveMeshToken("")
            let msg = MeshSyncError.unauthorized.localizedDescription
            lastMeshError = msg
            if !silent {
                showToast(msg)
            }
        } catch {
            lastMeshError = error.localizedDescription
            if !silent {
                showToast(error.localizedDescription)
            }
        }
    }

    func applyMeshSnapshot(
        homework incomingHomework: [HomeworkItem],
        lessons incomingLessons: [LessonItem],
        grades incomingGrades: [GradeItem],
        notify: Bool = true
    ) {
        if !incomingHomework.isEmpty {
            let cal = Calendar.current
            func mergeKey(_ item: HomeworkItem) -> String {
                let day = cal.startOfDay(for: item.dueDate).timeIntervalSince1970
                let sub = item.subject.lowercased().trimmingCharacters(in: .whitespacesAndNewlines)
                let txt = item.text.lowercased().trimmingCharacters(in: .whitespacesAndNewlines)
                return "\(sub)|\(Int(day))|\(txt)"
            }

            var existingByKey: [String: HomeworkItem] = [:]
            for old in self.homework {
                existingByKey[mergeKey(old)] = old
            }

            var merged: [HomeworkItem] = []
            var seenKeys: Set<String> = []
            for var item in incomingHomework {
                let key = mergeKey(item)
                seenKeys.insert(key)
                if let old = existingByKey[key] {
                    item.id = old.id
                    item.solution = old.solution
                    item.cheatSheet = old.cheatSheet
                    item.isImportant = old.isImportant
                    item.attachmentName = old.attachmentName ?? item.attachmentName
                    item.isSolved = item.isSolved || old.isSolved
                }
                merged.append(item)
            }

            // Сохраняем локальные актуальные ДЗ, которых нет в ответе МЭШ
            let todayStart = cal.startOfDay(for: Date())
            for old in self.homework {
                let key = mergeKey(old)
                if !seenKeys.contains(key),
                   (old.solution != nil || old.dueDate >= todayStart) {
                    merged.append(old)
                }
            }
            self.homework = merged
        }
        if !incomingLessons.isEmpty { self.lessons = incomingLessons }
        if !incomingGrades.isEmpty { self.grades = incomingGrades }
        self.meshConnected = true
        if notify {
            showToast("Данные МЭШ обновлены")
        }
    }

    func saveMeshToken(_ token: String) {
        KeychainHelper.save(token, for: Self.meshTokenAccount)
        meshConnected = !token.trimmingCharacters(in: .whitespaces).isEmpty
    }

    func meshToken() -> String {
        KeychainHelper.load(for: Self.meshTokenAccount)
    }

    func saveMeshCookies(_ cookies: String) {
        KeychainHelper.save(cookies, for: "mesh_auth_cookies")
    }

    func meshCookies() -> String {
        KeychainHelper.load(for: "mesh_auth_cookies")
    }

    // MARK: - ДЗ и авторешение

    var solvedCount: Int {
        homework.filter { $0.isSolved }.count
    }

    func activeDrops() -> [HomeworkItem] {
        homework
            .filter { !$0.isSolved && $0.isDueTomorrow }
            .sorted { $0.dueDate < $1.dueDate }
    }

    func unsolvedControlWorks() -> [HomeworkItem] {
        homework
            .filter { !$0.isSolved && $0.isControlWork }
            .sorted { $0.dueDate < $1.dueDate }
    }

    func filteredHomework() -> [HomeworkItem] {
        let bySolvedAndDate = homework.sorted { a, b in
            if a.isSolved != b.isSolved {
                return !a.isSolved
            }
            return a.dueDate < b.dueDate
        }
        switch homeworkFilter {
        case .tomorrow:
            return bySolvedAndDate.filter { $0.isDueTomorrow }
        case .control:
            return bySolvedAndDate.filter { $0.isControlWork }
        case .active:
            return bySolvedAndDate.filter { !$0.isSolved }
        case .all:
            return bySolvedAndDate
        case .done:
            return homework
                .filter { $0.isSolved }
                .sorted { $0.dueDate < $1.dueDate }
        }
    }

    func saveHomework(_ item: HomeworkItem) {
        if let idx = homework.firstIndex(where: { $0.id == item.id }) {
            homework[idx] = item
        } else {
            homework.insert(item, at: 0)
        }
    }

    func deleteHomework(id: UUID) {
        homework.removeAll { $0.id == id }
        if selectedHomework?.id == id { selectedHomework = nil }
    }

    func toggleSolved(id: UUID) {
        guard let idx = homework.firstIndex(where: { $0.id == id }) else {
            return
        }
        homework[idx].isSolved.toggle()
        if selectedHomework?.id == id {
            selectedHomework = homework[idx]
        }
    }

    func solveSingle(_ item: HomeworkItem) async {
        guard !solvingIDs.contains(item.id) else { return }
        let hasPrimary = hasAPIKey(for: aiConfig.activeProvider)
        let hasFallback = aiConfig.fallbackProvider.map { hasAPIKey(for: $0) } ?? false
        guard hasPrimary || hasFallback else {
            showToast("Добавь ключ \(aiConfig.activeProvider.rawValue) в Стиле")
            return
        }

        solvingIDs.insert(item.id)
        defer { solvingIDs.remove(item.id) }

        let context = TextbookService.searchContext(
            for: item.text,
            subject: item.subject,
            chunks: textbookChunks
        )

        do {
            let res = try await AIService.solveHomework(
                subject: item.subject,
                taskText: item.text,
                textbookContext: context,
                config: aiConfig
            )
            if let idx = homework.firstIndex(where: { $0.id == item.id }) {
                homework[idx].isSolved = true
                homework[idx].solution = res.solution
                homework[idx].cheatSheet = res.cheatSheet
                lastSparkID = item.id
                if selectedHomework?.id == item.id {
                    selectedHomework = homework[idx]
                }
            }
            showToast("Решено · \(item.shortSubject)")
        } catch {
            showToast(error.localizedDescription)
        }
    }

    func solveAllFiltered() {
        guard !isBatchSolving else { return }
        let targets = filteredHomework().filter { !$0.isSolved }
        guard !targets.isEmpty else {
            showToast("Всё уже решено")
            return
        }
        isBatchSolving = true
        Task {
            defer { isBatchSolving = false }
            for item in targets {
                await solveSingle(item)
                try? await Task.sleep(nanoseconds: 1_800_000_000)
            }
        }
    }

    // MARK: - Ассистент

    func createNewChat() {
        let nextNum = chatThreads.count + 1
        let thread = ChatThread(title: "Чат \(nextNum)", messages: [])
        chatThreads.insert(thread, at: 0)
        activeChatID = thread.id
    }

    func selectChat(_ id: UUID) {
        guard chatThreads.contains(where: { $0.id == id }) else { return }
        activeChatID = id
    }

    func deleteChat(id: UUID) {
        chatThreads.removeAll { $0.id == id }
        if chatThreads.isEmpty {
            let fresh = ChatThread(title: "Новый чат", messages: [])
            chatThreads = [fresh]
            activeChatID = fresh.id
        } else if activeChatID == id {
            activeChatID = chatThreads[0].id
        }
    }

    func clearChat() {
        chatMessages = []
    }

    func sendAssistantMessage(_ raw: String) {
        let text = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty, !isAssistantThinking else { return }

        let targetChatID = activeChatID
        if let idx = chatThreads.firstIndex(where: { $0.id == targetChatID }) {
            let wasEmpty = !chatThreads[idx].messages.contains(where: { $0.isUser })
            chatThreads[idx].messages.append(ChatMessage(isUser: true, text: text))
            if wasEmpty {
                let short = text.count > 26 ? String(text.prefix(26)) + "…" : text
                chatThreads[idx].title = short
            }
            chatThreads[idx].updatedAt = Date()
        } else {
            let short = text.count > 26 ? String(text.prefix(26)) + "…" : text
            let thread = ChatThread(id: targetChatID, title: short, messages: [ChatMessage(isUser: true, text: text)])
            chatThreads.insert(thread, at: 0)
        }

        isAssistantThinking = true

        let recentMessages = chatThreads
            .first(where: { $0.id == targetChatID })?.messages ?? []
        let recent = recentMessages
            .filter { $0.modelLabel != "Ошибка" }
            .suffix(8)
            .map {
                ChatPayloadMessage(
                    role: $0.isUser ? "user" : "assistant",
                    content: $0.text
                )
            }
        let sys = "Ты умный школьный ассистент MeshSolver. "
            + "Активных ДЗ: \(activeDrops().count). "
            + "Отвечай кратко, по делу и по-русски."

        Task {
            defer { isAssistantThinking = false }
            do {
                let res = try await AIService.sendChat(
                    messages: Array(recent),
                    systemPrompt: sys,
                    config: aiConfig
                )
                let reply = ChatMessage(
                    isUser: false,
                    text: res.text,
                    modelLabel: res.modelUsed
                )
                if let idx = chatThreads.firstIndex(where: { $0.id == targetChatID }) {
                    chatThreads[idx].messages.append(reply)
                    chatThreads[idx].updatedAt = Date()
                }
            } catch {
                let errMsg = ChatMessage(
                    isUser: false,
                    text: error.localizedDescription,
                    modelLabel: "Ошибка"
                )
                if let idx = chatThreads.firstIndex(where: { $0.id == targetChatID }) {
                    chatThreads[idx].messages.append(errMsg)
                    chatThreads[idx].updatedAt = Date()
                }
            }
        }
    }

    // MARK: - Учебники и ключи

    func importTextbook(url: URL, subject: String, title: String) {
        guard !isImportingTextbook else { return }
        isImportingTextbook = true
        Task {
            defer { isImportingTextbook = false }
            do {
                let res = try await TextbookService.importFile(
                    url: url,
                    subject: subject,
                    title: title
                )
                textbooks.insert(res.doc, at: 0)
                textbookChunks.append(contentsOf: res.chunks)
                TextbookService.saveDocs(textbooks)
                TextbookService.saveChunks(textbookChunks)
                showToast("Добавлен: \(res.doc.title)")
            } catch {
                showToast(error.localizedDescription)
            }
        }
    }

    func deleteTextbook(id: UUID) {
        textbooks.removeAll { $0.id == id }
        textbookChunks.removeAll { $0.docID == id }
        TextbookService.saveDocs(textbooks)
        TextbookService.saveChunks(textbookChunks)
    }

    func apiKey(for provider: AIProvider) -> String {
        KeychainHelper.load(for: KeychainHelper.keyAccount(for: provider))
    }

    func saveAPIKey(_ key: String, for provider: AIProvider) {
        KeychainHelper.save(key, for: KeychainHelper.keyAccount(for: provider))
        objectWillChange.send()
    }

    func hasAPIKey(for provider: AIProvider) -> Bool {
        KeychainHelper.hasKey(for: KeychainHelper.keyAccount(for: provider))
    }

    // MARK: - Уроки и оценки

    static func todayWeekDay() -> WeekDay {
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

    func lessons(for day: WeekDay) -> [LessonItem] {
        lessons
            .filter { $0.day == day }
            .sorted { $0.number < $1.number }
    }

    func currentLessonInfo(now: Date = Date()) -> (LessonItem?, Int) {
        let cal = Calendar.current
        let mins = cal.component(.hour, from: now) * 60
            + cal.component(.minute, from: now)
        let today = lessons(for: Self.todayWeekDay())
        if let active = today.first(where: {
            mins >= $0.startMinutes && mins < $0.endMinutes
        }) {
            return (active, active.endMinutes - mins)
        }
        return (nil, 0)
    }

    func gradeSubjects() -> [String] {
        let set = Set(grades.map { $0.subject })
        return set.sorted()
    }

    func weightedAverage(for items: [GradeItem]) -> Double {
        let sumW = items.reduce(0) { $0 + $1.weight }
        guard sumW > 0 else { return 0 }
        let sumVW = items.reduce(0) { $0 + $1.value * $1.weight }
        return Double(sumVW) / Double(sumW)
    }

    func overallAverage() -> Double {
        weightedAverage(for: grades)
    }

    func gradesNeededForFive(items: [GradeItem], weight: Int = 1) -> Int {
        guard !items.isEmpty else { return 0 }
        if weightedAverage(for: items) >= gradeThresholdFive { return 0 }
        let sumW = items.reduce(0) { $0 + $1.weight }
        let sumVW = items.reduce(0) { $0 + $1.value * $1.weight }
        for n in 1...50 {
            let avg = Double(sumVW + n * 5 * weight)
                / Double(sumW + n * weight)
            if avg >= gradeThresholdFive - 0.0001 { return n }
        }
        return 0
    }

    // MARK: - Хранение

    private func save<T: Encodable>(_ value: T, for key: String) {
        guard let data = try? JSONEncoder().encode(value) else { return }
        UserDefaults.standard.set(data, forKey: key)
    }

    private static func load<T: Decodable>(for key: String) -> T? {
        guard let data = UserDefaults.standard.data(forKey: key) else {
            return nil
        }
        return try? JSONDecoder().decode(T.self, from: data)
    }
}