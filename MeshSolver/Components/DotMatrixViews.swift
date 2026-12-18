import SwiftUI

enum DotMatrixGlyphs {
    static let map: [Character: [String]] = [
        "0": [
            "01110", "10001", "10011",
            "10101", "11001", "10001", "01110"
        ],
        "1": [
            "00100", "01100", "00100",
            "00100", "00100", "00100", "01110"
        ],
        "2": [
            "01110", "10001", "00001",
            "00110", "01000", "10000", "11111"
        ],
        "3": [
            "11110", "00001", "00001",
            "01110", "00001", "00001", "11110"
        ],
        "4": [
            "00010", "00110", "01010",
            "10010", "11111", "00010", "00010"
        ],
        "5": [
            "11111", "10000", "11110",
            "00001", "00001", "10001", "01110"
        ],
        "6": [
            "01110", "10000", "10000",
            "11110", "10001", "10001", "01110"
        ],
        "7": [
            "11111", "00001", "00010",
            "00100", "01000", "01000", "01000"
        ],
        "8": [
            "01110", "10001", "10001",
            "01110", "10001", "10001", "01110"
        ],
        "9": [
            "01110", "10001", "10001",
            "01111", "00001", "00001", "01110"
        ],
        ":": [
            "0", "0", "1", "0", "1", "0", "0"
        ]
    ]
}

struct DotMatrixClockView: View {
    let timeString: String
    let style: ClockStyle
    var accent: Color = .white
    var step: CGFloat = 9.0
    var blinkColon: Bool = true

    private static let ring: [(CGFloat, CGFloat)] = [
        (1.4, 0), (-1.4, 0), (0, 1.4), (0, -1.4),
        (1.0, 1.0), (-1.0, 1.0), (1.0, -1.0), (-1.0, -1.0)
    ]

    var body: some View {
        switch style {
        case .matrix:
            matrixBody
        case .outline:
            outlineBody
        case .minimal:
            minimalBody
        }
    }

    private var matrixSize: CGSize {
        let chars = Array(timeString)
        var cols: CGFloat = 0
        for (idx, ch) in chars.enumerated() {
            let rows = DotMatrixGlyphs.map[ch] ?? []
            cols += CGFloat(rows.first?.count ?? 3)
            if idx < chars.count - 1 {
                cols += 1.4
            }
        }
        return CGSize(
            width: max(cols, 1) * step,
            height: 7 * step
        )
    }

    private var matrixBody: some View {
        let size = matrixSize
        return TimelineView(.periodic(from: .now, by: 1.0)) { tl in
            let sec = Calendar.current.component(.second, from: tl.date)
            let colonOn = !blinkColon || (sec % 2 == 0)

            Canvas { ctx, _ in
                let chars = Array(timeString)
                var cursorX: CGFloat = 0
                let dotR = step * 0.36
                let haloR = step * 0.66
                let offR = step * 0.16

                for ch in chars {
                    let rows = DotMatrixGlyphs.map[ch] ?? []
                    let cols = rows.first?.count ?? 3
                    let isColon = (ch == ":")

                    for (r, line) in rows.enumerated() {
                        for (c, bit) in line.enumerated() {
                            let cx = (cursorX + CGFloat(c) + 0.5) * step
                            let cy = (CGFloat(r) + 0.5) * step
                            let lit = (bit == "1") && (!isColon || colonOn)

                            if lit {
                                let halo = CGRect(
                                    x: cx - haloR, y: cy - haloR,
                                    width: haloR * 2, height: haloR * 2
                                )
                                ctx.fill(
                                    Path(ellipseIn: halo),
                                    with: .color(accent.opacity(0.16))
                                )
                                let dot = CGRect(
                                    x: cx - dotR, y: cy - dotR,
                                    width: dotR * 2, height: dotR * 2
                                )
                                ctx.fill(
                                    Path(ellipseIn: dot),
                                    with: .color(accent)
                                )
                            } else {
                                let off = CGRect(
                                    x: cx - offR, y: cy - offR,
                                    width: offR * 2, height: offR * 2
                                )
                                ctx.fill(
                                    Path(ellipseIn: off),
                                    with: .color(.white.opacity(0.06))
                                )
                            }
                        }
                    }
                    cursorX += CGFloat(cols) + 1.4
                }
            }
            .frame(width: size.width, height: size.height)
        }
    }

    private var outlineBody: some View {
        ZStack {
            ForEach(0..<Self.ring.count, id: \.self) { i in
                let offset = Self.ring[i]
                Text(timeString)
                    .offset(x: offset.0, y: offset.1)
                    .foregroundStyle(accent)
            }
            Text(timeString)
                .foregroundStyle(.black)
        }
        .font(
            .system(size: step * 7.6, weight: .bold, design: .rounded)
            .monospacedDigit()
        )
    }

    private var minimalBody: some View {
        Text(timeString)
            .font(
                .system(size: step * 7.8, weight: .ultraLight)
                .monospacedDigit()
            )
            .foregroundStyle(accent)
            .shadow(color: accent.opacity(0.32), radius: 12)
    }
}

struct DotMatrixIconView: View {
    var accent: Color = .white
    var size: CGFloat = 28

    private static let pattern = [
        "00100",
        "01010",
        "10101",
        "01010",
        "00100"
    ]

    var body: some View {
        Canvas { ctx, sz in
            let cell = min(sz.width, sz.height) / 5.0
            let onR = cell * 0.34
            let offR = cell * 0.16

            for (r, line) in Self.pattern.enumerated() {
                for (c, bit) in line.enumerated() {
                    let cx = (CGFloat(c) + 0.5) * cell
                    let cy = (CGFloat(r) + 0.5) * cell
                    let rad = (bit == "1") ? onR : offR
                    let rect = CGRect(
                        x: cx - rad, y: cy - rad,
                        width: rad * 2, height: rad * 2
                    )
                    let color = (bit == "1")
                        ? accent
                        : Color.white.opacity(0.18)
                    ctx.fill(Path(ellipseIn: rect), with: .color(color))
                }
            }
        }
        .frame(width: size, height: size)
    }
}

struct DotMatrixThinkingView: View {
    var accent: Color = .white
    var label: String = "Думаю"

    var body: some View {
        TimelineView(.periodic(from: .now, by: 0.12)) { tl in
            let tick = Int(tl.date.timeIntervalSinceReferenceDate / 0.12)
            HStack(spacing: 10) {
                Canvas { ctx, sz in
                    let cols = 4
                    let rows = 3
                    let cell = min(
                        sz.width / CGFloat(cols),
                        sz.height / CGFloat(rows)
                    )
                    for r in 0..<rows {
                        for c in 0..<cols {
                            let wave = (tick + c * 2 + r) % 7
                            let lit = wave < 2
                            let rad = cell * (lit ? 0.34 : 0.20)
                            let cx = (CGFloat(c) + 0.5) * cell
                            let cy = (CGFloat(r) + 0.5) * cell
                            let rect = CGRect(
                                x: cx - rad, y: cy - rad,
                                width: rad * 2, height: rad * 2
                            )
                            ctx.fill(
                                Path(ellipseIn: rect),
                                with: .color(accent.opacity(lit ? 1.0 : 0.22))
                            )
                        }
                    }
                }
                .frame(width: 28, height: 21)

                Text(label)
                    .font(.system(size: 13, weight: .semibold, design: .monospaced))
                    .foregroundStyle(accent.opacity(0.9))
            }
        }
    }
}