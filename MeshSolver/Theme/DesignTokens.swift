import SwiftUI

enum AccentOption: String, CaseIterable, Identifiable, Codable {
    case white = "Белый"
    case red = "Красный"
    case blue = "Голубой"
    case teal = "Бирюзовый"
    case yellow = "Жёлтый"

    var id: String { rawValue }

    var color: Color {
        switch self {
        case .white: return .white
        case .red: return Color(hex: 0xFF3B30)
        case .blue: return Color(hex: 0x38BDF8)
        case .teal: return Color(hex: 0x2DD4BF)
        case .yellow: return Color(hex: 0xFACC15)
        }
    }

    var onColor: Color {
        self == .red ? .white : .black
    }
}

enum BackgroundEffect: String, CaseIterable, Identifiable, Codable {
    case snow = "Метель"
    case wind = "Ветер"
    case matrix = "Матрица"
    case sparks = "Искры"

    var id: String { rawValue }
}

enum ClockStyle: String, CaseIterable, Identifiable, Codable {
    case matrix = "Матрица"
    case outline = "Контур"
    case minimal = "Минимал"

    var id: String { rawValue }
}

enum DropAnimation: String, CaseIterable, Identifiable, Codable {
    case levitate = "Левитация"
    case orbit = "Орбита"
    case pulse = "Пульс"

    var id: String { rawValue }
}

struct ThemeConfig: Codable, Equatable {
    var accent: AccentOption = .white
    var maxOLEDContrast: Bool = true
    var effect: BackgroundEffect = .snow
    var effectIntensity: Double = 0.6
    var blurStrength: Double = 16
    var animSpeed: Double = 1.0
    var clockStyle: ClockStyle = .matrix
    var dropAnimation: DropAnimation = .levitate
    var neonBorder: Bool = false
}

enum DesignTokens {
    static let bg = Color.black
    static let surface = Color(hex: 0x050507)
    static let borderStrong = Color(hex: 0x3A3A3F)
    static let borderSoft = Color.white.opacity(0.16)
    static let textPrimary = Color.white
    static let textMuted = Color.white.opacity(0.55)

    static func gradeColor(_ value: Int) -> Color {
        switch value {
        case 5: return Color(hex: 0x4ADE80)
        case 4: return Color(hex: 0x38BDF8)
        case 3: return Color(hex: 0xFBBF24)
        case 2: return Color(hex: 0xEF4444)
        default: return .white
        }
    }
}

extension Color {
    init(hex: UInt32, opacity: Double = 1.0) {
        let r = Double((hex >> 16) & 0xFF) / 255.0
        let g = Double((hex >> 8) & 0xFF) / 255.0
        let b = Double(hex & 0xFF) / 255.0
        self.init(.sRGB, red: r, green: g, blue: b, opacity: opacity)
    }
}

struct OLEDCardModifier: ViewModifier {
    let theme: ThemeConfig
    let radius: CGFloat

    func body(content: Content) -> some View {
        let stroke = theme.neonBorder
            ? theme.accent.color.opacity(0.75)
            : (theme.maxOLEDContrast ? DesignTokens.borderStrong : DesignTokens.borderSoft)

        content
            .background(theme.maxOLEDContrast ? DesignTokens.bg : DesignTokens.surface)
            .clipShape(RoundedRectangle(cornerRadius: radius, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: radius, style: .continuous)
                    .strokeBorder(stroke, lineWidth: 1)
            )
            .shadow(
                color: theme.neonBorder ? theme.accent.color.opacity(0.32) : .clear,
                radius: theme.neonBorder ? 8 : 0
            )
    }
}

extension View {
    func oledCard(theme: ThemeConfig, radius: CGFloat = 18) -> some View {
        modifier(OLEDCardModifier(theme: theme, radius: radius))
    }
}