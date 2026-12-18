import Foundation

enum SampleData {
    static let subjects: [String] = [
        "Алгебра",
        "Геометрия",
        "Русский язык",
        "Английский язык",
        "Физика",
        "Информатика",
        "История",
        "Литература"
    ]

    static let excuses: [String] = [
        "Отошла батарея в лифте, ждал диспетчера.",
        "Будильник сбросился после обновления iOS.",
        "Автобус встал намертво, шёл две остановки.",
        "Выбило пробки, роутер и комп не включались.",
        "У подъезда чистили снег, заблокировали выход.",
        "Пришлось ждать курьера с ключами от дома."
    ]

    static func shortName(for subject: String) -> String {
        switch subject {
        case "Алгебра": return "Алг"
        case "Геометрия": return "Геом"
        case "Русский язык": return "Рус"
        case "Английский язык": return "Англ"
        case "Физика": return "Физ"
        case "Информатика": return "Инф"
        case "История": return "Ист"
        case "Литература": return "Лит"
        default: return String(subject.prefix(4))
        }
    }

    static func dayOffset(_ days: Int) -> Date {
        let cal = Calendar.current
        let today = cal.startOfDay(for: Date())
        return cal.date(byAdding: .day, value: days, to: today)
            ?? Date()
    }

    static func homework() -> [HomeworkItem] {
        [
            HomeworkItem(
                subject: "Алгебра",
                shortSubject: "Алг",
                dueDate: dayOffset(1),
                text: "№ 234 (а, б), № 238. Повторить §14.",
                isImportant: true
            ),
            HomeworkItem(
                subject: "Русский язык",
                shortSubject: "Рус",
                dueDate: dayOffset(1),
                text: "Упр. 142: списать и выделить причастия.",
                isCdz: true
            ),
            HomeworkItem(
                subject: "Физика",
                shortSubject: "Физ",
                dueDate: dayOffset(2),
                text: "Оформить отчёт по работе №3.",
                attachmentName: "Лабораторная.pdf",
                isImportant: true
            ),
            HomeworkItem(
                subject: "Английский язык",
                shortSubject: "Англ",
                dueDate: dayOffset(0),
                text: "WB p. 34 ex. 1–3, слова модуля 4."
            ),
            HomeworkItem(
                subject: "История",
                shortSubject: "Ист",
                dueDate: dayOffset(2),
                text: "§19, выписать 5 причин реформ."
            ),
            HomeworkItem(
                subject: "Информатика",
                shortSubject: "Инф",
                dueDate: dayOffset(1),
                text: "Тест ЦДЗ: циклы и списки.",
                isSolved: true,
                isCdz: true,
                solution: "1) Б  2) 14  3) В  4) range(5)",
                cheatSheet: "Цикл for идёт до stop-1."
            )
        ]
    }

    static func lessons() -> [LessonItem] {
        [
            // Пн
            LessonItem(day: .mon, number: 1, subject: "Алгебра", timeRange: "08:30–09:15", room: "304", startMinutes: 510, endMinutes: 555),
            LessonItem(day: .mon, number: 2, subject: "Русский язык", timeRange: "09:25–10:10", room: "212", startMinutes: 565, endMinutes: 610),
            LessonItem(day: .mon, number: 3, subject: "Физика", timeRange: "10:30–11:15", room: "401", startMinutes: 630, endMinutes: 675),
            LessonItem(day: .mon, number: 4, subject: "История", timeRange: "11:35–12:20", room: "208", startMinutes: 695, endMinutes: 740),
            // Вт
            LessonItem(day: .tue, number: 1, subject: "Геометрия", timeRange: "08:30–09:15", room: "304", startMinutes: 510, endMinutes: 555),
            LessonItem(day: .tue, number: 2, subject: "Английский язык", timeRange: "09:25–10:10", room: "115", startMinutes: 565, endMinutes: 610),
            LessonItem(day: .tue, number: 3, subject: "Информатика", timeRange: "10:30–11:15", room: "318", startMinutes: 630, endMinutes: 675),
            LessonItem(day: .tue, number: 4, subject: "Литература", timeRange: "11:35–12:20", room: "212", startMinutes: 695, endMinutes: 740),
            // Ср
            LessonItem(day: .wed, number: 1, subject: "Русский язык", timeRange: "08:30–09:15", room: "212", startMinutes: 510, endMinutes: 555),
            LessonItem(day: .wed, number: 2, subject: "Алгебра", timeRange: "09:25–10:10", room: "304", startMinutes: 565, endMinutes: 610),
            LessonItem(day: .wed, number: 3, subject: "Физика", timeRange: "10:30–11:15", room: "401", startMinutes: 630, endMinutes: 675),
            LessonItem(day: .wed, number: 4, subject: "Английский язык", timeRange: "11:35–12:20", room: "115", startMinutes: 695, endMinutes: 740),
            // Чт
            LessonItem(day: .thu, number: 1, subject: "Алгебра", timeRange: "08:30–09:15", room: "304", startMinutes: 510, endMinutes: 555),
            LessonItem(day: .thu, number: 2, subject: "История", timeRange: "09:25–10:10", room: "208", startMinutes: 565, endMinutes: 610),
            LessonItem(day: .thu, number: 3, subject: "Литература", timeRange: "10:30–11:15", room: "212", startMinutes: 630, endMinutes: 675),
            LessonItem(day: .thu, number: 4, subject: "Информатика", timeRange: "11:35–12:20", room: "318", startMinutes: 695, endMinutes: 740),
            // Пт
            LessonItem(day: .fri, number: 1, subject: "Физика", timeRange: "08:30–09:15", room: "401", startMinutes: 510, endMinutes: 555),
            LessonItem(day: .fri, number: 2, subject: "Русский язык", timeRange: "09:25–10:10", room: "212", startMinutes: 565, endMinutes: 610),
            LessonItem(day: .fri, number: 3, subject: "Английский язык", timeRange: "10:30–11:15", room: "115", startMinutes: 630, endMinutes: 675),
            LessonItem(day: .fri, number: 4, subject: "Геометрия", timeRange: "11:35–12:20", room: "304", startMinutes: 695, endMinutes: 740),
            // Сб
            LessonItem(day: .sat, number: 1, subject: "Алгебра", timeRange: "09:00–09:45", room: "304", startMinutes: 540, endMinutes: 585),
            LessonItem(day: .sat, number: 2, subject: "Информатика", timeRange: "09:55–10:40", room: "318", startMinutes: 595, endMinutes: 640)
        ]
    }

    static func grades() -> [GradeItem] {
        [
            GradeItem(subject: "Алгебра", value: 5, weight: 2, day: .mon, dateLabel: "14 дек", comment: "Самостоятельная"),
            GradeItem(subject: "Алгебра", value: 4, weight: 1, day: .wed, dateLabel: "16 дек", comment: "Устный ответ"),
            GradeItem(subject: "Алгебра", value: 5, weight: 3, day: .thu, dateLabel: "17 дек", comment: "Контрольная"),
            GradeItem(subject: "Русский язык", value: 4, weight: 2, day: .mon, dateLabel: "14 дек", comment: "Диктант"),
            GradeItem(subject: "Русский язык", value: 5, weight: 1, day: .wed, dateLabel: "16 дек", comment: "ДЗ"),
            GradeItem(subject: "Английский язык", value: 5, weight: 1, day: .tue, dateLabel: "15 дек", comment: "Словарный тест"),
            GradeItem(subject: "Английский язык", value: 5, weight: 2, day: .wed, dateLabel: "16 дек", comment: "Аудирование"),
            GradeItem(subject: "Физика", value: 3, weight: 2, day: .mon, dateLabel: "14 дек", comment: "Формулы"),
            GradeItem(subject: "Физика", value: 5, weight: 1, day: .wed, dateLabel: "16 дек", comment: "Задача у доски")
        ]
    }
}