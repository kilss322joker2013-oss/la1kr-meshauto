import SwiftUI
import UIKit

struct WallView: View {
    @EnvironmentObject private var store: AppStore
    @State private var currentExcuse: String = SampleData.excuses[0]

    var body: some View {
        ScrollView(showsIndicators: false) {
            VStack(spacing: store.theme.compactDensity ? 11 : 16) {
                headerDateBlock
                clockBlock
                currentLessonPill
                if store.theme.showKrBanner {
                    krBanner
                }
                assistantCard
                dropsGridSection
                if store.theme.showExcuseCard {
                    excuseCard
                }
                progressBarCard
            }
            .padding(.horizontal, 16)
            .padding(.top, 10)
            .padding(.bottom, 104)
        }
    }

    private var headerDateBlock: some View {
        Text(formattedHeaderDate())
            .font(.system(size: 11, weight: .semibold, design: .monospaced))
            .tracking(1.1)
            .foregroundStyle(DesignTokens.textMuted)
            .frame(maxWidth: .infinity, alignment: .center)
    }

    private var clockBlock: some View {
        TimelineView(.periodic(from: .now, by: 1.0)) { tl in
            DotMatrixClockView(
                timeString: formatClock(tl.date),
                style: store.theme.clockStyle,
                accent: store.theme.accent.color,
                step: 8.5
            )
            .padding(.vertical, 6)
        }
    }

    private var currentLessonPill: some View {
        let info = store.currentLessonInfo()
        let text: String = {
            if let lesson = info.0 {
                return "СЕЙЧАС: \(lesson.subject) · осталось \(info.1) мин"
            }
            return "СЕЙЧАС: Уроки окончены"
        }()

        return HStack(spacing: 8) {
            Circle()
                .fill(info.0 != nil ? store.theme.accent.color : DesignTokens.textMuted)
                .frame(width: 6, height: 6)
            Text(text)
                .font(.system(size: 12, weight: .medium))
                .monospacedDigit()
                .foregroundStyle(.white)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 8)
        .oledCard(theme: store.theme, radius: 999)
    }

    private var krBanner: some View {
        let works = store.unsolvedControlWorks()
        guard !works.isEmpty else { return AnyView(EmptyView()) }
        let subjects = Array(Set(works.map { $0.shortSubject })).sorted().joined(separator: ", ")

        return AnyView(
            Button {
                store.homeworkFilter = .control
                store.selectedTab = .homework
            } label: {
                HStack(spacing: 12) {
                    Circle()
                        .fill(DesignTokens.alertRed)
                        .frame(width: 8, height: 8)

                    VStack(alignment: .leading, spacing: 2) {
                        Text("КОНТРОЛЬНЫЕ · \(works.count)")
                            .font(.system(size: 10, weight: .bold, design: .monospaced))
                            .tracking(0.9)
                            .foregroundStyle(DesignTokens.alertRed)
                        Text(subjects)
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundStyle(.white)
                            .lineLimit(1)
                    }

                    Spacer()

                    Image(systemName: "chevron.right")
                        .font(.system(size: 12, weight: .bold))
                        .foregroundStyle(DesignTokens.alertRed.opacity(0.85))
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 12)
                .background(DesignTokens.alertRed.opacity(0.08))
                .clipShape(RoundedRectangle(cornerRadius: CGFloat(store.theme.cardRadius), style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: CGFloat(store.theme.cardRadius), style: .continuous)
                        .strokeBorder(DesignTokens.alertRed.opacity(0.65), lineWidth: CGFloat(store.theme.borderWidth))
                )
            }
            .buttonStyle(.plain)
        )
    }

    private var assistantCard: some View {
        Button {
            store.showAssistant = true
        } label: {
            HStack(spacing: 14) {
                DotMatrixIconView(accent: store.theme.accent.color, size: 30)

                VStack(alignment: .leading, spacing: 2) {
                    Text("Ассистент")
                        .font(.system(size: 16, weight: .semibold))
                        .foregroundStyle(.white)
                    Text("спроси или поручи что угодно")
                        .font(.system(size: 12))
                        .foregroundStyle(DesignTokens.textMuted)
                }

                Spacer()

                Image(systemName: "arrow.right")
                    .font(.system(size: 15, weight: .bold))
                    .foregroundStyle(store.theme.accent.onColor)
                    .frame(width: 36, height: 36)
                    .background(store.theme.accent.color)
                    .clipShape(Circle())
            }
            .padding(16)
            .oledCard(theme: store.theme)
        }
        .buttonStyle(.plain)
    }

    private var dropsGridSection: some View {
        let drops = store.activeDrops()
        let columns = [
            GridItem(.flexible(), spacing: 12),
            GridItem(.flexible(), spacing: 12),
            GridItem(.flexible(), spacing: 12)
        ]

        return VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("КАПЛИ · НА ЗАВТРА")
                    .font(.system(size: 11, weight: .semibold, design: .monospaced))
                    .tracking(0.9)
                    .foregroundStyle(DesignTokens.textMuted)
                Spacer()
                Text(pluralDrops(drops.count))
                    .font(.system(size: 11, weight: .semibold, design: .monospaced))
                    .monospacedDigit()
                    .foregroundStyle(store.theme.accent.color)
            }

            if drops.isEmpty {
                Text("На завтра всё закрыто")
                    .font(.system(size: 13, weight: .medium))
                    .foregroundStyle(DesignTokens.textMuted)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 24)
            } else {
                LazyVGrid(columns: columns, spacing: 14) {
                    ForEach(Array(drops.enumerated()), id: \.element.id) { idx, item in
                        DropCircleButton(
                            item: item,
                            index: idx,
                            animationMode: store.theme.dropAnimation,
                            speed: store.theme.animSpeed,
                            accent: store.theme.accent.color
                        ) {
                            store.selectedHomework = item
                        }
                    }
                }
                .padding(.vertical, 6)
            }
        }
        .padding(16)
        .oledCard(theme: store.theme)
    }

    private var excuseCard: some View {
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 4) {
                Text("ГЕНЕРАТОР ОТМАЗОК")
                    .font(.system(size: 10, weight: .semibold, design: .monospaced))
                    .tracking(0.9)
                    .foregroundStyle(DesignTokens.textMuted)
                Text(currentExcuse)
                    .font(.system(size: 13, weight: .medium))
                    .foregroundStyle(.white)
                    .lineLimit(2)
            }

            Spacer()

            Button {
                UIPasteboard.general.string = currentExcuse
                store.showToast("Отмазка скопирована")
                currentExcuse = store.nextExcuse()
            } label: {
                Text("Копия")
                    .font(.system(size: 12, weight: .bold))
                    .foregroundStyle(store.theme.accent.onColor)
                    .padding(.horizontal, 14)
                    .padding(.vertical, 8)
                    .background(store.theme.accent.color)
                    .clipShape(Capsule())
            }
            .buttonStyle(.plain)
        }
        .padding(14)
        .oledCard(theme: store.theme, radius: 18)
    }

    private var progressBarCard: some View {
        let total = max(1, store.homework.count)
        let solved = store.solvedCount
        let ratio = CGFloat(solved) / CGFloat(total)

        return VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text("РЕШЕНО: \(solved) / \(store.homework.count)")
                    .font(.system(size: 11, weight: .semibold, design: .monospaced))
                    .monospacedDigit()
                    .foregroundStyle(.white)
                Spacer()
                Text("\(Int(ratio * 100))%")
                    .font(.system(size: 11, weight: .semibold, design: .monospaced))
                    .monospacedDigit()
                    .foregroundStyle(DesignTokens.textMuted)
            }

            GeometryReader { geo in
                ZStack(alignment: .leading) {
                    Capsule()
                        .fill(Color.white.opacity(0.12))
                    Capsule()
                        .fill(store.theme.accent.color)
                        .frame(width: max(6, geo.size.width * ratio))
                }
            }
            .frame(height: 6)
        }
        .padding(14)
        .oledCard(theme: store.theme, radius: 18)
    }

    private static let clockFormatter: DateFormatter = {
        let f = DateFormatter()
        f.dateFormat = "HH:mm"
        return f
    }()

    private static let headerDateFormatter: DateFormatter = {
        let f = DateFormatter()
        f.locale = Locale(identifier: "ru_RU")
        f.dateFormat = "EEE, d MMMM"
        return f
    }()

    private func formatClock(_ date: Date) -> String {
        Self.clockFormatter.string(from: date)
    }

    private func formattedHeaderDate() -> String {
        let now = Date()
        let week = Calendar.current.component(.weekOfYear, from: now)
        return "\(Self.headerDateFormatter.string(from: now).uppercased()) · НЕДЕЛЯ \(week)"
    }

    private func pluralDrops(_ count: Int) -> String {
        let mod10 = count % 10
        let mod100 = count % 100
        let word: String
        if mod10 == 1 && mod100 != 11 {
            word = "КАПЛЯ"
        } else if (2...4).contains(mod10) && !(12...14).contains(mod100) {
            word = "КАПЛИ"
        } else {
            word = "КАПЕЛЬ"
        }
        return "\(count) \(word)"
    }
}

private struct DropCircleButton: View {
    let item: HomeworkItem
    let index: Int
    let animationMode: DropAnimation
    let speed: Double
    let accent: Color
    let onTap: () -> Void

    var body: some View {
        TimelineView(.periodic(from: .now, by: 1.0 / 30.0)) { tl in
            let t = tl.date.timeIntervalSinceReferenceDate * max(0.4, speed)
            let phase = Double(index) * 1.15
            let ox: CGFloat = animationMode == .orbit
                ? CGFloat(cos(t * 1.2 + phase) * 3.5) : 0
            let oy: CGFloat = {
                switch animationMode {
                case .levitate: return CGFloat(sin(t * 1.4 + phase) * 3.8)
                case .orbit: return CGFloat(sin(t * 1.2 + phase) * 3.5)
                case .pulse: return 0
                }
            }()
            let scale: CGFloat = animationMode == .pulse
                ? CGFloat(1.0 + sin(t * 2.0 + phase) * 0.045) : 1.0

            let strokeColor: Color = item.isControlWork
                ? DesignTokens.alertRed
                : (item.isImportant ? accent : Color.white.opacity(0.65))
            let strokeWidth: CGFloat = (item.isControlWork || item.isImportant) ? 1.5 : 1

            Button(action: onTap) {
                VStack(spacing: 3) {
                    if item.isControlWork {
                        Circle()
                            .fill(DesignTokens.alertRed)
                            .frame(width: 5, height: 5)
                    }
                    Text(item.shortSubject)
                        .font(.system(size: 13, weight: .bold))
                        .foregroundStyle(.white)
                    Text(item.isControlWork ? "К/Р" : item.dueLabel)
                        .font(.system(size: 10, weight: item.isControlWork ? .bold : .medium))
                        .monospacedDigit()
                        .foregroundStyle(item.isControlWork ? DesignTokens.alertRed : DesignTokens.textMuted)
                }
                .frame(width: 82, height: 82)
                .background(Color.black)
                .clipShape(Circle())
                .overlay(
                    Circle()
                        .strokeBorder(strokeColor, lineWidth: strokeWidth)
                )
                .scaleEffect(scale)
                .offset(x: ox, y: oy)
            }
            .buttonStyle(.plain)
        }
        .frame(height: 92)
    }
}