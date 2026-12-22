import SwiftUI

struct GradesView: View {
    @EnvironmentObject private var store: AppStore

    @State private var calcSubject: String = "Алгебра"
    @State private var calcWeight: Int = 1
    @State private var calcAdded: [(Int, Int)] = []

    var body: some View {
        ScrollView(showsIndicators: false) {
            VStack(spacing: 14) {
                headerBlock
                subTabBar

                switch store.gradesSubTab {
                case .all:
                    allGradesSection
                case .week:
                    weekGradesSection
                case .calculator:
                    calculatorSection
                }
            }
            .padding(.horizontal, 16)
            .padding(.top, 10)
            .padding(.bottom, 104)
        }
        .onAppear {
            syncCalcSubject()
        }
        .onChange(of: store.grades) { _, _ in
            syncCalcSubject()
        }
    }

    private func syncCalcSubject() {
        let subjects = store.gradeSubjects()
        if !subjects.contains(calcSubject), let first = subjects.first {
            calcSubject = first
        }
    }

    private var headerBlock: some View {
        let avg = store.overallAverage()
        return HStack(alignment: .bottom) {
            VStack(alignment: .leading, spacing: 2) {
                Text("Оценки")
                    .font(.system(size: 28, weight: .bold))
                    .foregroundStyle(.white)
                Text(String(format: "%.2f", avg).replacingOccurrences(of: ".", with: ","))
                    .font(.system(size: 36, weight: .bold, design: .rounded))
                    .monospacedDigit()
                    .foregroundStyle(store.theme.accent.color)
            }

            Spacer()

            Text(
                "Порог 5: " + String(format: "%.2f", store.gradeThresholdFive)
                    .replacingOccurrences(of: ".", with: ",")
            )
            .font(.system(size: 11, weight: .semibold, design: .monospaced))
            .monospacedDigit()
            .foregroundStyle(.white)
            .padding(.horizontal, 12)
            .padding(.vertical, 7)
            .background(Color.black)
            .clipShape(Capsule())
            .overlay(
                Capsule()
                    .strokeBorder(DesignTokens.borderStrong, lineWidth: 1)
            )
        }
    }

    private var subTabBar: some View {
        SpringSegmentedPicker(
            items: GradesSubTab.allCases,
            selection: store.gradesSubTab,
            title: { $0.rawValue },
            accent: store.theme.accent.color,
            onColor: store.theme.accent.onColor
        ) { next in
            store.gradesSubTab = next
        }
    }

    // MARK: - Все оценки

    private var allGradesSection: some View {
        let subjects = store.gradeSubjects()
        return LazyVStack(spacing: 12) {
            ForEach(subjects, id: \.self) { subject in
                let items = store.grades.filter { $0.subject == subject }
                let avg = store.weightedAverage(for: items)
                let need = store.gradesNeededForFive(items: items)

                VStack(alignment: .leading, spacing: 10) {
                    HStack(alignment: .firstTextBaseline) {
                        VStack(alignment: .leading, spacing: 3) {
                            Text(subject.uppercased())
                                .font(.system(size: 12, weight: .bold, design: .monospaced))
                                .tracking(0.8)
                                .foregroundStyle(.white)
                            Text(
                                need == 0
                                    ? "Порог «5» выполнен ✓"
                                    : "До «5» нужно: \(need) шт."
                            )
                            .font(.system(size: 11))
                            .foregroundStyle(
                                need == 0
                                    ? Color(hex: 0x4ADE80)
                                    : DesignTokens.textMuted
                            )
                        }

                        Spacer()

                        Text(
                            String(format: "%.2f", avg)
                                .replacingOccurrences(of: ".", with: ",")
                        )
                        .font(.system(size: 24, weight: .bold))
                        .monospacedDigit()
                        .foregroundStyle(.white)
                    }

                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 8) {
                            ForEach(items) { g in
                                GradeSquareTile(value: g.value, weight: g.weight)
                            }
                        }
                    }
                }
                .padding(14)
                .oledCard(theme: store.theme, radius: 18)
            }
        }
    }

    // MARK: - Неделя

    private var weekGradesSection: some View {
        let days = WeekDay.allCases.filter { d in
            store.selectedGradeDay == nil || store.selectedGradeDay == d
        }

        return VStack(spacing: 12) {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 6) {
                    dayChip(title: "Все", active: store.selectedGradeDay == nil) {
                        store.selectedGradeDay = nil
                    }
                    ForEach(WeekDay.allCases) { d in
                        dayChip(
                            title: d.rawValue,
                            active: store.selectedGradeDay == d
                        ) {
                            store.selectedGradeDay = d
                        }
                    }
                }
            }

            ForEach(days) { day in
                let items = store.grades.filter { $0.day == day }
                if !items.isEmpty {
                    VStack(alignment: .leading, spacing: 10) {
                        Text("\(day.fullTitle) · \(items.first?.dateLabel ?? "")")
                            .font(.system(size: 12, weight: .semibold, design: .monospaced))
                            .foregroundStyle(DesignTokens.textMuted)

                        ForEach(items) { g in
                            HStack(spacing: 12) {
                                GradeSquareTile(value: g.value, weight: g.weight)
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(g.subject)
                                        .font(.system(size: 14, weight: .semibold))
                                        .foregroundStyle(.white)
                                    Text(g.comment)
                                        .font(.system(size: 12))
                                        .foregroundStyle(DesignTokens.textMuted)
                                }
                                Spacer()
                            }
                        }
                    }
                    .padding(14)
                    .oledCard(theme: store.theme, radius: 18)
                }
            }
        }
    }

    private func dayChip(
        title: String,
        active: Bool,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            Text(title)
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(active ? store.theme.accent.onColor : .white)
                .padding(.horizontal, 12)
                .padding(.vertical, 6)
                .background(active ? store.theme.accent.color : Color.black)
                .clipShape(Capsule())
                .overlay(
                    Capsule()
                        .strokeBorder(
                            active ? Color.clear : DesignTokens.borderStrong,
                            lineWidth: 1
                        )
                )
        }
        .buttonStyle(.plain)
    }

    // MARK: - Калькулятор (песочница)

    private var calculatorSection: some View {
        let subjects = store.gradeSubjects()
        let realItems = store.grades.filter { $0.subject == calcSubject }
        let realAvg = store.weightedAverage(for: realItems)
        let simItems = realItems + calcAdded.map {
            GradeItem(
                subject: calcSubject,
                value: $0.0,
                weight: $0.1,
                day: .mon,
                dateLabel: "Тест",
                comment: "Прогноз"
            )
        }
        let simAvg = store.weightedAverage(for: simItems)

        return VStack(alignment: .leading, spacing: 14) {
            Text("ПЕСОЧНИЦА · Не влияет на реальные оценки")
                .font(.system(size: 10, weight: .bold, design: .monospaced))
                .foregroundStyle(store.theme.accent.color)
                .padding(.horizontal, 10)
                .padding(.vertical, 6)
                .background(Color.white.opacity(0.06))
                .clipShape(Capsule())

            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 6) {
                    ForEach(subjects, id: \.self) { sub in
                        dayChip(title: sub, active: calcSubject == sub) {
                            calcSubject = sub
                            calcAdded = []
                        }
                    }
                }
            }

            HStack {
                Text(
                    String(format: "%.2f", realAvg).replacingOccurrences(of: ".", with: ",")
                    + " → "
                    + String(format: "%.2f", simAvg).replacingOccurrences(of: ".", with: ",")
                )
                .font(.system(size: 28, weight: .bold))
                .monospacedDigit()
                .foregroundStyle(.white)
                .contentTransition(.numericText())

                Spacer()

                if !calcAdded.isEmpty {
                    Button("Сброс") {
                        withAnimation { calcAdded = [] }
                    }
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(DesignTokens.textMuted)
                }
            }

            HStack(spacing: 8) {
                ForEach([1, 2, 3], id: \.self) { w in
                    dayChip(title: "×\(w)", active: calcWeight == w) {
                        calcWeight = w
                    }
                }
                Spacer()
            }

            HStack(spacing: 10) {
                ForEach([5, 4, 3, 2], id: \.self) { val in
                    Button {
                        withAnimation(.spring(response: 0.28, dampingFraction: 0.8)) {
                            calcAdded.append((val, calcWeight))
                        }
                    } label: {
                        Text("+\(val)")
                            .font(.system(size: 16, weight: .bold))
                            .monospacedDigit()
                            .foregroundStyle(DesignTokens.gradeColor(val))
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 12)
                            .background(Color.black)
                            .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                            .overlay(
                                RoundedRectangle(cornerRadius: 12, style: .continuous)
                                    .strokeBorder(DesignTokens.gradeColor(val).opacity(0.8), lineWidth: 1)
                            )
                    }
                    .buttonStyle(.plain)
                }
            }

            if !calcAdded.isEmpty {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        ForEach(Array(calcAdded.enumerated()), id: \.offset) { _, pair in
                            GradeSquareTile(value: pair.0, weight: pair.1)
                        }
                    }
                }
            }
        }
        .padding(14)
        .oledCard(theme: store.theme, radius: 18)
    }
}

private struct GradeSquareTile: View {
    let value: Int
    let weight: Int

    var body: some View {
        let color = DesignTokens.gradeColor(value)
        VStack(spacing: 2) {
            Text("\(value)")
                .font(.system(size: 20, weight: .bold))
                .monospacedDigit()
                .foregroundStyle(color)

            HStack(spacing: 3) {
                ForEach(0..<min(max(weight, 1), 3), id: \.self) { _ in
                    Circle()
                        .fill(color)
                        .frame(width: 4, height: 4)
                }
            }
        }
        .frame(width: 46, height: 46)
        .background(Color.black)
        .clipShape(RoundedRectangle(cornerRadius: 11, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 11, style: .continuous)
                .strokeBorder(color.opacity(0.85), lineWidth: 1)
        )
    }
}