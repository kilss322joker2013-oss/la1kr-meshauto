import ActivityKit
import WidgetKit
import SwiftUI
import AVFoundation
import AudioToolbox

// 1. Live Activity «До звонка» (Экран блокировки + Dynamic Island)
struct LessonCountdownAttributes: ActivityAttributes {
    public struct ContentState: Codable, Hashable {
        var subjectTitle: String
        var roomNumber: String
        var remainingSeconds: Int
        var progress: Double
    }
    var schoolTitle: String
}

struct LessonLiveActivityWidget: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: LessonCountdownAttributes.self) { context in
            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    Text("ДО ЗВОНКА • \(context.state.subjectTitle.uppercased())")
                        .font(.system(.caption, design: .monospaced).bold())
                        .foregroundColor(Color(red: 0.84, green: 0.10, blue: 0.13))
                    Spacer()
                    Text(formatSeconds(context.state.remainingSeconds))
                        .font(.system(.title3, design: .monospaced).bold())
                        .foregroundColor(.white)
                }
                NothingDotLineView(progress: context.state.progress, totalDots: 22)
            }
            .padding(14)
            .background(Color.black)
        } dynamicIsland: { context in
            DynamicIsland {
                DynamicIslandExpandedRegion(.leading) {
                    Text(context.state.subjectTitle)
                        .font(.system(.caption, design: .monospaced).bold())
                        .foregroundColor(.white)
                }
                DynamicIslandExpandedRegion(.trailing) {
                    Text(formatSeconds(context.state.remainingSeconds))
                        .font(.system(.headline, design: .monospaced).bold())
                        .foregroundColor(Color(red: 0.84, green: 0.10, blue: 0.13))
                }
                DynamicIslandExpandedRegion(.bottom) {
                    NothingDotLineView(progress: context.state.progress, totalDots: 18)
                }
            } compactLeading: {
                Text("⏱ \(context.state.remainingSeconds / 60)М")
                    .font(.system(.caption2, design: .monospaced).bold())
                    .foregroundColor(Color(red: 0.84, green: 0.10, blue: 0.13))
            } compactTrailing: {
                Text(context.state.roomNumber)
                    .font(.system(.caption2, design: .monospaced))
            } minimal: {
                Text("\(context.state.remainingSeconds / 60)")
                    .font(.system(.caption2, design: .monospaced).bold())
            }
        }
    }

    private func formatSeconds(_ sec: Int) -> String {
        String(format: "%02d:%02d", sec / 60, sec % 60)
    }
}

struct NothingDotLineView: View {
    let progress: Double
    let totalDots: Int

    var body: some View {
        let filled = Int(progress * Double(totalDots))
        HStack(spacing: 4) {
            ForEach(0..<totalDots, id: \.self) { i in
                Circle()
                    .fill(i < filled ? Color(red: 0.84, green: 0.10, blue: 0.13) : Color.gray.opacity(0.3))
                    .frame(width: 5, height: 5)
            }
        }
    }
}

// 2. Виджеты экрана блокировки и рабочего стола iOS в стиле Nothing OS
struct NothingWidgetEntry: TimelineEntry {
    let date: Date
    let nextLesson: String
    let dropsRemaining: Int
    let callRiskWarning: String
}

struct NothingLockScreenWidget: Widget {
    let kind = "NothingLockScreenWidget"

    var body: some WidgetConfiguration {
        StaticConfiguration(kind: kind, provider: NothingTimelineProvider()) { entry in
            VStack(alignment: .leading, spacing: 6) {
                Text("МЭШ • NOTHING OS")
                    .font(.system(size: 10, weight: .bold, design: .monospaced))
                    .foregroundColor(Color(red: 0.84, green: 0.10, blue: 0.13))
                Text(entry.nextLesson)
                    .font(.system(size: 14, weight: .bold, design: .monospaced))
                    .foregroundColor(.white)
                HStack {
                    Text("💧 ДЗ: \(entry.dropsRemaining)")
                    Spacer()
                    Text("⚠️ \(entry.callRiskWarning)")
                }
                .font(.system(size: 10, design: .monospaced))
                .foregroundColor(.gray)
            }
            .padding(10)
            .background(Color.black)
        }
        .supportedFamilies([.accessoryRectangular, .systemSmall])
    }
}

struct NothingTimelineProvider: TimelineProvider {
    func placeholder(in context: Context) -> NothingWidgetEntry {
        NothingWidgetEntry(date: .now, nextLesson: "Физика • 211", dropsRemaining: 2, callRiskWarning: "Алгебра 88%")
    }
    func getSnapshot(in context: Context, completion: @escaping (NothingWidgetEntry) -> Void) {
        completion(placeholder(in: context))
    }
    func getTimeline(in context: Context, completion: @escaping (Timeline<NothingWidgetEntry>) -> Void) {
        completion(Timeline(entries: [placeholder(in: context)], policy: .after(.now.addingTimeInterval(900))))
    }
}

// 3. Glyph-фонарик вспышкой камеры + звуковой пак щелчков Nothing OS
final class NothingHardwareController {
    static let shared = NothingHardwareController()

    func playNothingClick() {
        AudioServicesPlaySystemSound(1104)
        UIImpactFeedbackGenerator(style: .rigid).impactOccurred()
    }

    func pulseGlyphFlashlight(pulses: Int) {
        guard let device = AVCaptureDevice.default(for: .video), device.hasTorch else { return }
        DispatchQueue.global(qos: .userInitiated).async {
            for _ in 0..<pulses {
                try? device.lockForConfiguration()
                try? device.setTorchModeOn(level: 1.0)
                device.unlockForConfiguration()
                Thread.sleep(forTimeInterval: 0.09)

                try? device.lockForConfiguration()
                device.torchMode = .off
                device.unlockForConfiguration()
                Thread.sleep(forTimeInterval: 0.08)
            }
        }
    }
}
