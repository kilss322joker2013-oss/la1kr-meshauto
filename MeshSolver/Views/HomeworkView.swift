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
        HStack(alignment: .center, spacing: 8) {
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
                store.showCdzSolver = true
            } label: {
                Text("ЦДЗ")
                    .font(.system(size: 11, weight: .bold, design: .monospaced))
                    .foregroundStyle(.white)
                    .padding(.horizontal, 11)
                    .padding(.vertical, 8)
                    .background(Color.black)
                    .overlay(
                        RoundedRectangle(cornerRadius: 10, style: .continuous)
                            .strokeBorder(DesignTokens.borderStrong, lineWidth: 1)
                    )
                    .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
            }
            .buttonStyle(.plain)

            Button {
                store.solveAllFiltered()
            } label: {
                HStack(spacing: 5) {
                    if store.isBatchSolving {
                        ProgressView()
                            .scaleEffect(0.7)
                            .tint(store.theme.accent.onColor)
                    } else {
                        Text("Решить всё")
                            .font(.system(size: 11, weight: .bold, design: .monospaced))
                    }
                }
                .foregroundStyle(store.theme.accent.onColor)
                .padding(.horizontal, 12)
                .padding(.vertical, 8)
                .background(store.theme.accent.color)
                .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
            }
            .buttonStyle(.plain)
            .disabled(store.isBatchSolving)
        }
    }

    private var filterBar: some View {
        ScrollView(.horizontal, showsIndicators: false) {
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
    }

    private var homeworkList: some View {
        let items = store.filteredHomework()
        let activeItems = items.filter { !$0.isSolved }
        let solvedItems = items.filter { $0.isSolved }
        let showSplit = store.homeworkFilter != .done && !solvedItems.isEmpty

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
                .oledCard(theme: store.theme)
            } else if showSplit {
                LazyVStack(spacing: store.theme.compactDensity ? 8 : 12) {
                    ForEach(activeItems) { item in
                        rowCard(for: item)
                    }

                    HStack(spacing: 8) {
                        Rectangle()
                            .fill(Color.white.opacity(0.14))
                            .frame(height: 1)
                        Text("ВЫПОЛНЕНО · \(solvedItems.count)")
                            .font(.system(size: 10, weight: .bold, design: .monospaced))
                            .tracking(0.9)
                            .foregroundStyle(DesignTokens.textMuted)
                        Rectangle()
                            .fill(Color.white.opacity(0.14))
                            .frame(height: 1)
                    }
                    .padding(.vertical, 4)

                    ForEach(solvedItems) { item in
                        rowCard(for: item)
                    }
                }
            } else {
                LazyVStack(spacing: store.theme.compactDensity ? 8 : 12) {
                    ForEach(items) { item in
                        rowCard(for: item)
                    }
                }
            }
        }
    }

    private func rowCard(for item: HomeworkItem) -> some View {
        HomeworkRowCard(
            item: item,
            theme: store.theme,
            isSolving: store.solvingIDs.contains(item.id),
            sparkTrigger: store.lastSparkID == item.id,
            onToggleSolved: {
                withAnimation(.spring(response: 0.35, dampingFraction: 0.85)) {
                    store.toggleSolved(id: item.id)
                }
            },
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

private struct HomeworkRowCard: View {
    let item: HomeworkItem
    let theme: ThemeConfig
    let isSolving: Bool
    let sparkTrigger: Bool
    let onToggleSolved: () -> Void
    let onOpen: () -> Void
    let onSolve: () -> Void

    @State private var showBurst: Bool = false

    var body: some View {
        HStack(alignment: .center, spacing: 10) {
            Button(action: onToggleSolved) {
                ZStack {
                    RoundedRectangle(cornerRadius: 7, style: .continuous)
                        .fill(item.isSolved ? Color(hex: 0x4ADE80).opacity(0.18) : Color.clear)
                        .frame(width: 24, height: 24)
                    RoundedRectangle(cornerRadius: 7, style: .continuous)
                        .strokeBorder(
                            item.isSolved ? Color(hex: 0x4ADE80) : Color.white.opacity(0.35),
                            lineWidth: 1.5
                        )
                        .frame(width: 24, height: 24)
                    if item.isSolved {
                        Image(systemName: "checkmark")
                            .font(.system(size: 12, weight: .bold))
                            .foregroundStyle(Color(hex: 0x4ADE80))
                    }
                }
                .frame(width: 32, height: 32)
            }
            .buttonStyle(.plain)

            Button(action: onOpen) {
                VStack(alignment: .leading, spacing: theme.compactDensity ? 5 : 7) {
                    HStack(spacing: 6) {
                        Text(item.subject)
                            .font(.system(size: 14, weight: .bold))
                            .strikethrough(item.isSolved, color: .white.opacity(0.5))
                            .foregroundStyle(.white.opacity(item.isSolved ? 0.55 : 1.0))

                        if item.isControlWork {
                            Text("К/Р")
                                .font(.system(size: 9, weight: .bold, design: .monospaced))
                                .foregroundStyle(DesignTokens.alertRed)
                                .padding(.horizontal, 6)
                                .padding(.vertical, 2)
                                .background(DesignTokens.alertRed.opacity(0.12))
                                .overlay(
                                    Capsule()
                                        .strokeBorder(DesignTokens.alertRed.opacity(0.75), lineWidth: 1)
                                )
                                .clipShape(Capsule())
                        }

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
                            .font(.system(size: 10, weight: .semibold, design: .monospaced))
                            .monospacedDigit()
                            .foregroundStyle(DesignTokens.textMuted)
                    }

                    Text(item.text)
                        .font(.system(size: 12.5))
                        .strikethrough(item.isSolved, color: .white.opacity(0.35))
                        .foregroundStyle(.white.opacity(item.isSolved ? 0.42 : 0.84))
                        .lineLimit(2)
                        .multilineTextAlignment(.leading)

                    if let file = item.attachmentName {
                        HStack(spacing: 4) {
                            Image(systemName: "paperclip")
                                .font(.system(size: 10))
                            Text(file)
                                .font(.system(size: 10.5, weight: .medium))
                        }
                        .foregroundStyle(.white.opacity(0.65))
                        .padding(.horizontal, 7)
                        .padding(.vertical, 3)
                        .background(Color.white.opacity(0.07))
                        .clipShape(Capsule())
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
                                .scaleEffect(0.7)
                                .tint(theme.accent.onColor)
                        } else if item.isSolved {
                            Image(systemName: "arrow.clockwise")
                                .font(.system(size: 13, weight: .semibold))
                                .foregroundStyle(DesignTokens.textMuted)
                        } else {
                            Text("ИИ")
                                .font(.system(size: 11, weight: .bold, design: .monospaced))
                                .foregroundStyle(theme.accent.onColor)
                        }
                    }
                    .frame(width: 38, height: 38)
                    .background(
                        item.isSolved
                            ? Color.white.opacity(0.05)
                            : theme.accent.color
                    )
                    .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                    .overlay(
                        RoundedRectangle(cornerRadius: 10, style: .continuous)
                            .strokeBorder(
                                item.isSolved
                                    ? Color.white.opacity(0.18)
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
            .frame(width: 40, height: 40)
        }
        .padding(theme.compactDensity ? 11 : 13)
        .oledCard(theme: theme)
        .overlay(
            RoundedRectangle(cornerRadius: CGFloat(theme.cardRadius), style: .continuous)
                .strokeBorder(
                    item.isControlWork && !item.isSolved
                        ? DesignTokens.alertRed.opacity(0.55)
                        : Color.clear,
                    lineWidth: 1
                )
                .allowsHitTesting(false)
        )
        .opacity(item.isSolved ? 0.72 : 1.0)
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