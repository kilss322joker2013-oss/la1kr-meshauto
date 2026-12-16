import SwiftUI
import UIKit

// MARK: - Пресеты кастомизации
enum AccentPreset: String, CaseIterable, Identifiable {
    case pureWhite = "Nothing White"
    case nothingRed = "Nothing Red"
    case cyberCyan = "Cyber Cyan"
    case matrixGreen = "Matrix Green"
    case neonPurple = "Neon Purple"
    case amberGold = "Amber Gold"

    var id: String { rawValue }

    var color: Color {
        switch self {
        case .pureWhite: return .white
        case .nothingRed: return Color(red: 0.92, green: 0.14, blue: 0.18)
        case .cyberCyan: return Color(red: 0.15, green: 0.88, blue: 0.98)
        case .matrixGreen: return Color(red: 0.20, green: 0.95, blue: 0.45)
        case .neonPurple: return Color(red: 0.72, green: 0.38, blue: 1.0)
        case .amberGold: return Color(red: 1.0, green: 0.76, blue: 0.18)
        }
    }

    var textOnAccent: Color {
        switch self {
        case .nothingRed, .neonPurple: return .white
        default: return .black
        }
    }
}

enum AmbientWeatherEffect: String, CaseIterable, Identifiable {
    case none = "Выкл"
    case blizzard = "Метель"
    case wind = "Ветер"
    case matrix = "Матрица"
    case stars = "Звёзды"
    case embers = "Искры"
    case glyphs = "Глифы"

    var id: String { rawValue }

    var icon: String {
        switch self {
        case .none: return "nosign"
        case .blizzard: return "snowflake"
        case .wind: return "wind"
        case .matrix: return "circle.grid.3x3.fill"
        case .stars: return "sparkles"
        case .embers: return "flame.fill"
        case .glyphs: return "scope"
        }
    }
}

enum ClockDisplayStyle: String, CaseIterable, Identifiable {
    case dotMatrix = "Матрица"
    case neonOutline = "Контур"
    case monoMinimal = "Минимал"
    case hidden = "Скрыть"

    var id: String { rawValue }
}

enum BubbleShapeStyle: String, CaseIterable, Identifiable {
    case circle = "Капли"
    case squircle = "Плитки"
    case capsule = "Капсулы"

    var id: String { rawValue }
}

enum BubbleMotionStyle: String, CaseIterable, Identifiable {
    case levitate = "Левитация"
    case orbit = "Орбита"
    case pulse = "Пульс"

    var id: String { rawValue }
}

// MARK: - Менеджер полной кастомизации
@MainActor
final class ThemeManager: ObservableObject {
    static let shared = ThemeManager()

    @Published var accentPreset: AccentPreset {
        didSet { UserDefaults.standard.set(accentPreset.rawValue, forKey: "tm_accent") }
    }
    @Published var weatherEffect: AmbientWeatherEffect {
        didSet { UserDefaults.standard.set(weatherEffect.rawValue, forKey: "tm_weather") }
    }
    @Published var effectIntensity: Double {
        didSet { UserDefaults.standard.set(effectIntensity, forKey: "tm_intensity") }
    }
    @Published var clockStyle: ClockDisplayStyle {
        didSet { UserDefaults.standard.set(clockStyle.rawValue, forKey: "tm_clock") }
    }
    @Published var bubbleShape: BubbleShapeStyle {
        didSet { UserDefaults.standard.set(bubbleShape.rawValue, forKey: "tm_bshape") }
    }
    @Published var bubbleMotion: BubbleMotionStyle {
        didSet { UserDefaults.standard.set(bubbleMotion.rawValue, forKey: "tm_bmotion") }
    }
    @Published var neonBorders: Bool {
        didSet { UserDefaults.standard.set(neonBorders, forKey: "tm_neon") }
    }
    @Published var hapticsEnabled: Bool {
        didSet { UserDefaults.standard.set(hapticsEnabled, forKey: "tm_haptics") }
    }
    @Published var customWallTag: String {
        didSet { UserDefaults.standard.set(customWallTag, forKey: "tm_tag") }
    }
    @Published var turboClockEasterEgg: Bool = false

    let bg = Color.black
    let cardDark = Color(white: 0.085)
    let cardElevated = Color(white: 0.14)
    let textPrimary = Color.white
    let textSecondary = Color.white.opacity(0.55)

    var accent: Color { accentPreset.color }
    var onAccent: Color { accentPreset.textOnAccent }
    var cardBorder: Color {
        neonBorders ? accent.opacity(0.45) : Color.white.opacity(0.20)
    }

    init() {
        self.accentPreset = AccentPreset(rawValue: UserDefaults.standard.string(forKey: "tm_accent") ?? "") ?? .pureWhite
        self.weatherEffect = AmbientWeatherEffect(rawValue: UserDefaults.standard.string(forKey: "tm_weather") ?? "") ?? .blizzard
        let savedIntensity = UserDefaults.standard.double(forKey: "tm_intensity")
        self.effectIntensity = savedIntensity == 0 ? 0.65 : savedIntensity
        self.clockStyle = ClockDisplayStyle(rawValue: UserDefaults.standard.string(forKey: "tm_clock") ?? "") ?? .dotMatrix
        self.bubbleShape = BubbleShapeStyle(rawValue: UserDefaults.standard.string(forKey: "tm_bshape") ?? "") ?? .circle
        self.bubbleMotion = BubbleMotionStyle(rawValue: UserDefaults.standard.string(forKey: "tm_bmotion") ?? "") ?? .levitate
        self.neonBorders = UserDefaults.standard.bool(forKey: "tm_neon")
        if UserDefaults.standard.object(forKey: "tm_haptics") == nil {
            self.hapticsEnabled = true
        } else {
            self.hapticsEnabled = UserDefaults.standard.bool(forKey: "tm_haptics")
        }
        self.customWallTag = UserDefaults.standard.string(forKey: "tm_tag") ?? "NOTHING OS · МЭШ"
    }

    func resetDefaults() {
        accentPreset = .pureWhite
        weatherEffect = .blizzard
        effectIntensity = 0.65
        clockStyle = .dotMatrix
        bubbleShape = .circle
        bubbleMotion = .levitate
        neonBorders = false
        hapticsEnabled = true
        customWallTag = "NOTHING OS · МЭШ"
        hapticSuccess()
    }

    func hapticLight() {
        guard hapticsEnabled else { return }
        UIImpactFeedbackGenerator(style: .light).impactOccurred()
    }

    func hapticMedium() {
        guard hapticsEnabled else { return }
        UIImpactFeedbackGenerator(style: .medium).impactOccurred()
    }

    func hapticSuccess() {
        guard hapticsEnabled else { return }
        UINotificationFeedbackGenerator().notificationOccurred(.success)
    }
}

// MARK: - Фоновые живые эффекты (Метель, Ветер, Матрица, Звёзды, Искры, Глифы)
struct AmbientEffectCanvas: View {
    @EnvironmentObject var theme: ThemeManager

    var body: some View {
        if theme.weatherEffect == .none {
            EmptyView()
        } else {
            TimelineView(.animation) { timeline in
                let t = timeline.date.timeIntervalSinceReferenceDate
                let effect = theme.weatherEffect
                let intensity = theme.effectIntensity
                let accent = theme.accent

                Canvas { context, size in
                    let w = Double(size.width)
                    let h = Double(size.height)
                    guard w > 0, h > 0 else { return }

                    switch effect {
                    case .none:
                        break

                    case .blizzard:
                        let count = Int(45.0 + intensity * 85.0)
                        for i in 0..<count {
                            let seed = Double(i) * 17.31
                            let speedY = 75.0 + Double(i % 7) * 28.0
                            let speedX = 55.0 + sin(t * 0.9 + seed) * 35.0
                            let x = (seed * 53.0 + t * speedX).truncatingRemainder(dividingBy: w + 40.0) - 20.0
                            let y = (seed * 91.0 + t * speedY).truncatingRemainder(dividingBy: h + 20.0) - 10.0
                            let radius = 1.3 + Double(i % 4) * 0.7
                            let alpha = (0.18 + Double(i % 5) * 0.08) * intensity
                            let rect = CGRect(x: x, y: y, width: radius * 2.0, height: radius * 2.0)
                            context.fill(Path(ellipseIn: rect), with: .color(.white.opacity(alpha)))
                        }

                    case .wind:
                        let count = Int(16.0 + intensity * 26.0)
                        for i in 0..<count {
                            let seed = Double(i) * 29.7
                            let speedX = 240.0 + Double(i % 5) * 90.0
                            let x = (seed * 71.0 + t * speedX).truncatingRemainder(dividingBy: w + 180.0) - 140.0
                            let baseY = (seed * 47.0).truncatingRemainder(dividingBy: h)
                            let waveY = baseY + sin(t * 2.2 + seed) * 10.0
                            let len = 35.0 + Double(i % 4) * 28.0
                            var path = Path()
                            path.move(to: CGPoint(x: x, y: waveY))
                            path.addLine(to: CGPoint(x: x + len, y: waveY - 3.0))
                            let alpha = (0.12 + Double(i % 4) * 0.06) * intensity
                            context.stroke(path, with: .color(accent.opacity(alpha)), lineWidth: 1.2)
                        }

                    case .matrix:
                        let cols = Int(14.0 + intensity * 14.0)
                        let colStep = w / Double(max(cols, 1))
                        for c in 0..<cols {
                            let seed = Double(c) * 13.7
                            let speed = 90.0 + Double(c % 6) * 32.0
                            let headY = (seed * 67.0 + t * speed).truncatingRemainder(dividingBy: h + 160.0)
                            let x = Double(c) * colStep + colStep * 0.5
                            for dot in 0..<8 {
                                let y = headY - Double(dot) * 14.0
                                if y >= 0 && y <= h {
                                    let fade = (1.0 - Double(dot) / 8.0) * 0.45 * intensity
                                    let r = dot == 0 ? 2.6 : 1.9
                                    let rect = CGRect(x: x - r, y: y - r, width: r * 2.0, height: r * 2.0)
                                    context.fill(Path(ellipseIn: rect), with: .color(accent.opacity(fade)))
                                }
                            }
                        }

                    case .stars:
                        let count = Int(35.0 + intensity * 65.0)
                        for i in 0..<count {
                            let seed = Double(i) * 41.13
                            let x = (seed * 83.0).truncatingRemainder(dividingBy: w)
                            let y = (seed * 127.0 + t * 8.0).truncatingRemainder(dividingBy: h)
                            let twinkle = 0.5 + 0.5 * sin(t * 3.2 + seed)
                            let alpha = (0.15 + twinkle * 0.55) * intensity
                            let r = 1.2 + twinkle * 1.4
                            let rect = CGRect(x: x - r, y: y - r, width: r * 2.0, height: r * 2.0)
                            context.fill(Path(ellipseIn: rect), with: .color(accent.opacity(alpha)))
                        }

                    case .embers:
                        let count = Int(25.0 + intensity * 45.0)
                        for i in 0..<count {
                            let seed = Double(i) * 19.9
                            let speedY = 45.0 + Double(i % 6) * 22.0
                            let rawY = (seed * 79.0 + t * speedY).truncatingRemainder(dividingBy: h + 30.0)
                            let y = h - rawY
                            let x = (seed * 61.0 + sin(t * 1.8 + seed) * 22.0).truncatingRemainder(dividingBy: w)
                            let life = max(0.0, min(1.0, y / h))
                            let alpha = life * 0.55 * intensity
                            let r = 1.6 + Double(i % 3) * 0.8
                            let rect = CGRect(x: x - r, y: y - r, width: r * 2.0, height: r * 2.0)
                            context.fill(Path(ellipseIn: rect), with: .color(accent.opacity(alpha)))
                        }

                    case .glyphs:
                        let center = CGPoint(x: w * 0.5, y: h * 0.36)
                        for ring in 0..<4 {
                            let phase = (t * 0.35 + Double(ring) * 0.25).truncatingRemainder(dividingBy: 1.0)
                            let radius = 40.0 + phase * max(w, h) * 0.55
                            let alpha = (1.0 - phase) * 0.24 * intensity
                            let rect = CGRect(x: center.x - radius, y: center.y - radius, width: radius * 2.0, height: radius * 2.0)
                            var circlePath = Path(ellipseIn: rect)
                            circlePath = circlePath.strokedPath(StrokeStyle(lineWidth: 1.2, dash: [6, 8]))
                            context.fill(circlePath, with: .color(accent.opacity(alpha)))
                        }
                    }
                }
            }
            .ignoresSafeArea()
            .allowsHitTesting(false)
        }
    }
}

// MARK: - Точечные элементы интерфейса Nothing OS
struct DotMatrixPrefix: View {
    @EnvironmentObject var theme: ThemeManager

    var body: some View {
        HStack(spacing: 3) {
            ForEach(0..<2, id: \.self) { _ in
                VStack(spacing: 3) {
                    Circle().frame(width: 3, height: 3)
                    Circle().frame(width: 3, height: 3)
                    Circle().frame(width: 3, height: 3)
                }
            }
        }
        .foregroundStyle(theme.accent)
    }
}

struct DotMatrixLoader: View {
    var color: Color = .white
    var dotSize: CGFloat = 3.2

    var body: some View {
        TimelineView(.animation) { context in
            let t = context.date.timeIntervalSinceReferenceDate * 5.2
            HStack(spacing: 3.5) {
                ForEach(0..<4, id: \.self) { col in
                    VStack(spacing: 3.5) {
                        ForEach(0..<3, id: \.self) { row in
                            let wave = sin(t - Double(col) * 0.8 - Double(row) * 0.4)
                            let active = wave > 0.15
                            Circle()
                                .fill(color.opacity(active ? 1.0 : 0.2))
                                .frame(width: dotSize, height: dotSize)
                                .scaleEffect(active ? 1.15 : 0.85)
                        }
                    }
                }
            }
        }
    }
}

struct NothingSectionHeader: View {
    @EnvironmentObject var theme: ThemeManager
    let title: String
    let trailing: String

    var body: some View {
        HStack(spacing: 8) {
            DotMatrixPrefix()
            Text(title.uppercased())
                .font(.system(size: 11, weight: .semibold, design: .monospaced))
                .tracking(1.4)
                .foregroundStyle(theme.textSecondary)
            Spacer()
            if !trailing.isEmpty {
                Text(trailing.uppercased())
                    .font(.system(size: 11, weight: .semibold, design: .monospaced))
                    .tracking(1.2)
                    .foregroundStyle(theme.textSecondary)
            }
        }
    }
}

// MARK: - Кастомизируемые часы с пасхалкой по 5 нажатиям
struct DotMatrixClockView: View {
    @EnvironmentObject var theme: ThemeManager
    let onEasterEggTriggered: () -> Void
    @State private var tapCount = 0

    private static let patterns: [Character: [[Int]]] = [
        "0": [[0,1,1,1,0],[1,0,0,0,1],[1,0,0,1,1],[1,0,1,0,1],[1,1,0,0,1],[1,0,0,0,1],[0,1,1,1,0]],
        "1": [[0,0,1,0,0],[0,1,1,0,0],[0,0,1,0,0],[0,0,1,0,0],[0,0,1,0,0],[0,0,1,0,0],[0,1,1,1,0]],
        "2": [[0,1,1,1,0],[1,0,0,0,1],[0,0,0,0,1],[0,0,1,1,0],[0,1,0,0,0],[1,0,0,0,0],[1,1,1,1,1]],
        "3": [[1,1,1,1,0],[0,0,0,0,1],[0,0,0,0,1],[0,1,1,1,0],[0,0,0,0,1],[0,0,0,0,1],[1,1,1,1,0]],
        "4": [[0,0,0,1,0],[0,0,1,1,0],[0,1,0,1,0],[1,0,0,1,0],[1,1,1,1,1],[0,0,0,1,0],[0,0,0,1,0]],
        "5": [[1,1,1,1,1],[1,0,0,0,0],[1,1,1,1,0],[0,0,0,0,1],[0,0,0,0,1],[1,0,0,0,1],[0,1,1,1,0]],
        "6": [[0,1,1,1,0],[1,0,0,0,0],[1,0,0,0,0],[1,1,1,1,0],[1,0,0,0,1],[1,0,0,0,1],[0,1,1,1,0]],
        "7": [[1,1,1,1,1],[0,0,0,0,1],[0,0,0,1,0],[0,0,1,0,0],[0,1,0,0,0],[0,1,0,0,0],[0,1,0,0,0]],
        "8": [[0,1,1,1,0],[1,0,0,0,1],[1,0,0,0,1],[0,1,1,1,0],[1,0,0,0,1],[1,0,0,0,1],[0,1,1,1,0]],
        "9": [[0,1,1,1,0],[1,0,0,0,1],[1,0,0,0,1],[0,1,1,1,1],[0,0,0,0,1],[0,0,0,0,1],[0,1,1,1,0]]
    ]

    var body: some View {
        if theme.clockStyle == .hidden {
            EmptyView()
        } else {
            TimelineView(.periodic(from: .now, by: 1.0)) { context in
                let timeStr = formatTime(context.date)
                let chars = Array(timeStr)
                let showColon = Int(context.date.timeIntervalSince1970) % 2 == 0

                Group {
                    switch theme.clockStyle {
                    case .dotMatrix:
                        HStack(spacing: 13) {
                            if chars.count == 5 {
                                digitView(chars[0])
                                digitView(chars[1])
                                colonView(active: showColon)
                                digitView(chars[3])
                                digitView(chars[4])
                            }
                        }
                    case .neonOutline:
                        Text(timeStr)
                            .font(.system(size: 64, weight: .black, design: .rounded))
                            .foregroundStyle(.clear)
                            .overlay(
                                Text(timeStr)
                                    .font(.system(size: 64, weight: .black, design: .rounded))
                                    .foregroundStyle(theme.accent)
                                    .shadow(color: theme.accent.opacity(0.6), radius: 10)
                            )
                    case .monoMinimal:
                        Text(timeStr)
                            .font(.system(size: 58, weight: .bold, design: .monospaced))
                            .tracking(4)
                            .foregroundStyle(theme.accent)
                    case .hidden:
                        EmptyView()
                    }
                }
                .frame(maxWidth: .infinity)
                .contentShape(Rectangle())
                .onTapGesture {
                    theme.hapticLight()
                    tapCount += 1
                    if tapCount >= 5 {
                        tapCount = 0
                        onEasterEggTriggered()
                    }
                }
            }
        }
    }

    private func formatTime(_ date: Date) -> String {
        let fmt = DateFormatter()
        fmt.dateFormat = "HH:mm"
        return fmt.string(from: date)
    }

    private func digitView(_ char: Character) -> some View {
        let grid = Self.patterns[char] ?? Self.patterns["0"]!
        return VStack(spacing: 4.5) {
            ForEach(0..<7, id: \.self) { row in
                HStack(spacing: 4.5) {
                    ForEach(0..<5, id: \.self) { col in
                        Circle()
                            .fill(grid[row][col] == 1 ? theme.accent : theme.accent.opacity(0.12))
                            .frame(width: 7.2, height: 7.2)
                    }
                }
            }
        }
    }

    private func colonView(active: Bool) -> some View {
        VStack(spacing: 18) {
            Circle()
                .fill(active ? theme.accent : theme.accent.opacity(0.2))
                .frame(width: 8, height: 8)
            Circle()
                .fill(active ? theme.accent : theme.accent.opacity(0.2))
                .frame(width: 8, height: 8)
        }
    }
}

// MARK: - Кластер «живых» капель домашки с кастомной формой и физикой
struct HomeworkBubblesView: View {
    @EnvironmentObject var theme: ThemeManager
    let items: [HomeworkItem]
    let solvingIds: Set<String>
    let onSelect: (HomeworkItem) -> Void

    private let slots: [(x: CGFloat, y: CGFloat, size: CGFloat)] = [
        (0.20, 0.56, 92),
        (0.50, 0.54, 96),
        (0.80, 0.56, 92),
        (0.36, 0.21, 84),
        (0.68, 0.21, 82),
        (0.64, 0.86, 84),
        (0.14, 0.20, 74)
    ]

    var body: some View {
        GeometryReader { geo in
            TimelineView(.animation) { timeline in
                let time = timeline.date.timeIntervalSinceReferenceDate

                ZStack {
                    if items.isEmpty {
                        VStack(spacing: 12) {
                            Circle()
                                .stroke(theme.cardBorder, style: StrokeStyle(lineWidth: 1.5, dash: [4, 4]))
                                .frame(width: 96, height: 96)
                                .overlay(
                                    Image(systemName: "checkmark")
                                        .font(.title2.weight(.semibold))
                                        .foregroundStyle(theme.accent)
                                )
                            Text("Вся домашка закрыта")
                                .font(.system(size: 13, design: .monospaced))
                                .foregroundStyle(theme.textSecondary)
                        }
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                    } else {
                        ForEach(Array(items.prefix(slots.count).enumerated()), id: \.element.id) { index, item in
                            let slot = slots[index]
                            let isSolving = solvingIds.contains(item.id)
                            let motion = computeOffset(time: time, index: index, mode: theme.bubbleMotion)

                            Button {
                                theme.hapticMedium()
                                onSelect(item)
                            } label: {
                                ZStack {
                                    bubbleBackground(size: slot.size, isSolving: isSolving)

                                    VStack(spacing: 3) {
                                        if isSolving {
                                            DotMatrixLoader(color: theme.onAccent, dotSize: 2.8)
                                                .padding(.bottom, 2)
                                        }
                                        Text(item.shortSubject)
                                            .font(.system(size: slot.size > 88 ? 17 : 14.5, weight: .bold))
                                            .foregroundStyle(theme.onAccent)
                                            .lineLimit(1)

                                        Text(isSolving ? "решаю..." : item.dueLabel)
                                            .font(.system(size: 10.5, weight: .medium, design: .monospaced))
                                            .foregroundStyle(theme.onAccent.opacity(0.62))
                                    }
                                    .padding(6)

                                    if !item.solution.isEmpty && !item.isErrorSolution && !isSolving {
                                        Circle()
                                            .fill(Color.black)
                                            .frame(width: 22, height: 22)
                                            .overlay(Circle().stroke(theme.accent, lineWidth: 1.5))
                                            .overlay(
                                                Image(systemName: "checkmark")
                                                    .font(.system(size: 10, weight: .bold))
                                                    .foregroundStyle(theme.accent)
                                            )
                                            .offset(x: slot.size * 0.34, y: -slot.size * 0.34)
                                    }
                                }
                                .frame(
                                    width: theme.bubbleShape == .capsule ? slot.size * 1.12 : slot.size,
                                    height: theme.bubbleShape == .capsule ? slot.size * 0.78 : slot.size
                                )
                                .scaleEffect(motion.scale)
                                .offset(x: motion.x, y: motion.y)
                            }
                            .buttonStyle(BounceButtonStyle())
                            .position(
                                x: geo.size.width * slot.x,
                                y: geo.size.height * slot.y
                            )
                        }
                    }
                }
            }
        }
        .frame(height: 270)
    }

    private func computeOffset(time: Double, index: Int, mode: BubbleMotionStyle) -> (x: CGFloat, y: CGFloat, scale: CGFloat) {
        let phase = Double(index) * 1.25
        switch mode {
        case .levitate:
            return (
                CGFloat(cos(time * 1.2 + phase)) * 3.0,
                CGFloat(sin(time * 1.7 + phase)) * 5.5,
                1.0
            )
        case .orbit:
            return (
                CGFloat(cos(time * 1.5 + phase)) * 7.0,
                CGFloat(sin(time * 1.5 + phase)) * 7.0,
                1.0
            )
        case .pulse:
            let s = 1.0 + CGFloat(sin(time * 2.4 + phase)) * 0.05
            return (0, 0, s)
        }
    }

    @ViewBuilder
    private func bubbleBackground(size: CGFloat, isSolving: Bool) -> some View {
        switch theme.bubbleShape {
        case .circle:
            Circle()
                .fill(theme.accent)
                .shadow(color: theme.accent.opacity(isSolving ? 0.45 : 0.16), radius: isSolving ? 16 : 10)
        case .squircle:
            RoundedRectangle(cornerRadius: 24, style: .continuous)
                .fill(theme.accent)
                .shadow(color: theme.accent.opacity(isSolving ? 0.45 : 0.16), radius: isSolving ? 16 : 10)
        case .capsule:
            Capsule()
                .fill(theme.accent)
                .shadow(color: theme.accent.opacity(isSolving ? 0.45 : 0.16), radius: isSolving ? 16 : 10)
        }
    }
}

struct BounceButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? 0.92 : 1.0)
            .animation(.spring(response: 0.25, dampingFraction: 0.65), value: configuration.isPressed)
    }
}

// MARK: - Плавающий нижний док-бар (5 вкладок + кнопка "+")
enum AppTab: String, CaseIterable {
    case wall = "Стена"
    case homework = "ДЗ"
    case lessons = "Уроки"
    case grades = "Оценки"
    case style = "Стиль"
}

struct FloatingBottomBar: View {
    @EnvironmentObject var theme: ThemeManager
    @Binding var selectedTab: AppTab
    let onPlusTap: () -> Void
    @Namespace private var tabAnimation

    var body: some View {
        HStack(spacing: 8) {
            HStack(spacing: 1) {
                ForEach(AppTab.allCases, id: \.self) { tab in
                    Button {
                        theme.hapticLight()
                        withAnimation(.spring(response: 0.32, dampingFraction: 0.78)) {
                            selectedTab = tab
                        }
                    } label: {
                        Text(tab.rawValue)
                            .font(.system(size: 12.5, weight: selectedTab == tab ? .bold : .medium))
                            .foregroundStyle(selectedTab == tab ? theme.onAccent : .white.opacity(0.85))
                            .padding(.horizontal, 10)
                            .padding(.vertical, 10)
                            .background {
                                if selectedTab == tab {
                                    Capsule()
                                        .fill(theme.accent)
                                        .matchedGeometryEffect(id: "ACTIVE_TAB_PILL", in: tabAnimation)
                                }
                            }
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(4)
            .background(
                Capsule()
                    .fill(Color(white: 0.09).opacity(0.96))
                    .overlay(Capsule().stroke(theme.cardBorder, lineWidth: 1))
                    .shadow(color: .black.opacity(0.65), radius: 14, y: 6)
            )

            Button {
                theme.hapticMedium()
                onPlusTap()
            } label: {
                Circle()
                    .fill(theme.accent)
                    .frame(width: 44, height: 44)
                    .shadow(color: theme.accent.opacity(0.22), radius: 10)
                    .overlay(
                        Image(systemName: "plus")
                            .font(.system(size: 18, weight: .bold))
                            .foregroundStyle(theme.onAccent)
                    )
            }
            .buttonStyle(BounceButtonStyle())
        }
        .padding(.horizontal, 12)
        .padding(.bottom, 6)
    }
}
