import SwiftUI

struct HomeworkView: View {
    @EnvironmentObject private var store: AppStore

    var body: some View {
        ScrollView(showsIndicators: false) {
            VStack(spacing: 14) {
                headerRow
                filterBar
                homeworkList
            }
            .padding(.horizontal, 16)
            .padding(.top, 10)
            .padding(.bottom, 104)
        }
    }

    private var headerRow: some View {
        HStack(alignment: .center) {
            VStack(alignment: .leading, spacing: 2) {
                Text("Домашка")
                    .font(.system(size: 28, weight: .bold))
                    .foregroundStyle(.white)
                Text("Список заданий")
                    .font(.system(size: 13))
                    .foregroundStyle(DesignTokens.textMuted)
            }

            Spacer()

            Button {
                store.solveAllFiltered()
            } label: {
                HStack(spacing: 6) {
                    if store.isBatchSolving {
                        ProgressView()
                            .scaleEffect(0.75)
                            .tint(store.theme.accent.onColor)
                    } else {
                        Text("Решить всё")
                            .font(.system(size: 12, weight: .bold))
                        Image(systemName: "bolt.fill")
                            .font(.system(size: 11, weight: .bold))
                    }
                }
                .foregroundStyle(store.theme.accent.onColor)
                .padding(.horizontal, 14)
                .padding(.vertical, 9)
                .background(store.theme.accent.color)
                .clipShape(Capsule())
            }
            .buttonStyle(.plain)
            .disabled(store.isBatchSolving)
        }
    }

    private var filterBar: some View {
        SpringSegmentedPicker(
            items: HomeworkFilter.allCases,
            selection: store.homeworkFilter,
            title: { $0.rawValue },
            accent: store.theme.accent.color,
            onColor: store.theme.accent.onColor
        ) { next in
            store.homeworkFilter = next
        }
    }

    private var homeworkList: some View {
        let items = store.filteredHomework()

        return Group {
            if items.isEmpty {
                VStack(spacing: 8) {
                    Image(systemName: "checkmark.circle")
                        .font(.system(size: 28, weight: .light))
                        .foregroundStyle(DesignTokens.textMuted)
                    Text("В этой вкладке пусто")
                        .font(.system(size: 14, weight: .medium))
                        .foregroundStyle(DesignTokens.textMuted)
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 48)
                .oledCard(theme: store.theme, radius: 18)
            } else {
                LazyVStack(spacing: 12) {
                    ForEach(items) { item in
                        HomeworkRowCard(
                            item: item,
                            theme: store.theme,
                            isSolving: store.solvingIDs.contains(item.id),
                            sparkTrigger: store.lastSparkID == item.id,
                            onOpen: {
                                store.selectedHomework = item
                            },
                            onSolve: {
                                Task {
                                    await store.solveSingle(item)
                                }
                            }
                        )
                    }
                }
            }
        }
    }
}

private struct HomeworkRowCard: View {
    let item: HomeworkItem
    let theme: ThemeConfig
    let isSolving: Bool
    let sparkTrigger: Bool
    let onOpen: () -> Void
    let onSolve: () -> Void

    @State private var showBurst: Bool = false

    var body: some View {
        HStack(alignment: .center, spacing: 12) {
            Button(action: onOpen) {
                VStack(alignment: .leading, spacing: 8) {
                    HStack {
                        Text(item.subject)
                            .font(.system(size: 15, weight: .bold))
                            .foregroundStyle(.white)

                        if item.isCdz {
                            Text("ЦДЗ")
                                .font(.system(size: 9, weight: .bold, design: .monospaced))
                                .foregroundStyle(theme.accent.color)
                                .padding(.horizontal, 6)
                                .padding(.vertical, 2)
                                .overlay(
                                    Capsule()
                                        .strokeBorder(theme.accent.color.opacity(0.6), lineWidth: 1)
                                )
                        }

                        Spacer()

                        Text(item.dueLabel)
                            .font(.system(size: 11, weight: .semibold, design: .monospaced))
                            .monospacedDigit()
                            .foregroundStyle(DesignTokens.textMuted)
                    }

                    Text(item.text)
                        .font(.system(size: 13))
                        .foregroundStyle(.white.opacity(0.84))
                        .lineLimit(2)
                        .multilineTextAlignment(.leading)

                    HStack(spacing: 8) {
                        if let file = item.attachmentName {
                            HStack(spacing: 4) {
                                Image(systemName: "paperclip")
                                    .font(.system(size: 10))
                                Text(file)
                                    .font(.system(size: 11, weight: .medium))
                            }
                            .foregroundStyle(.white.opacity(0.75))
                            .padding(.horizontal, 8)
                            .padding(.vertical, 4)
                            .background(Color.white.opacity(0.08))
                            .clipShape(Capsule())
                        }

                        if item.isSolved {
                            Text("РЕШЕНО")
                                .font(.system(size: 10, weight: .bold, design: .monospaced))
                                .foregroundStyle(Color(hex: 0x4ADE80))
                        }
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .buttonStyle(.plain)

            ZStack {
                Button(action: onSolve) {
                    ZStack {
                        if isSolving {
                            ProgressView()
                                .scaleEffect(0.75)
                                .tint(theme.accent.onColor)
                        } else {
                            Image(systemName: item.isSolved ? "checkmark" : "bolt.fill")
                                .font(.system(size: 16, weight: .bold))
                                .foregroundStyle(
                                    item.isSolved
                                        ? Color(hex: 0x4ADE80)
                                        : theme.accent.onColor
                                )
                        }
                    }
                    .frame(width: 42, height: 42)
                    .background(
                        item.isSolved
                            ? Color.black
                            : theme.accent.color
                    )
                    .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                    .overlay(
                        RoundedRectangle(cornerRadius: 12, style: .continuous)
                            .strokeBorder(
                                item.isSolved
                                    ? Color(hex: 0x4ADE80).opacity(0.7)
                                    : Color.clear,
                                lineWidth: 1
                            )
                    )
                }
                .buttonStyle(.plain)
                .disabled(isSolving)

                if showBurst {
                    SparkBurstView(accent: theme.accent.color)
                }
            }
            .frame(width: 44, height: 44)
        }
        .padding(14)
        .oledCard(theme: theme, radius: 18)
        .onChange(of: sparkTrigger) { _, newValue in
            guard newValue else { return }
            showBurst = true
            Task {
                try? await Task.sleep(nanoseconds: 520_000_000)
                showBurst = false
            }
        }
    }
}

private struct SparkBurstView: View {
    let accent: Color
    @State private var expand = false

    var body: some View {
        ZStack {
            ForEach(0..<8, id: \.self) { i in
                let angle = Double(i) * (.pi / 4.0)
                Circle()
                    .fill(accent)
                    .frame(width: 4, height: 4)
                    .offset(
                        x: expand ? cos(angle) * 28 : 0,
                        y: expand ? sin(angle) * 28 : 0
                    )
                    .opacity(expand ? 0 : 1)
            }
        }
        .allowsHitTesting(false)
        .onAppear {
            withAnimation(.easeOut(duration: 0.45)) {
                expand = true
            }
        }
    }
}