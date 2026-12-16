import SwiftUI
import WebKit
import UniformTypeIdentifiers

// MARK: - 3. Экран "Уроки" (Расписание с автовыбором текущего дня)
struct LessonsScreen: View {
    @EnvironmentObject var service: MeshService
    @EnvironmentObject var theme: ThemeManager
    let onOpenSettings: () -> Void
    let onSelectHomework: (HomeworkItem) -> Void
    @State private var selectedDay = LessonsScreen.todayWeekdayIndex()
    @Namespace private var dayNamespace

    private let days = [(1, "Пн", "Понедельник"), (2, "Вт", "Вторник"), (3, "Ср", "Среда"), (4, "Чт", "Четверг"), (5, "Пт", "Пятница"), (6, "Сб", "Суббота")]

    static func todayWeekdayIndex() -> Int {
        let wd = Calendar.current.component(.weekday, from: Date())
        let idx = ((wd + 5) % 7) + 1
        return min(max(idx, 1), 6)
    }

    var body: some View {
        VStack(spacing: 14) {
            HStack {
                Text("Уроки")
                    .font(.system(size: 32, weight: .bold))
                    .foregroundStyle(.white)
                Spacer()
                Button {
                    theme.hapticLight()
                    onOpenSettings()
                } label: {
                    Circle()
                        .stroke(theme.cardBorder, lineWidth: 1)
                        .frame(width: 38, height: 38)
                        .overlay(Image(systemName: "ellipsis").foregroundStyle(.white))
                }
                .buttonStyle(BounceButtonStyle())
            }
            .padding(.horizontal, 16)

            HStack(spacing: 6) {
                ForEach(days, id: \.0) { day in
                    Button {
                        theme.hapticLight()
                        withAnimation(.spring(response: 0.28, dampingFraction: 0.8)) {
                            selectedDay = day.0
                        }
                    } label: {
                        Text(day.1)
                            .font(.system(size: 14, weight: .semibold))
                            .foregroundStyle(selectedDay == day.0 ? theme.onAccent : .white)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 10)
                            .background {
                                if selectedDay == day.0 {
                                    Capsule()
                                        .fill(theme.accent)
                                        .matchedGeometryEffect(id: "DAY_PILL", in: dayNamespace)
                                } else {
                                    Capsule()
                                        .fill(theme.cardDark.opacity(0.9))
                                        .overlay(Capsule().stroke(theme.cardBorder, lineWidth: 1))
                                }
                            }
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.horizontal, 16)

            let lessons = service.scheduleByDay[selectedDay] ?? []
            let dayName = days.first(where: { $0.0 == selectedDay })?.2 ?? ""

            ScrollView(showsIndicators: false) {
                VStack(spacing: 12) {
                    NothingSectionHeader(title: dayName, trailing: "\(lessons.count) уроков")

                    ForEach(lessons) { lesson in
                        let matchingHw = service.homeworks.first(where: {
                            $0.subject.lowercased() == lesson.subject.lowercased() && !$0.isCompleted
                        })

                        HStack(spacing: 12) {
                            VStack(alignment: .trailing, spacing: 2) {
                                Text(lesson.startTime)
                                    .font(.system(size: 12, weight: .medium, design: .monospaced))
                                    .foregroundStyle(theme.textSecondary)
                                Text(lesson.endTime)
                                    .font(.system(size: 12, design: .monospaced))
                                    .foregroundStyle(theme.textSecondary.opacity(0.6))
                            }
                            .frame(width: 44)

                            HStack(spacing: 12) {
                                Text("\(lesson.number)")
                                    .font(.system(size: 12, weight: .bold, design: .monospaced))
                                    .foregroundStyle(theme.accent)
                                    .frame(width: 24, height: 24)
                                    .background(Circle().fill(theme.accent.opacity(0.16)))

                                VStack(alignment: .leading, spacing: 3) {
                                    Text(lesson.subject)
                                        .font(.system(size: 15, weight: .semibold))
                                        .foregroundStyle(.white)
                                        .lineLimit(1)
                                    Text("каб. \(lesson.room) · \(lesson.teacher)")
                                        .font(.system(size: 11))
                                        .foregroundStyle(theme.textSecondary)
                                        .lineLimit(1)
                                }

                                Spacer()

                                if let hw = matchingHw {
                                    Button {
                                        theme.hapticLight()
                                        onSelectHomework(hw)
                                    } label: {
                                        Text("ДЗ")
                                            .font(.system(size: 11, weight: .bold, design: .monospaced))
                                            .foregroundStyle(theme.onAccent)
                                            .padding(.horizontal, 10)
                                            .padding(.vertical, 5)
                                            .background(Capsule().fill(theme.accent))
                                    }
                                    .buttonStyle(BounceButtonStyle())
                                }
                            }
                            .padding(14)
                            .background(
                                RoundedRectangle(cornerRadius: 18)
                                    .fill(theme.cardDark.opacity(0.92))
                                    .overlay(RoundedRectangle(cornerRadius: 18).stroke(theme.cardBorder, lineWidth: 1))
                            )
                        }
                    }
                }
                .padding(.horizontal, 16)
                .padding(.bottom, 95)
            }
        }
    }
}

// MARK: - 4. Экран "Оценки" (Взвешенный балл + веса + калькулятор пятёрок)
struct GradesScreen: View {
    @EnvironmentObject var service: MeshService
    @EnvironmentObject var theme: ThemeManager
    @State private var mode = 0
    @State private var targetThreshold: Double = 4.50
    @Namespace private var gradesNamespace

    var groupedBySubject: [(subject: String, items: [MarkItem], avg: Double)] {
        let dict = Dictionary(grouping: service.marks, by: { $0.subject })
        return dict.keys.sorted().map { subj in
            let list = dict[subj] ?? []
            let avg = GradeAnalytics.weightedAverage(for: list)
            return (subj, list, avg)
        }
    }

    var overallWeightedAvg: String {
        let avg = GradeAnalytics.weightedAverage(for: service.marks)
        return String(format: "%.2f", avg).replacingOccurrences(of: ".", with: ",")
    }

    var body: some View {
        VStack(spacing: 14) {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Оценки")
                        .font(.system(size: 32, weight: .bold))
                        .foregroundStyle(.white)
                    Text("Общий взвешенный балл: \(overallWeightedAvg)")
                        .font(.system(size: 12, design: .monospaced))
                        .foregroundStyle(theme.accent)
                }
                Spacer()

                // Переключатель порога пятёрки в школе (4,50 или 4,60)
                Button {
                    theme.hapticLight()
                    targetThreshold = (targetThreshold == 4.50) ? 4.60 : 4.50
                } label: {
                    Text("Порог 5: \(String(format: "%.2f", targetThreshold).replacingOccurrences(of: ".", with: ","))")
                        .font(.system(size: 11, weight: .bold, design: .monospaced))
                        .foregroundStyle(theme.onAccent)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 6)
                        .background(Capsule().fill(theme.accent))
                }
                .buttonStyle(BounceButtonStyle())
            }
            .padding(.horizontal, 16)

            HStack(spacing: 0) {
                ForEach([(0, "По предметам"), (1, "Лента оценок")], id: \.0) { tab in
                    Button {
                        theme.hapticLight()
                        withAnimation(.spring(response: 0.3, dampingFraction: 0.8)) {
                            mode = tab.0
                        }
                    } label: {
                        Text(tab.1)
                            .font(.system(size: 14, weight: .semibold))
                            .foregroundStyle(mode == tab.0 ? theme.onAccent : .white.opacity(0.75))
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 10)
                            .background {
                                if mode == tab.0 {
                                    Capsule()
                                        .fill(theme.accent)
                                        .matchedGeometryEffect(id: "GRADES_PILL", in: gradesNamespace)
                                }
                            }
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(4)
            .background(
                Capsule()
                    .fill(theme.cardDark.opacity(0.92))
                    .overlay(Capsule().stroke(theme.cardBorder, lineWidth: 1))
            )
            .padding(.horizontal, 16)

            ScrollView(showsIndicators: false) {
                VStack(spacing: 12) {
                    if mode == 0 {
                        ForEach(groupedBySubject, id: \.subject) { group in
                            let avgStr = String(format: "%.2f", group.avg).replacingOccurrences(of: ".", with: ",")
                            let fivesToFive = GradeAnalytics.fivesNeeded(for: group.items, target: targetThreshold)
                            let afterTwo = String(format: "%.2f", GradeAnalytics.averageAfterSimulating(marks: group.items, newGrade: 2)).replacingOccurrences(of: ".", with: ",")

                            VStack(alignment: .leading, spacing: 10) {
                                HStack {
                                    Text(group.subject.uppercased())
                                        .font(.system(size: 12, weight: .bold, design: .monospaced))
                                        .foregroundStyle(.black.opacity(0.6))
                                    Spacer()
                                    Text("\(group.items.count) оц.")
                                        .font(.system(size: 11, design: .monospaced))
                                        .foregroundStyle(.black.opacity(0.5))
                                }

                                HStack(alignment: .firstTextBaseline) {
                                    Text(avgStr)
                                        .font(.system(size: 28, weight: .black, design: .monospaced))
                                        .foregroundStyle(.black)
                                    Text("взвешенный балл")
                                        .font(.system(size: 12, weight: .medium))
                                        .foregroundStyle(.black.opacity(0.55))
                                }

                                // Плашка прогноза МЭШ
                                HStack(spacing: 8) {
                                    if group.avg >= targetThreshold {
                                        Text("Выходит 5 · после «2» станет \(afterTwo)")
                                            .font(.system(size: 11.5, weight: .semibold))
                                            .foregroundStyle(.black)
                                    } else {
                                        Text("До «5» нужно пятёрок (вес 1): \(fivesToFive) шт.")
                                            .font(.system(size: 11.5, weight: .semibold))
                                            .foregroundStyle(.black)
                                    }
                                    Spacer()
                                }
                                .padding(.horizontal, 10)
                                .padding(.vertical, 6)
                                .background(RoundedRectangle(cornerRadius: 10).fill(Color.black.opacity(0.08)))

                                ForEach(group.items) { mark in
                                    HStack(spacing: 8) {
                                        Text("\(mark.value)")
                                            .font(.system(size: 14, weight: .bold, design: .monospaced))
                                            .foregroundStyle(.white)
                                            .frame(width: 24, height: 24)
                                            .background(Circle().fill(Color.black))

                                        if mark.weight > 1 {
                                            Text("×\(mark.weight)")
                                                .font(.system(size: 11, weight: .bold, design: .monospaced))
                                                .foregroundStyle(.black)
                                                .padding(.horizontal, 6)
                                                .padding(.vertical, 2)
                                                .background(Capsule().fill(Color.black.opacity(0.12)))
                                        }

                                        Text(mark.comment.isEmpty ? mark.dateStr : mark.comment)
                                            .font(.system(size: 13))
                                            .foregroundStyle(.black.opacity(0.8))
                                            .lineLimit(1)

                                        Spacer()

                                        Text(mark.dateStr)
                                            .font(.system(size: 11, design: .monospaced))
                                            .foregroundStyle(.black.opacity(0.45))
                                    }
                                }
                            }
                            .padding(18)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .background(RoundedRectangle(cornerRadius: 24).fill(Color.white))
                        }
                    } else {
                        NothingSectionHeader(title: "Свежие оценки", trailing: "\(service.marks.count)")

                        VStack(alignment: .leading, spacing: 12) {
                            ForEach(service.marks) { mark in
                                HStack {
                                    Text("\(mark.value)")
                                        .font(.system(size: 14, weight: .bold, design: .monospaced))
                                        .foregroundStyle(.white)
                                        .frame(width: 26, height: 26)
                                        .background(Circle().fill(Color.black))

                                    VStack(alignment: .leading, spacing: 2) {
                                        HStack(spacing: 6) {
                                            Text(mark.subject)
                                                .font(.system(size: 15, weight: .bold))
                                                .foregroundStyle(.black)
                                            if mark.weight > 1 {
                                                Text("×\(mark.weight)")
                                                    .font(.system(size: 10, weight: .bold, design: .monospaced))
                                                    .foregroundStyle(.black)
                                                    .padding(.horizontal, 5)
                                                    .padding(.vertical, 2)
                                                    .background(Capsule().fill(Color.black.opacity(0.12)))
                                            }
                                        }
                                        if !mark.comment.isEmpty {
                                            Text(mark.comment)
                                                .font(.system(size: 12))
                                                .foregroundStyle(.black.opacity(0.6))
                                        }
                                    }
                                    Spacer()
                                    Text(mark.dateStr)
                                        .font(.system(size: 11, design: .monospaced))
                                        .foregroundStyle(.black.opacity(0.5))
                                }
                            }
                        }
                        .padding(18)
                        .background(RoundedRectangle(cornerRadius: 24).fill(Color.white))

                        Text(service.lastUpdatedText)
                            .font(.system(size: 11, design: .monospaced))
                            .foregroundStyle(theme.textSecondary)

                        Button {
                            theme.hapticMedium()
                            Task { await service.syncAllAndSolve() }
                        } label: {
                            Text("Обновить оценки из МЭШ")
                                .font(.system(size: 15, weight: .bold))
                                .foregroundStyle(theme.onAccent)
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 14)
                                .background(Capsule().fill(theme.accent))
                        }
                        .buttonStyle(BounceButtonStyle())
                    }
                }
                .padding(.horizontal, 16)
                .padding(.bottom, 95)
            }
        }
    }
}

// MARK: - 5. Вкладка ПОЛНОЙ кастомизации ("Стиль")
struct CustomizationScreen: View {
    @EnvironmentObject var theme: ThemeManager

    var body: some View {
        VStack(spacing: 14) {
            HStack {
                Text("Стиль")
                    .font(.system(size: 32, weight: .bold))
                    .foregroundStyle(.white)
                Spacer()
                Button {
                    theme.resetDefaults()
                } label: {
                    Text("Сброс")
                        .font(.system(size: 12, weight: .bold, design: .monospaced))
                        .foregroundStyle(.white)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 6)
                        .background(Capsule().stroke(theme.cardBorder, lineWidth: 1))
                }
                .buttonStyle(BounceButtonStyle())
            }
            .padding(.horizontal, 16)

            ScrollView(showsIndicators: false) {
                VStack(spacing: 16) {
                    // 1. Акцентный цвет
                    VStack(alignment: .leading, spacing: 10) {
                        NothingSectionHeader(title: "Акцентный цвет", trailing: theme.accentPreset.rawValue)
                        LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible()), GridItem(.flexible())], spacing: 10) {
                            ForEach(AccentPreset.allCases) { preset in
                                Button {
                                    theme.hapticLight()
                                    withAnimation(.spring(response: 0.3, dampingFraction: 0.75)) {
                                        theme.accentPreset = preset
                                    }
                                } label: {
                                    HStack(spacing: 6) {
                                        Circle()
                                            .fill(preset.color)
                                            .frame(width: 14, height: 14)
                                            .overlay(Circle().stroke(Color.white.opacity(0.4), lineWidth: 1))
                                        Text(preset.rawValue.replacingOccurrences(of: "Nothing ", with: ""))
                                            .font(.system(size: 12, weight: .semibold))
                                            .foregroundStyle(.white)
                                            .lineLimit(1)
                                    }
                                    .frame(maxWidth: .infinity)
                                    .padding(.vertical, 10)
                                    .background(
                                        RoundedRectangle(cornerRadius: 14)
                                            .fill(theme.accentPreset == preset ? preset.color.opacity(0.22) : theme.cardDark)
                                            .overlay(
                                                RoundedRectangle(cornerRadius: 14)
                                                    .stroke(theme.accentPreset == preset ? preset.color : theme.cardBorder, lineWidth: 1.2)
                                            )
                                    )
                                }
                                .buttonStyle(BounceButtonStyle())
                            }
                        }
                    }
                    .padding(16)
                    .background(RoundedRectangle(cornerRadius: 22).fill(theme.cardDark.opacity(0.92)).overlay(RoundedRectangle(cornerRadius: 22).stroke(theme.cardBorder, lineWidth: 1)))

                    // 2. Живые фоновые эффекты (Метель, Ветер, Матрица и др.)
                    VStack(alignment: .leading, spacing: 12) {
                        NothingSectionHeader(title: "Фоновый эффект", trailing: theme.weatherEffect.rawValue)

                        LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible()), GridItem(.flexible())], spacing: 10) {
                            ForEach(AmbientWeatherEffect.allCases) { eff in
                                Button {
                                    theme.hapticLight()
                                    withAnimation(.easeInOut(duration: 0.25)) {
                                        theme.weatherEffect = eff
                                    }
                                } label: {
                                    VStack(spacing: 6) {
                                        Image(systemName: eff.icon)
                                            .font(.system(size: 16))
                                            .foregroundStyle(theme.weatherEffect == eff ? theme.onAccent : theme.accent)
                                        Text(eff.rawValue)
                                            .font(.system(size: 12, weight: .semibold))
                                            .foregroundStyle(theme.weatherEffect == eff ? theme.onAccent : .white)
                                    }
                                    .frame(maxWidth: .infinity)
                                    .padding(.vertical, 12)
                                    .background(
                                        RoundedRectangle(cornerRadius: 14)
                                            .fill(theme.weatherEffect == eff ? theme.accent : Color.black.opacity(0.45))
                                            .overlay(RoundedRectangle(cornerRadius: 14).stroke(theme.cardBorder, lineWidth: 1))
                                    )
                                }
                                .buttonStyle(BounceButtonStyle())
                            }
                        }

                        if theme.weatherEffect != .none {
                            VStack(alignment: .leading, spacing: 4) {
                                HStack {
                                    Text("Интенсивность частиц")
                                        .font(.system(size: 12))
                                        .foregroundStyle(theme.textSecondary)
                                    Spacer()
                                    Text("\(Int(theme.effectIntensity * 100))%")
                                        .font(.system(size: 12, weight: .bold, design: .monospaced))
                                        .foregroundStyle(theme.accent)
                                }
                                Slider(value: $theme.effectIntensity, in: 0.2...1.0)
                                    .tint(theme.accent)
                            }
                        }
                    }
                    .padding(16)
                    .background(RoundedRectangle(cornerRadius: 22).fill(theme.cardDark.opacity(0.92)).overlay(RoundedRectangle(cornerRadius: 22).stroke(theme.cardBorder, lineWidth: 1)))

                    // 3. Стиль часов и капель
                    VStack(alignment: .leading, spacing: 12) {
                        NothingSectionHeader(title: "Часы и капли", trailing: "")

                        Text("Стиль часов на Стене")
                            .font(.system(size: 12))
                            .foregroundStyle(theme.textSecondary)
                        Picker("Часы", selection: $theme.clockStyle) {
                            ForEach(ClockDisplayStyle.allCases) { st in
                                Text(st.rawValue).tag(st)
                            }
                        }
                        .pickerStyle(.segmented)

                        Text("Форма капель домашки")
                            .font(.system(size: 12))
                            .foregroundStyle(theme.textSecondary)
                        Picker("Форма", selection: $theme.bubbleShape) {
                            ForEach(BubbleShapeStyle.allCases) { sh in
                                Text(sh.rawValue).tag(sh)
                            }
                        }
                        .pickerStyle(.segmented)

                        Text("Анимация движения капель")
                            .font(.system(size: 12))
                            .foregroundStyle(theme.textSecondary)
                        Picker("Движение", selection: $theme.bubbleMotion) {
                            ForEach(BubbleMotionStyle.allCases) { mo in
                                Text(mo.rawValue).tag(mo)
                            }
                        }
                        .pickerStyle(.segmented)
                    }
                    .padding(16)
                    .background(RoundedRectangle(cornerRadius: 22).fill(theme.cardDark.opacity(0.92)).overlay(RoundedRectangle(cornerRadius: 22).stroke(theme.cardBorder, lineWidth: 1)))

                    // 4. Подпись на Стене, неоновая обводка и тактильный отклик
                    VStack(alignment: .leading, spacing: 12) {
                        NothingSectionHeader(title: "Детали и тактильность", trailing: "")

                        TextField("Подпись в шапке Стены", text: $theme.customWallTag)
                            .font(.system(size: 14, design: .monospaced))
                            .padding(10)
                            .background(RoundedRectangle(cornerRadius: 12).fill(Color.black.opacity(0.5)))

                        Toggle("Неоновая обводка карточек", isOn: $theme.neonBorders)
                            .tint(theme.accent)

                        Toggle("Виброотклик (Haptics)", isOn: $theme.hapticsEnabled)
                            .tint(theme.accent)
                    }
                    .padding(16)
                    .background(RoundedRectangle(cornerRadius: 22).fill(theme.cardDark.opacity(0.92)).overlay(RoundedRectangle(cornerRadius: 22).stroke(theme.cardBorder, lineWidth: 1)))
                }
                .padding(.horizontal, 16)
                .padding(.bottom, 95)
            }
        }
    }
}

// MARK: - 6. Экран чата "Ассистент"
struct AssistantChatScreen: View {
    @EnvironmentObject var service: MeshService
    @EnvironmentObject var theme: ThemeManager
    @Environment(\.dismiss) var dismiss
    @State private var input = ""

    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()
            AmbientEffectCanvas()

            VStack(spacing: 0) {
                HStack {
                    Button { dismiss() } label: {
                        Circle()
                            .stroke(theme.cardBorder, lineWidth: 1)
                            .frame(width: 38, height: 38)
                            .overlay(Image(systemName: "chevron.left").foregroundStyle(.white))
                    }
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Ассистент")
                            .font(.system(size: 17, weight: .bold))
                            .foregroundStyle(.white)
                        Text("DEEPSEEK V3 + QWEN VL")
                            .font(.system(size: 10, design: .monospaced))
                            .foregroundStyle(theme.accent)
                    }
                    Spacer()
                    Button {
                        service.chatMessages.removeAll()
                    } label: {
                        Label("Очистить", systemImage: "trash")
                            .font(.system(size: 12))
                            .foregroundStyle(.white)
                            .padding(.horizontal, 12)
                            .padding(.vertical, 7)
                            .background(Capsule().stroke(theme.cardBorder, lineWidth: 1))
                    }
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 10)

                ScrollViewReader { proxy in
                    ScrollView {
                        VStack(alignment: .leading, spacing: 14) {
                            ForEach(service.chatMessages) { msg in
                                HStack {
                                    if msg.isUser { Spacer() }
                                    if msg.isUser {
                                        Text(msg.text)
                                            .font(.system(size: 15, weight: .medium))
                                            .foregroundStyle(theme.onAccent)
                                            .padding(.horizontal, 16)
                                            .padding(.vertical, 10)
                                            .background(Capsule().fill(theme.accent))
                                    } else {
                                        HStack(alignment: .top, spacing: 8) {
                                            DotMatrixPrefix()
                                                .padding(.top, 4)
                                            Text(LocalizedStringKey(msg.text))
                                                .font(.system(size: 15))
                                                .foregroundStyle(.white)
                                        }
                                    }
                                    if !msg.isUser { Spacer() }
                                }
                                .id(msg.id)
                            }

                            if service.isAssistantThinking {
                                HStack(spacing: 10) {
                                    DotMatrixLoader(color: theme.accent, dotSize: 3.0)
                                    Text("ОТВЕЧАЮ...")
                                        .font(.system(size: 12, weight: .bold, design: .monospaced))
                                        .foregroundStyle(theme.textSecondary)
                                }
                            }
                        }
                        .padding(16)
                    }
                    .onChange(of: service.chatMessages.count) { _, _ in
                        if let last = service.chatMessages.last {
                            withAnimation { proxy.scrollTo(last.id, anchor: .bottom) }
                        }
                    }
                }

                HStack(spacing: 10) {
                    TextField("Спроси или вставь пример...", text: $input)
                        .font(.system(size: 15))
                        .foregroundStyle(.white)
                        .padding(.leading, 16)

                    Button {
                        theme.hapticMedium()
                        let text = input
                        input = ""
                        Task { await service.sendAssistantMessage(text) }
                    } label: {
                        Circle()
                            .fill(theme.accent)
                            .frame(width: 36, height: 36)
                            .overlay(
                                Image(systemName: "arrow.up")
                                    .font(.system(size: 14, weight: .bold))
                                    .foregroundStyle(theme.onAccent)
                            )
                    }
                    .padding(5)
                }
                .background(
                    Capsule()
                        .fill(theme.cardDark)
                        .overlay(Capsule().stroke(theme.cardBorder, lineWidth: 1))
                )
                .padding(.horizontal, 16)
                .padding(.bottom, 10)
            }
        }
        .preferredColorScheme(.dark)
    }
}

// MARK: - 7. Меню кнопки "+" (МЭШ + Умный OpenRouter + PDF)
struct ControlHubSheet: View {
    @EnvironmentObject var service: MeshService
    @EnvironmentObject var theme: ThemeManager
    @Environment(\.dismiss) var dismiss

    @State private var showMeshLogin = false
    @State private var showPdfPicker = false
    @State private var newSubject = ""
    @State private var pageOffset = 0

    @State private var isTestingKey = false
    @State private var keyTestResult: (ok: Bool, message: String)?

    var body: some View {
        NavigationStack {
            Form {
                Section("1. Аккаунт МЭШ (school.mos.ru)") {
                    HStack {
                        Text("Статус")
                        Spacer()
                        Text(service.studentId != 0 ? "Подключен (ID \(service.studentId))" : "Не подключен")
                            .foregroundStyle(service.studentId != 0 ? .green : .red)
                    }
                    Button("Войти в МЭШ") {
                        showMeshLogin = true
                    }
                    Button("Синхронизировать и решить ДЗ") {
                        dismiss()
                        Task { await service.syncAllAndSolve() }
                    }
                }

                Section("2. Умный OpenRouter (Без тормозов)") {
                    SecureField("API-ключ (sk-or-...)", text: $service.apiKey)
                        .autocorrectionDisabled()
                        .textInputAutocapitalization(.never)

                    Picker("Режим нейросети", selection: $service.modelMode) {
                        ForEach(MeshService.availableModes, id: \.id) { preset in
                            Text(preset.name).tag(preset.id)
                        }
                    }

                    Button {
                        isTestingKey = true
                        keyTestResult = nil
                        Task {
                            let res = await service.testOpenRouterKey()
                            keyTestResult = res
                            isTestingKey = false
                        }
                    } label: {
                        HStack {
                            Text(isTestingKey ? "Проверяю..." : "Проверить ключ ИИ")
                            Spacer()
                            if isTestingKey { ProgressView() }
                        }
                    }
                    .disabled(isTestingKey)

                    if let res = keyTestResult {
                        Text(res.message)
                            .font(.footnote)
                            .foregroundStyle(res.ok ? .green : .red)
                    }
                }

                Section("3. Прикрепить PDF-учебник") {
                    TextField("Предмет (напр. Алгебра)", text: $newSubject)
                    Stepper("Сдвиг страниц PDF: \(pageOffset)", value: $pageOffset, in: -20...50)
                    Button("Выбрать PDF из «Файлов»") {
                        showPdfPicker = true
                    }
                    .disabled(newSubject.trimmingCharacters(in: .whitespaces).isEmpty)
                }

                if !service.textbooks.isEmpty {
                    Section("Загруженные учебники") {
                        ForEach(service.textbooks) { book in
                            HStack {
                                VStack(alignment: .leading) {
                                    Text(book.subject).font(.headline)
                                    Text("Сдвиг: \(book.pageOffset) стр.").font(.caption).foregroundStyle(.secondary)
                                }
                                Spacer()
                                Button(role: .destructive) {
                                    service.removeTextbook(book)
                                } label: {
                                    Image(systemName: "trash")
                                }
                            }
                        }
                    }
                }
            }
            .navigationTitle("Управление")
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Готово") { dismiss() }
                }
            }
            .fileImporter(isPresented: $showPdfPicker, allowedContentTypes: [.pdf]) { result in
                if case .success(let url) = result {
                    service.addTextbook(subject: newSubject, pageOffset: pageOffset, sourceURL: url)
                    newSubject = ""
                    pageOffset = 0
                }
            }
            .sheet(isPresented: $showMeshLogin) {
                NavigationStack {
                    MeshWebLoginView { token in
                        showMeshLogin = false
                        Task { _ = await service.verifyAndSaveToken(token) }
                    }
                    .navigationTitle("Вход в МЭШ")
                    .toolbar {
                        Button("Закрыть") { showMeshLogin = false }
                    }
                }
            }
        }
        .preferredColorScheme(.dark)
    }
}

// MARK: - Встроенный браузер для автоматического перехвата токена МЭШ
struct MeshWebLoginView: UIViewRepresentable {
    let onTokenFound: (String) -> Void

    func makeCoordinator() -> Coordinator { Coordinator(onTokenFound: onTokenFound) }

    func makeUIView(context: Context) -> WKWebView {
        let webView = WKWebView()
        webView.navigationDelegate = context.coordinator
        webView.load(URLRequest(url: URL(string: "https://school.mos.ru")!))
        return webView
    }

    func updateUIView(_ uiView: WKWebView, context: Context) {}

    final class Coordinator: NSObject, WKNavigationDelegate {
        let onTokenFound: (String) -> Void
        private var captured = false

        init(onTokenFound: @escaping (String) -> Void) { self.onTokenFound = onTokenFound }

        func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
            webView.configuration.websiteDataStore.httpCookieStore.getAllCookies { cookies in
                Task { @MainActor in
                    guard !self.captured else { return }
                    if let cookie = cookies.first(where: { $0.name == "aupd_token" || $0.name == "auth_token" }),
                       !cookie.value.isEmpty {
                        self.captured = true
                        self.onTokenFound(cookie.value)
                    }
                }
            }
        }
    }
}
