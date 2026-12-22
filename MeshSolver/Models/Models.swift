import Foundation

enum MainTab: String, CaseIterable, Identifiable {
    case wall = "Стена"
    case homework = "ДЗ"
    case lessons = "Уроки"
    case grades = "Оценки"
    case style = "Стиль"

    var id: String { rawValue }

    var index: Int {
        MainTab.allCases.firstIndex(of: self) ?? 0
    }

    var icon: String {
        switch self {
        case .wall: return "square.grid.2x2"
        case .homework: return "checklist"
        case .lessons: return "clock"
        case .grades: return "chart.bar"
        case .style: return "slider.horizontal.3"
        }
    }
}

enum HomeworkFilter: String, CaseIterable, Identifiable {
    case tomorrow = "На завтра"
    case control = "Контрольные"
    case active = "Активные"
    case all = "Все"
    case done = "Готово"

    var id: String { rawValue }
}

enum GradesSubTab: String, CaseIterable, Identifiable {
    case all = "Все оценки"
    case week = "Неделя"
    case calculator = "Калькулятор"

    var id: String { rawValue }
}

enum WeekDay: String, CaseIterable, Identifiable, Codable {
    case mon = "Пн"
    case tue = "Вт"
    case wed = "Ср"
    case thu = "Чт"
    case fri = "Пт"
    case sat = "Сб"

    var id: String { rawValue }

    var fullTitle: String {
        switch self {
        case .mon: return "Понедельник"
        case .tue: return "Вторник"
        case .wed: return "Среда"
        case .thu: return "Четверг"
        case .fri: return "Пятница"
        case .sat: return "Суббота"
        }
    }
}

struct HomeworkItem: Identifiable, Codable, Equatable {
    var id: UUID = UUID()
    var subject: String
    var shortSubject: String
    var dueDate: Date
    var text: String
    var attachmentName: String? = nil
    var isImportant: Bool = false
    var isSolved: Bool = false
    var isCdz: Bool = false
    var solution: String? = nil
    var cheatSheet: String? = nil

    var dueLabel: String {
        let cal = Calendar.current
        if cal.isDateInToday(dueDate) { return "сегодня" }
        if cal.isDateInTomorrow(dueDate) { return "завтра" }
        let startNow = cal.startOfDay(for: Date())
        let startDue = cal.startOfDay(for: dueDate)
        let days = cal.dateComponents([.day], from: startNow, to: startDue).day ?? 0
        if days < 0 { return "просроч." }
        return "\(days) дн"
    }

    var isDueTomorrow: Bool {
        Calendar.current.isDateInTomorrow(dueDate)
    }

    var isControlWork: Bool {
        let lower = text.lowercased()
        let markers = [
            "к/р", "контрольн", "с/р", "самостоятельн",
            "проверочн", "зачёт", "зачет", "тест", "диктант"
        ]
        return markers.contains { lower.contains($0) }
    }
}

struct LessonItem: Identifiable, Codable, Equatable {
    var id: UUID = UUID()
    var day: WeekDay
    var number: Int
    var subject: String
    var timeRange: String
    var room: String
    var startMinutes: Int
    var endMinutes: Int
}

struct GradeItem: Identifiable, Codable, Equatable {
    var id: UUID = UUID()
    var subject: String
    var value: Int
    var weight: Int
    var day: WeekDay
    var dateLabel: String
    var comment: String
}

struct ChatMessage: Identifiable, Codable, Equatable {
    var id: UUID = UUID()
    var isUser: Bool
    var text: String
    var modelLabel: String? = nil
    var createdAt: Date = Date()
}

struct ChatThread: Identifiable, Codable, Equatable {
    var id: UUID = UUID()
    var title: String
    var messages: [ChatMessage] = []
    var updatedAt: Date = Date()
}