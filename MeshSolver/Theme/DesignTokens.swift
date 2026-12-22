import SwiftUI

enum AccentOption: String, CaseIterable, Identifiable, Codable {
    case white = "Белый"
    case blue = "Голубой"
    case teal = "Бирюзовый"
    case yellow = "Жёлтый"

    var id: String { rawValue }

    var color: Color {
        switch self {
        case .white: return .white
        case .blue: return Color(hex: 0x38BDF8)
        case .teal: return Color(hex: 0x2DD4BF)
        case .yellow: return Color(hex: 0xFACC15)
        }
    }

    var onColor: Color {
        .black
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
    var cardRadius: Double = 14
    var borderWidth: Double = 1.0
    var compactDensity: Bool = false
    var showKrBanner: Bool = true
    var showExcuseCard: Bool = true

    init() {}

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        if let rawAccent = try c.decodeIfPresent(String.self, forKey: .accent) {
            accent = AccentOption(rawValue: rawAccent) ?? .white
        } else {
            accent = .white
        }
        maxOLEDContrast = try c.decodeIfPresent(Bool.self, forKey: .maxOLEDContrast) ?? true
        effect = try c.decodeIfPresent(BackgroundEffect.self, forKey: .effect) ?? .snow
        effectIntensity = try c.decodeIfPresent(Double.self, forKey: .effectIntensity) ?? 0.6
        blurStrength = try c.decodeIfPresent(Double.self, forKey: .blurStrength) ?? 16
        animSpeed = try c.decodeIfPresent(Double.self, forKey: .animSpeed) ?? 1.0
        clockStyle = try c.decodeIfPresent(ClockStyle.self, forKey: .clockStyle) ?? .matrix
        dropAnimation = try c.decodeIfPresent(DropAnimation.self, forKey: .dropAnimation) ?? .levitate
        neonBorder = try c.decodeIfPresent(Bool.self, forKey: .neonBorder) ?? false
        cardRadius = try c.decodeIfPresent(Double.self, forKey: .cardRadius) ?? 14
        borderWidth = try c.decodeIfPresent(Double.self, forKey: .borderWidth) ?? 1.0
        compactDensity = try c.decodeIfPresent(Bool.self, forKey: .compactDensity) ?? false
        showKrBanner = try c.decodeIfPresent(Bool.self, forKey: .showKrBanner) ?? true
        showExcuseCard = try c.decodeIfPresent(Bool.self, forKey: .showExcuseCard) ?? true
    }
}

enum DesignTokens {
    static let bg = Color.black
    static let surface = Color(hex: 0x050507)
    static let borderStrong = Color(hex: 0x3A3A3F)
    static let borderSoft = Color.white.opacity(0.16)
    static let textPrimary = Color.white
    static let textMuted = Color.white.opacity(0.55)
    static let alertRed = Color(hex: 0xEF4444)

    static func gradeColor(_ value: Int) -> Color {
        switch value {
        case 5: return Color(hex: 0x4ADE80)
        case 4: return Color(hex: 0x38BDF8)
        case 3: return Color(hex: 0xF97316)
        case 2: return alertRed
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
    let radius: CGFloat?

    func body(content: Content) -> some View {
        let resolvedRadius = radius == 999 ? 999 : CGFloat(theme.cardRadius)
        let stroke = theme.neonBorder
            ? theme.accent.color.opacity(0.75)
            : (theme.maxOLEDContrast ? DesignTokens.borderStrong : DesignTokens.borderSoft)

        content
            .background(theme.maxOLEDContrast ? DesignTokens.bg : DesignTokens.surface)
            .clipShape(RoundedRectangle(cornerRadius: resolvedRadius, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: resolvedRadius, style: .continuous)
                    .strokeBorder(stroke, lineWidth: CGFloat(theme.borderWidth))
            )
            .shadow(
                color: theme.neonBorder ? theme.accent.color.opacity(0.32) : .clear,
                radius: theme.neonBorder ? 8 : 0
            )
    }
}

extension View {
    func oledCard(theme: ThemeConfig, radius: CGFloat? = nil) -> some View {
        modifier(OLEDCardModifier(theme: theme, radius: radius))
    }
}