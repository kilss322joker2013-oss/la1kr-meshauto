import SwiftUI

struct LessonsView: View {
    @EnvironmentObject private var store: AppStore

    var body: some View {
        ScrollView(showsIndicators: false) {
            VStack(spacing: 14) {
                headerRow
                daySelector
                lessonsList
            }
            .padding(.horizontal, 16)
            .padding(.top, 10)
            .padding(.bottom, 104)
        }
    }

    private var headerRow: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text("Уроки")
                .font(.system(size: 28, weight: .bold))
                .foregroundStyle(.white)
            Text(store.selectedWeekDay.fullTitle)
                .font(.system(size: 13))
                .foregroundStyle(DesignTokens.textMuted)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var daySelector: some View {
        SpringSegmentedPicker(
            items: WeekDay.allCases,
            selection: store.selectedWeekDay,
            title: { $0.rawValue },
            accent: store.theme.accent.color,
            onColor: store.theme.accent.onColor
        ) { day in
            store.selectedWeekDay = day
        }
    }

    private var lessonsList: some View {
        let items = store.lessons(for: store.selectedWeekDay)
        let activeID = store.currentLessonInfo().0?.id

        return Group {
            if items.isEmpty {
                VStack(spacing: 8) {
                    Image(systemName: "moon.zzz")
                        .font(.system(size: 26, weight: .light))
                        .foregroundStyle(DesignTokens.textMuted)
                    Text("В этот день уроков нет")
                        .font(.system(size: 14, weight: .medium))
                        .foregroundStyle(DesignTokens.textMuted)
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 44)
                .oledCard(theme: store.theme, radius: 18)
            } else {
                LazyVStack(spacing: 10) {
                    ForEach(items) { lesson in
                        let isCurrent = (lesson.id == activeID)
                            && (store.selectedWeekDay == AppStore.todayWeekDay())
                HStack(spacing: 12) {
                    Text("\(lesson.number)")
                        .font(.system(size: 15, weight: .bold, design: .monospaced))
                        .monospacedDigit()
                        .foregroundStyle(
                            isCurrent ? store.theme.accent.onColor : .white
                        )
                        .frame(width: 34, height: 34)
                        .background(
                            isCurrent
                                ? store.theme.accent.color
                                : Color.white.opacity(0.08)
                        )
                        .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))

                    VStack(alignment: .leading, spacing: 3) {
                        HStack(spacing: 6) {
                            Text(lesson.subject)
                                .font(.system(size: 15, weight: .semibold))
                                .foregroundStyle(.white)
                            if isCurrent {
                                Text("СЕЙЧАС")
                                    .font(.system(size: 9, weight: .bold, design: .monospaced))
                                    .foregroundStyle(store.theme.accent.color)
                            }
                        }
                        Text("\(lesson.timeRange) · Каб. \(lesson.room)")
                            .font(.system(size: 12, design: .monospaced))
                            .monospacedDigit()
                            .foregroundStyle(DesignTokens.textMuted)
                    }

                    Spacer()
                }
                .padding(14)
                    .oledCard(theme: store.theme, radius: 16)
                    }
                }
            }
        }
    }
}