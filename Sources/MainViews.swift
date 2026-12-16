import SwiftUI
import UIKit

struct SelectedHomeworkSheetID: Identifiable {
    let id: String
}

// MARK: - Корневой экран с живым фоном и плавающим док-баром
struct MainRootView: View {
    @EnvironmentObject var service: MeshService
    @EnvironmentObject var theme: ThemeManager
    @State private var selectedTab: AppTab = .wall
    @State private var showAssistant = false
    @State private var showQuickHub = false
    @State private var selectedHomeworkSheet: SelectedHomeworkSheetID?

    var body: some View {
        ZStack(alignment: .bottom) {
            theme.bg.ignoresSafeArea()
            AmbientEffectCanvas()

            VStack(spacing: 0) {
                topStatusPill
                    .padding(.top, 6)
                    .padding(.bottom, 8)

                Group {
                    switch selectedTab {
                    case .wall:
                        WallDashboardView(
                            onOpenAssistant: { showAssistant = true },
                            onSelectBubble: { item in
                                selectedHomeworkSheet = SelectedHomeworkSheetID(id: item.id)
                            }
                        )
                    case .homework:
                        HomeworkListScreen(onSelectItem: { item in
                            selectedHomeworkSheet = SelectedHomeworkSheetID(id: item.id)
                        })
                    case .lessons:
                        LessonsScreen(
                            onOpenSettings: { showQuickHub = true },
                            onSelectHomework: { item in
                                selectedHomeworkSheet = SelectedHomeworkSheetID(id: item.id)
                            }
                        )
                    case .grades:
                        GradesScreen()
                    case .style:
                        CustomizationScreen()
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .animation(.easeInOut(duration: 0.2), value: selectedTab)
            }

            FloatingBottomBar(selectedTab: $selectedTab) {
                showQuickHub = true
            }
        }
        .preferredColorScheme(.dark)
        .sheet(item: $selectedHomeworkSheet) { wrapper in
            HomeworkSolutionSheet(homeworkId: wrapper.id)
        }
        .fullScreenCover(isPresented: $showAssistant) {
            AssistantChatScreen()
        }
        .sheet(isPresented: $showQuickHub) {
            ControlHubSheet()
        }
    }

    private var topStatusPill: some View {
        let activeWorking = service.isSolving || !service.solvingItemIds.isEmpty
        return HStack(spacing: 8) {
            if activeWorking {
                DotMatrixLoader(color: theme.accent, dotSize: 2.5)
            } else {
                Circle()
                    .fill(theme.accent)
                    .frame(width: 6, height: 6)
            }
            Text(service.statusBanner)
                .font(.system(size: 12, weight: .medium))
                .foregroundStyle(.white)
                .contentTransition(.numericText())
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 6)
        .background(
            Capsule()
                .fill(theme.cardDark.opacity(0.92))
                .overlay(Capsule().stroke(theme.cardBorder, lineWidth: 1))
        )
    }
}

// MARK: - 1. Экран "Стена" (Дашборд + таймер уроков + генератор отмазок + пасхалка)
struct WallDashboardView: View {
    @EnvironmentObject var service: MeshService
    @EnvironmentObject var theme: ThemeManager
    let onOpenAssistant: () -> Void
    let onSelectBubble: (HomeworkItem) -> Void

    @State private var currentExcuse: String = ""
    @State private var easterEggBanner: String?

    var activeItems: [HomeworkItem] {
        service.homeworks.filter { !$0.isCompleted }
    }

    var body: some View {
        ScrollView(showsIndicators: false) {
            VStack(spacing: 16) {
                HStack {
                    Text(currentDateHeader)
                        .font(.system(size: 11.5, weight: .semibold, design: .monospaced))
                        .tracking(1.2)
                        .foregroundStyle(theme.textSecondary)
                    Spacer()
                    Text(theme.customWallTag.isEmpty ? "НЕДЕЛЯ \(currentWeekOfYear)" : theme.customWallTag.uppercased())
                        .font(.system(size: 11.5, weight: .semibold, design: .monospaced))
                        .tracking(1.2)
                        .foregroundStyle(theme.accent.opacity(0.85))
                        .lineLimit(1)
                }

                DotMatrixClockView {
                    theme.hapticSuccess()
                    let oldWeather = theme.weatherEffect
                    theme.weatherEffect = .glyphs
                    easterEggBanner = "GLYPH OVERDRIVE АКТИВИРОВАН ⚡️"
                    DispatchQueue.main.asyncAfter(deadline: .now() + 2.8) {
                        easterEggBanner = nil
                        if theme.weatherEffect == .glyphs {
                            theme.weatherEffect = oldWeather
                        }
                    }
                }
                .padding(.vertical, 2)

                if let egg = easterEggBanner {
                    Text(egg)
                        .font(.system(size: 11, weight: .bold, design: .monospaced))
                        .foregroundStyle(theme.onAccent)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 5)
                        .background(Capsule().fill(theme.accent))
                        .transition(.scale.combined(with: .opacity))
                }

                // Живой статус урока / перемены + сменяемая фраза
                Button {
                    theme.hapticLight()
                    withAnimation(.spring(response: 0.3, dampingFraction: 0.75)) {
                        service.nextJoke()
                    }
                } label: {
                    HStack(spacing: 8) {
                        Text("СЕЙЧАС")
                            .font(.system(size: 10.5, weight: .bold, design: .monospaced))
                            .foregroundStyle(theme.accent)
                            .padding(.horizontal, 9)
                            .padding(.vertical, 4)
                            .background(Capsule().stroke(theme.cardBorder, lineWidth: 1))
                        Text((service.isSolving || !service.solvingItemIds.isEmpty) ? "решаю домашку..." : service.liveLessonStatusText())
                            .font(.system(size: 13.5))
                            .foregroundStyle(theme.textSecondary)
                            .lineLimit(1)
                        Spacer()
                    }
                }
                .buttonStyle(.plain)

                // Плашка быстрого вызова Ассистента
                Button {
                    theme.hapticMedium()
                    onOpenAssistant()
                } label: {
                    HStack(spacing: 12) {
                        DotMatrixPrefix()
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Ассистент")
                                .font(.system(size: 16, weight: .semibold))
                                .foregroundStyle(.white)
                            Text("спроси или поручи что угодно")
                                .font(.system(size: 12))
                                .foregroundStyle(theme.textSecondary)
                        }
                        Spacer()
                        Circle()
                            .fill(theme.accent)
                            .frame(width: 34, height: 34)
                            .overlay(
                                Image(systemName: "arrow.up")
                                    .font(.system(size: 14, weight: .bold))
                                    .foregroundStyle(theme.onAccent)
                            )
                    }
                    .padding(.horizontal, 16)
                    .padding(.vertical, 12)
                    .background(
                        RoundedRectangle(cornerRadius: 24)
                            .fill(theme.cardDark.opacity(0.92))
                            .overlay(RoundedRectangle(cornerRadius: 24).stroke(theme.cardBorder, lineWidth: 1))
                    )
                }
                .buttonStyle(BounceButtonStyle())

                NothingSectionHeader(
                    title: "Капли · Домашка",
                    trailing: "\(activeItems.count) капель"
                )

                HomeworkBubblesView(
                    items: activeItems,
                    solvingIds: service.solvingItemIds,
                    onSelect: onSelectBubble
                )

                // Карточка прикола: Генератор школьных отмазок в 1 тап
                VStack(alignment: .leading, spacing: 8) {
                    HStack {
                        Text("ГЕНЕРАТОР ОТМАЗОК")
                            .font(.system(size: 10.5, weight: .bold, design: .monospaced))
                            .foregroundStyle(theme.textSecondary)
                        Spacer()
                        Button {
                            theme.hapticMedium()
                            withAnimation(.spring(response: 0.3, dampingFraction: 0.8)) {
                                currentExcuse = service.randomExcuse()
                            }
                        } label: {
                            HStack(spacing: 4) {
                                Image(systemName: "dice.fill")
                                Text(currentExcuse.isEmpty ? "Сгенерировать" : "Ещё")
                            }
                            .font(.system(size: 11, weight: .bold))
                            .foregroundStyle(theme.onAccent)
                            .padding(.horizontal, 10)
                            .padding(.vertical, 4)
                            .background(Capsule().fill(theme.accent))
                        }
                        .buttonStyle(BounceButtonStyle())
                    }

                    if !currentExcuse.isEmpty {
                        Text("«\(currentExcuse)»")
                            .font(.system(size: 13))
                            .foregroundStyle(.white)
                            .textSelection(.enabled)
                            .transition(.opacity)
                    }
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 12)
                .background(
                    RoundedRectangle(cornerRadius: 18)
                        .fill(theme.cardDark.opacity(0.92))
                        .overlay(RoundedRectangle(cornerRadius: 18).stroke(theme.cardBorder, lineWidth: 1))
                )

                // Прогресс-бар недели
                let solvedCount = service.homeworks.filter { !$0.solution.isEmpty && !$0.isErrorSolution }.count
                let totalCount = max(service.homeworks.count, 1)
                let progress = CGFloat(solvedCount) / CGFloat(totalCount)

                VStack(spacing: 9) {
                    HStack {
                        Text("НЕДЕЛЯ \(currentWeekOfYear)")
                            .font(.system(size: 11, weight: .semibold, design: .monospaced))
                            .foregroundStyle(theme.textSecondary)
                        Spacer()
                        Text("\(solvedCount)/\(service.homeworks.count) РЕШЕНО")
                            .font(.system(size: 12, weight: .bold, design: .monospaced))
                            .foregroundStyle(.white)
                    }

                    GeometryReader { barGeo in
                        ZStack(alignment: .leading) {
                            Capsule()
                                .fill(Color.white.opacity(0.12))
                                .frame(height: 4)
                            Capsule()
                                .fill(theme.accent)
                                .frame(width: barGeo.size.width * progress, height: 4)
                                .animation(.spring(response: 0.45, dampingFraction: 0.8), value: progress)
                        }
                    }
                    .frame(height: 4)
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 12)
                .background(
                    RoundedRectangle(cornerRadius: 18)
                        .fill(theme.cardDark.opacity(0.92))
                        .overlay(RoundedRectangle(cornerRadius: 18).stroke(theme.cardBorder, lineWidth: 1))
                )
            }
            .padding(.horizontal, 16)
            .padding(.bottom, 95)
        }
    }

    private var currentDateHeader: String {
        let fmt = DateFormatter()
        fmt.locale = Locale(identifier: "ru_RU")
        fmt.dateFormat = "EE, d MMMM"
        return fmt.string(from: Date()).uppercased()
    }

    private var currentWeekOfYear: Int {
        Calendar.current.component(.weekOfYear, from: Date())
    }
}

// MARK: - 2. Экран "ДЗ" с 1-кнопочным решением для каждого урока
struct HomeworkListScreen: View {
    @EnvironmentObject var service: MeshService
    @EnvironmentObject var theme: ThemeManager
    let onSelectItem: (HomeworkItem) -> Void
    @State private var filterIndex = 0
    @Namespace private var filterNamespace

    private let filters = ["Активные", "Все", "Готово"]

    var filteredItems: [HomeworkItem] {
        switch filterIndex {
        case 0: return service.homeworks.filter { !$0.isCompleted }
        case 2: return service.homeworks.filter { $0.isCompleted || (!$0.solution.isEmpty && !$0.isErrorSolution) }
        default: return service.homeworks
        }
    }

    var body: some View {
        VStack(spacing: 14) {
            HStack {
                Text("Домашка")
                    .font(.system(size: 32, weight: .bold))
                    .foregroundStyle(.white)
                Spacer()
                Button {
                    theme.hapticMedium()
                    Task { await service.syncAllAndSolve() }
                } label: {
                    HStack(spacing: 6) {
                        if service.isSolving {
                            DotMatrixLoader(color: theme.onAccent, dotSize: 2.5)
                        } else {
                            Image(systemName: "bolt.fill")
                        }
                        Text(service.isSolving ? "Решаю..." : "Решить всё")
                            .font(.system(size: 13, weight: .bold))
                    }
                    .foregroundStyle(theme.onAccent)
                    .padding(.horizontal, 14)
                    .padding(.vertical, 8)
                    .background(Capsule().fill(theme.accent))
                }
                .buttonStyle(BounceButtonStyle())
                .disabled(service.isSolving)
            }
            .padding(.horizontal, 16)

            HStack(spacing: 0) {
                ForEach(0..<filters.count, id: \.self) { idx in
                    Button {
                        theme.hapticLight()
                        withAnimation(.spring(response: 0.3, dampingFraction: 0.8)) {
                            filterIndex = idx
                        }
                    } label: {
                        Text(filters[idx])
                            .font(.system(size: 14, weight: .semibold))
                            .foregroundStyle(filterIndex == idx ? theme.onAccent : .white.opacity(0.75))
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 10)
                            .background {
                                if filterIndex == idx {
                                    Capsule()
                                        .fill(theme.accent)
                                        .matchedGeometryEffect(id: "HW_FILTER_PILL", in: filterNamespace)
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
                    NothingSectionHeader(
                        title: "Задания из МЭШ",
                        trailing: "\(filteredItems.count)"
                    )

                    ForEach(filteredItems) { item in
                        HomeworkRowCard(
                            item: item,
                            isSolvingThis: service.solvingItemIds.contains(item.id),
                            onToggleDone: {
                                theme.hapticLight()
                                withAnimation(.spring(response: 0.3, dampingFraction: 0.75)) {
                                    service.toggleHomeworkDone(item.id)
                                }
                            },
                            onSolveOneTap: {
                                theme.hapticMedium()
                                Task { await service.solveSingleHomework(id: item.id) }
                            },
                            onOpenSolution: {
                                theme.hapticLight()
                                onSelectItem(item)
                            }
                        )
                    }
                }
                .padding(.horizontal, 16)
                .padding(.bottom, 95)
            }
        }
    }
}

struct HomeworkRowCard: View {
    @EnvironmentObject var theme: ThemeManager
    let item: HomeworkItem
    let isSolvingThis: Bool
    let onToggleDone: () -> Void
    let onSolveOneTap: () -> Void
    let onOpenSolution: () -> Void

    var hasValidSolution: Bool {
        !item.solution.isEmpty && !item.isErrorSolution
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .top, spacing: 12) {
                Button(action: onToggleDone) {
                    Circle()
                        .stroke(theme.accent.opacity(0.65), lineWidth: 1.5)
                        .background(Circle().fill(item.isCompleted ? theme.accent : Color.clear))
                        .frame(width: 24, height: 24)
                        .overlay {
                            if item.isCompleted {
                                Image(systemName: "checkmark")
                                    .font(.system(size: 11, weight: .bold))
                                    .foregroundStyle(theme.onAccent)
                            }
                        }
                }
                .buttonStyle(BounceButtonStyle())
                .padding(.top, 2)

                Button(action: onOpenSolution) {
                    VStack(alignment: .leading, spacing: 6) {
                        HStack {
                            Text(item.subject)
                                .font(.system(size: 16, weight: .bold))
                                .foregroundStyle(.white)
                            Spacer()
                            if hasValidSolution {
                                Text("РЕШЕНО")
                                    .font(.system(size: 10, weight: .bold, design: .monospaced))
                                    .foregroundStyle(theme.onAccent)
                                    .padding(.horizontal, 8)
                                    .padding(.vertical, 3)
                                    .background(Capsule().fill(theme.accent))
                            }
                        }

                        Text(item.task)
                            .font(.system(size: 13.5))
                            .foregroundStyle(theme.textSecondary)
                            .lineLimit(3)
                            .multilineTextAlignment(.leading)
                    }
                }
                .buttonStyle(.plain)
            }

            HStack {
                Text(item.relativeDayBadge)
                    .font(.system(size: 10.5, weight: .semibold, design: .monospaced))
                    .tracking(1.1)
                    .foregroundStyle(theme.textSecondary)

                Spacer()

                if !item.task.lowercased().contains("не задано") {
                    Button(action: onSolveOneTap) {
                        HStack(spacing: 6) {
                            if isSolvingThis {
                                DotMatrixLoader(color: theme.onAccent, dotSize: 2.5)
                                Text("Решаю...")
                            } else if hasValidSolution {
                                Image(systemName: "arrow.clockwise")
                                Text("Перерешать")
                            } else {
                                Image(systemName: "bolt.fill")
                                Text("Решить 1 кнопкой")
                            }
                        }
                        .font(.system(size: 12, weight: .bold))
                        .foregroundStyle(hasValidSolution && !isSolvingThis ? .white : theme.onAccent)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 7)
                        .background(
                            Capsule()
                                .fill(hasValidSolution && !isSolvingThis ? theme.cardElevated : theme.accent)
                                .overlay(
                                    Capsule().stroke(theme.cardBorder, lineWidth: hasValidSolution && !isSolvingThis ? 1 : 0)
                                )
                        )
                    }
                    .buttonStyle(BounceButtonStyle())
                    .disabled(isSolvingThis)
                }
            }
            .padding(.leading, 36)
        }
        .padding(16)
        .background(
            RoundedRectangle(cornerRadius: 22)
                .fill(theme.cardDark.opacity(0.92))
                .overlay(
                    RoundedRectangle(cornerRadius: 22)
                        .stroke(isSolvingThis ? theme.accent : theme.cardBorder, lineWidth: isSolvingThis ? 1.5 : 1)
                )
        )
    }
}

// MARK: - Карточка готового решения + Режим шпаргалки (Stealth)
struct HomeworkSolutionSheet: View {
    let homeworkId: String
    @EnvironmentObject var service: MeshService
    @EnvironmentObject var theme: ThemeManager
    @Environment(\.dismiss) var dismiss
    @State private var stealthMode = false
    @State private var copiedBadge = false

    var currentItem: HomeworkItem? {
        service.homeworks.first(where: { $0.id == homeworkId })
    }

    var isSolvingThis: Bool {
        service.solvingItemIds.contains(homeworkId)
    }

    var body: some View {
        NavigationStack {
            ZStack {
                Color.black.ignoresSafeArea()

                if let item = currentItem {
                    ScrollView {
                        VStack(alignment: .leading, spacing: 14) {
                            if !stealthMode {
                                VStack(alignment: .leading, spacing: 8) {
                                    Text("ЗАДАНИЕ · \(item.relativeDayBadge)")
                                        .font(.system(size: 11, weight: .bold, design: .monospaced))
                                        .foregroundStyle(theme.textSecondary)
                                    Text(item.task)
                                        .font(.system(size: 15))
                                        .foregroundStyle(.white)
                                }
                                .padding(16)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .background(
                                    RoundedRectangle(cornerRadius: 20)
                                        .fill(theme.cardDark)
                                        .overlay(RoundedRectangle(cornerRadius: 20).stroke(theme.cardBorder, lineWidth: 1))
                                )

                                Button {
                                    theme.hapticMedium()
                                    Task { await service.solveSingleHomework(id: item.id) }
                                } label: {
                                    HStack(spacing: 10) {
                                        if isSolvingThis {
                                            DotMatrixLoader(color: theme.onAccent, dotSize: 3.0)
                                            Text("Решаю по шаблону...")
                                        } else if !item.solution.isEmpty && !item.isErrorSolution {
                                            Image(systemName: "arrow.clockwise")
                                            Text("Перерешать урок")
                                        } else {
                                            Image(systemName: "bolt.fill")
                                            Text("Решить урок 1 кнопкой")
                                        }
                                    }
                                    .font(.system(size: 15, weight: .bold))
                                    .foregroundStyle(theme.onAccent)
                                    .frame(maxWidth: .infinity)
                                    .padding(.vertical, 14)
                                    .background(Capsule().fill(theme.accent))
                                }
                                .buttonStyle(BounceButtonStyle())
                                .disabled(isSolvingThis)
                            }

                            if !stealthMode && !item.attachedPageImages.isEmpty {
                                NothingSectionHeader(title: "Файлы / Учебник", trailing: "\(item.attachedPageImages.count) стр.")
                                ScrollView(.horizontal, showsIndicators: false) {
                                    HStack(spacing: 10) {
                                        ForEach(Array(item.attachedPageImages.enumerated()), id: \.offset) { _, data in
                                            if let uiImg = UIImage(data: data) {
                                                Image(uiImage: uiImg)
                                                    .resizable()
                                                    .scaledToFit()
                                                    .frame(height: 210)
                                                    .clipShape(RoundedRectangle(cornerRadius: 14))
                                                    .overlay(RoundedRectangle(cornerRadius: 14).stroke(theme.cardBorder, lineWidth: 1))
                                            }
                                        }
                                    }
                                }
                            }

                            HStack {
                                NothingSectionHeader(title: stealthMode ? "Шпаргалка" : "Краткое решение", trailing: "")
                                if !item.solution.isEmpty {
                                    Button {
                                        UIPasteboard.general.string = item.solution
                                        theme.hapticSuccess()
                                        copiedBadge = true
                                        DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) { copiedBadge = false }
                                    } label: {
                                        Text(copiedBadge ? "Скопировано!" : "Копировать")
                                            .font(.system(size: 11, weight: .bold, design: .monospaced))
                                            .foregroundStyle(theme.accent)
                                    }
                                }
                            }

                            if isSolvingThis && item.solution.isEmpty {
                                HStack(spacing: 12) {
                                    DotMatrixLoader(color: theme.accent, dotSize: 3.5)
                                    Text("Решаю кратко по шаблону...")
                                        .font(.system(size: 14))
                                        .foregroundStyle(theme.textSecondary)
                                }
                                .padding(18)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .background(
                                    RoundedRectangle(cornerRadius: 20)
                                        .fill(theme.cardDark)
                                        .overlay(RoundedRectangle(cornerRadius: 20).stroke(theme.cardBorder, lineWidth: 1))
                                )
                            } else if item.solution.isEmpty {
                                Text("Нажмите кнопку выше, чтобы получить краткое решение.")
                                    .font(.system(size: 14))
                                    .foregroundStyle(theme.textSecondary)
                                    .padding(16)
                                    .frame(maxWidth: .infinity, alignment: .leading)
                                    .background(
                                        RoundedRectangle(cornerRadius: 20)
                                            .fill(theme.cardDark)
                                            .overlay(RoundedRectangle(cornerRadius: 20).stroke(theme.cardBorder, lineWidth: 1))
                                    )
                            } else {
                                Text(LocalizedStringKey(item.solution))
                                    .font(.system(size: stealthMode ? 13 : 15.5, design: stealthMode ? .monospaced : .default))
                                    .foregroundStyle(stealthMode ? .white.opacity(0.85) : .white)
                                    .textSelection(.enabled)
                                    .padding(stealthMode ? 12 : 16)
                                    .frame(maxWidth: .infinity, alignment: .leading)
                                    .background(
                                        RoundedRectangle(cornerRadius: 20)
                                            .fill(stealthMode ? Color.black : theme.cardDark)
                                            .overlay(
                                                RoundedRectangle(cornerRadius: 20)
                                                    .stroke(item.isErrorSolution ? Color.red.opacity(0.6) : theme.cardBorder, lineWidth: 1)
                                            )
                                    )
                            }
                        }
                        .padding(16)
                    }
                    .navigationTitle(item.subject)
                    .navigationBarTitleDisplayMode(.inline)
                    .toolbar {
                        ToolbarItem(placement: .topBarLeading) {
                            Button {
                                theme.hapticLight()
                                withAnimation { stealthMode.toggle() }
                            } label: {
                                Image(systemName: stealthMode ? "eye.slash.fill" : "eye")
                                    .foregroundStyle(stealthMode ? theme.accent : .white)
                            }
                        }
                        ToolbarItem(placement: .topBarTrailing) {
                            Button("Закрыть") { dismiss() }
                                .foregroundStyle(.white)
                        }
                    }
                }
            }
        }
        .preferredColorScheme(.dark)
    }
}
