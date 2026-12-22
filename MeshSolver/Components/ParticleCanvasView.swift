import SwiftUI

private struct ParticleItem {
    var x: CGFloat
    var y: CGFloat
    var size: CGFloat
    var alpha: Double
    var speed: CGFloat
    var drift: CGFloat
    var phase: Double
    var column: Int
}

private final class ParticleSimulation {
    static let maxCount = 90
    static let matrixCols = 18

    var items: [ParticleItem] = []
    private var lastTime: TimeInterval = 0

    init() {
        var seed: UInt64 = 0x9E3779B97F4A7C15
        func next() -> Double {
            seed = seed &* 6364136223846793005 &+ 1442695040888963407
            return Double((seed >> 33) & 0xFFFFFF) / Double(0xFFFFFF)
        }

        items.reserveCapacity(Self.maxCount)
        for idx in 0..<Self.maxCount {
            items.append(
                ParticleItem(
                    x: CGFloat(next()),
                    y: CGFloat(next()),
                    size: CGFloat(1.2 + next() * 2.2),
                    alpha: 0.16 + next() * 0.42,
                    speed: CGFloat(next()),
                    drift: CGFloat(next() * 2.0 - 1.0),
                    phase: next() * .pi * 2.0,
                    column: idx % Self.matrixCols
                )
            )
        }
    }

    func step(
        now: TimeInterval,
        speed: Double,
        warp: Double,
        effect: BackgroundEffect,
        count: Int
    ) {
        if lastTime == 0 {
            lastTime = now
            return
        }
        let dt = CGFloat(min(max(now - lastTime, 0), 0.05))
        lastTime = now

        let boost = CGFloat(1.0 + max(0, warp) * 4.5)
        let mult = CGFloat(max(0.25, speed)) * boost
        let active = min(max(0, count), items.count)

        for i in 0..<active {
            var p = items[i]
            switch effect {
            case .snow:
                let sway = CGFloat(sin(now * 0.8 + p.phase)) * 0.014
                p.y += (0.04 + p.speed * 0.08) * dt * mult
                p.x += (sway + p.drift * 0.012) * dt * mult
            case .wind:
                p.x += (0.18 + p.speed * 0.24) * dt * mult
                p.y += (0.015 + p.drift * 0.025) * dt * mult
            case .matrix:
                p.y += (0.13 + p.speed * 0.19) * dt * mult
            case .sparks:
                let sway = CGFloat(sin(now * 1.5 + p.phase)) * 0.018
                p.y -= (0.05 + p.speed * 0.09) * dt * mult
                p.x += sway * dt * mult
            }

            if p.y > 1.08 { p.y = -0.06 }
            if p.y < -0.08 { p.y = 1.06 }
            if p.x > 1.06 { p.x = -0.04 }
            if p.x < -0.06 { p.x = 1.04 }
            items[i] = p
        }
    }
}

struct ParticleCanvasView: View {
    let effect: BackgroundEffect
    let intensity: Double
    let speed: Double
    let warpBoost: Double
    var accent: Color = .white

    @State private var sim = ParticleSimulation()

    var body: some View {
        let clamped = max(0, min(1, intensity))
        let activeCount = Int(18 + clamped * 72)

        TimelineView(.animation) { tl in
            Canvas { ctx, size in
                guard size.width > 0, size.height > 0 else { return }
                let now = tl.date.timeIntervalSinceReferenceDate
                sim.step(
                    now: now,
                    speed: speed,
                    warp: warpBoost,
                    effect: effect,
                    count: activeCount
                )

                for i in 0..<activeCount {
                    let p = sim.items[i]
                    switch effect {
                    case .snow:
                        drawSnow(p, in: &ctx, size: size)
                    case .wind:
                        drawWind(p, in: &ctx, size: size)
                    case .matrix:
                        drawMatrix(p, in: &ctx, size: size)
                    case .sparks:
                        drawSpark(p, now: now, in: &ctx, size: size)
                    }
                }
            }
        }
        .background(Color.clear)
        .ignoresSafeArea()
        .allowsHitTesting(false)
    }

    private func drawSnow(
        _ p: ParticleItem,
        in ctx: inout GraphicsContext,
        size: CGSize
    ) {
        let x = p.x * size.width
        let y = p.y * size.height
        if warpBoost > 0.08 {
            var line = Path()
            let len = CGFloat(warpBoost * 18) * (0.6 + p.speed)
            line.move(to: CGPoint(x: x, y: y - len))
            line.addLine(to: CGPoint(x: x, y: y))
            ctx.stroke(
                line,
                with: .color(.white.opacity(p.alpha * 0.85)),
                lineWidth: max(1.0, p.size * 0.6)
            )
        } else {
            let rect = CGRect(
                x: x - p.size * 0.5, y: y - p.size * 0.5,
                width: p.size, height: p.size
            )
            ctx.fill(
                Path(ellipseIn: rect),
                with: .color(.white.opacity(p.alpha))
            )
        }
    }

    private func drawWind(
        _ p: ParticleItem,
        in ctx: inout GraphicsContext,
        size: CGSize
    ) {
        let x = p.x * size.width
        let y = p.y * size.height
        let len = 12 + p.speed * 16 + CGFloat(warpBoost * 24)
        var path = Path()
        path.move(to: CGPoint(x: x - len, y: y - 1.5))
        path.addLine(to: CGPoint(x: x, y: y))
        ctx.stroke(
            path,
            with: .color(.white.opacity(p.alpha * 0.8)),
            lineWidth: 1.0
        )
    }

    private func drawMatrix(
        _ p: ParticleItem,
        in ctx: inout GraphicsContext,
        size: CGSize
    ) {
        let colStep = size.width / CGFloat(ParticleSimulation.matrixCols)
        let x = (CGFloat(p.column) + 0.5) * colStep
        let headY = p.y * size.height
        let dotR: CGFloat = 1.6

        for tail in 0..<5 {
            let ty = headY - CGFloat(tail) * 11.0
            let fade = Double(5 - tail) / 5.0
            let op = p.alpha * fade * (tail == 0 ? 1.35 : 0.75)
            let color = (tail == 0) ? accent : Color.white
            let rect = CGRect(
                x: x - dotR, y: ty - dotR,
                width: dotR * 2, height: dotR * 2
            )
            ctx.fill(
                Path(ellipseIn: rect),
                with: .color(color.opacity(min(1, op)))
            )
        }
    }

    private func drawSpark(
        _ p: ParticleItem,
        now: TimeInterval,
        in ctx: inout GraphicsContext,
        size: CGSize
    ) {
        let x = p.x * size.width
        let y = p.y * size.height
        let flicker = 0.65 + 0.35 * sin(now * 4.5 + p.phase)
        let r = p.size * 0.65
        let rect = CGRect(x: x - r, y: y - r, width: r * 2, height: r * 2)
        ctx.fill(
            Path(ellipseIn: rect),
            with: .color(accent.opacity(p.alpha * flicker * 1.15))
        )
    }
}