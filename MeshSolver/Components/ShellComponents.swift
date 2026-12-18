import SwiftUI

struct TopStatusCapsule: View {
    let connected: Bool
    let lessonActive: Bool
    let accent: Color
    let onTap: () -> Void

    var body: some View {
        Button(action: onTap) {
            HStack(spacing: 8) {
                Circle()
                    .fill(connected ? Color(hex: 0x4ADE80) : accent)
                    .frame(width: 7, height: 7)
                    .shadow(
                        color: (connected ? Color(hex: 0x4ADE80) : accent)
                            .opacity(0.65),
                        radius: 4
                    )

                Text(statusText)
                    .font(.system(size: 11, weight: .semibold, design: .monospaced))
                    .tracking(0.8)
                    .foregroundStyle(.white)
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 8)
            .background(Color.black.opacity(0.88))
            .clipShape(Capsule())
            .overlay(
                Capsule()
                    .strokeBorder(DesignTokens.borderStrong, lineWidth: 1)
            )
        }
        .buttonStyle(.plain)
    }

    private var statusText: String {
        if connected {
            return lessonActive ? "МЭШ ПОДКЛЮЧЁН" : "МЭШ · Уроки окончены"
        }
        return lessonActive ? "ДЕМО · Урок идёт" : "Уроки окончены"
    }
}

struct SideMeshTab: View {
    let isSyncing: Bool
    let accent: Color
    let onTap: () -> Void

    var body: some View {
        Button(action: onTap) {
            VStack(spacing: 5) {
                ForEach(["М", "Э", "Ш"], id: \.self) { letter in
                    Text(letter)
                        .font(.system(size: 11, weight: .bold, design: .monospaced))
                        .foregroundStyle(isSyncing ? accent : .white)
                }
            }
            .padding(.vertical, 12)
            .padding(.horizontal, 7)
            .background(Color.black.opacity(0.9))
            .clipShape(
                UnevenRoundedRectangle(
                    topLeadingRadius: 12,
                    bottomLeadingRadius: 12,
                    bottomTrailingRadius: 0,
                    topTrailingRadius: 0,
                    style: .continuous
                )
            )
            .overlay(
                UnevenRoundedRectangle(
                    topLeadingRadius: 12,
                    bottomLeadingRadius: 12,
                    bottomTrailingRadius: 0,
                    topTrailingRadius: 0,
                    style: .continuous
                )
                .strokeBorder(
                    isSyncing ? accent : DesignTokens.borderStrong,
                    lineWidth: 1
                )
            )
        }
        .buttonStyle(.plain)
    }
}

struct RadarScanOverlay: View {
    let isActive: Bool
    let accent: Color
    @State private var progress: CGFloat = 0

    var body: some View {
        GeometryReader { geo in
            if isActive {
                Rectangle()
                    .fill(
                        LinearGradient(
                            colors: [
                                .clear,
                                accent.opacity(0.08),
                                accent.opacity(0.55),
                                .clear
                            ],
                            startPoint: .top,
                            endPoint: .bottom
                        )
                    )
                    .frame(height: 110)
                    .offset(y: -110 + progress * (geo.size.height + 220))
                    .onAppear {
                        progress = 0
                        withAnimation(
                            .easeInOut(duration: 1.05)
                            .repeatForever(autoreverses: false)
                        ) {
                            progress = 1
                        }
                    }
            }
        }
        .ignoresSafeArea()
        .allowsHitTesting(false)
    }
}

struct FloatingDockView: View {
    let selectedTab: MainTab
    let accent: Color
    let onColor: Color
    let onSelect: (MainTab) -> Void
    let onAdd: () -> Void
    @Namespace private var dockNS

    var body: some View {
        HStack(spacing: 10) {
            HStack(spacing: 2) {
                ForEach(MainTab.allCases) { tab in
                    let isActive = (tab == selectedTab)
                    Button {
                        onSelect(tab)
                    } label: {
                        VStack(spacing: 3) {
                            Image(systemName: tab.icon)
                                .font(.system(size: 14, weight: .semibold))
                            Text(tab.rawValue)
                                .font(.system(size: 9, weight: .semibold))
                        }
                        .foregroundStyle(isActive ? onColor : .white.opacity(0.68))
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 8)
                        .background {
                            if isActive {
                                Capsule()
                                    .fill(accent)
                                    .matchedGeometryEffect(
                                        id: "dock_active",
                                        in: dockNS
                                    )
                            }
                        }
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(4)
            .background(Color.black.opacity(0.84))
            .clipShape(Capsule())
            .overlay(
                Capsule()
                    .strokeBorder(DesignTokens.borderStrong, lineWidth: 1)
            )

            Button(action: onAdd) {
                Image(systemName: "plus")
                    .font(.system(size: 20, weight: .semibold))
                    .foregroundStyle(onColor)
                    .frame(width: 50, height: 50)
                    .background(accent)
                    .clipShape(Circle())
                    .overlay(
                        Circle()
                            .strokeBorder(Color.white.opacity(0.25), lineWidth: 1)
                    )
            }
            .buttonStyle(.plain)
        }
        .padding(.horizontal, 14)
        .padding(.bottom, 8)
    }
}

struct SpringSegmentedPicker<Item: Identifiable & Hashable>: View {
    let items: [Item]
    let selection: Item
    let title: (Item) -> String
    let accent: Color
    let onColor: Color
    let onSelect: (Item) -> Void
    @Namespace private var segNS

    var body: some View {
        HStack(spacing: 2) {
            ForEach(items) { item in
                let isSelected = (item == selection)
                Button {
                    withAnimation(.spring(response: 0.32, dampingFraction: 0.82)) {
                        onSelect(item)
                    }
                } label: {
                    Text(title(item))
                        .font(.system(size: 12, weight: .semibold))
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                        .foregroundStyle(
                            isSelected ? onColor : .white.opacity(0.72)
                        )
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 8)
                        .padding(.horizontal, 6)
                        .background {
                            if isSelected {
                                Capsule()
                                    .fill(accent)
                                    .matchedGeometryEffect(
                                        id: "seg_active",
                                        in: segNS
                                    )
                            }
                        }
                }
                .buttonStyle(.plain)
            }
        }
        .padding(3)
        .background(Color.black)
        .clipShape(Capsule())
        .overlay(
            Capsule()
                .strokeBorder(DesignTokens.borderStrong, lineWidth: 1)
        )
    }
}