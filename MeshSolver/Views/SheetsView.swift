import SwiftUI
import UIKit

// MARK: - 1. Чат «Ассистента»

struct AssistantSheetView: View {
    @EnvironmentObject private var store: AppStore
    @Environment(\.dismiss) private var dismiss
    @State private var input: String = ""

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                chatThreadBar

                ScrollViewReader { proxy in
                    ScrollView(showsIndicators: false) {
                        LazyVStack(alignment: .leading, spacing: 10) {
                            if store.chatMessages.isEmpty {
                                Text("Спроси про урок, задачу или попроси объяснить тему.")
                                    .font(.system(size: 13))
                                    .foregroundStyle(DesignTokens.textMuted)
                                    .padding(.top, 24)
                            }
                            ForEach(store.chatMessages) { msg in
                                HStack {
                                    if msg.isUser { Spacer() }
                                    VStack(alignment: .leading, spacing: 4) {
                                        Text(msg.text)
                                            .font(.system(size: 14))
                                            .foregroundStyle(
                                                msg.isUser
                                                    ? store.theme.accent.onColor
                                                    : .white
                                            )
                                        if let m = msg.modelLabel {
                                            Text(m)
                                                .font(.system(size: 10, design: .monospaced))
                                                .foregroundStyle(DesignTokens.textMuted)
                                        }
                                    }
                                    .padding(12)
                                    .background(
                                        msg.isUser
                                            ? store.theme.accent.color
                                            : Color.white.opacity(0.08)
                                    )
                                    .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                                    if !msg.isUser { Spacer() }
                                }
                                .id(msg.id)
                            }

                            if store.isAssistantThinking {
                                DotMatrixThinkingView(accent: store.theme.accent.color)
                                    .padding(.top, 6)
                                    .id("thinking-indicator")
                            }
                        }
                        .padding(16)
                    }
                    .onChange(of: store.chatMessages.count) { _, _ in
                        if let lastID = store.chatMessages.last?.id {
                            withAnimation(.easeOut(duration: 0.2)) {
                                proxy.scrollTo(lastID, anchor: .bottom)
                            }
                        }
                    }
                    .onChange(of: store.isAssistantThinking) { _, thinking in
                        if thinking {
                            withAnimation(.easeOut(duration: 0.2)) {
                                proxy.scrollTo("thinking-indicator", anchor: .bottom)
                            }
                        }
                    }
                }

                HStack(spacing: 10) {
                    TextField("Напиши вопрос...", text: $input)
                        .font(.system(size: 14))
                        .foregroundStyle(.white)
                        .submitLabel(.send)
                        .onSubmit {
                            sendCurrent()
                        }
                        .padding(11)
                        .background(Color.white.opacity(0.08))
                        .clipShape(Capsule())

                    Button {
                        sendCurrent()
                    } label: {
                        Image(systemName: "arrow.up")
                            .font(.system(size: 15, weight: .bold))
                            .foregroundStyle(store.theme.accent.onColor)
                            .frame(width: 40, height: 40)
                            .background(store.theme.accent.color)
                            .clipShape(Circle())
                    }
                    .buttonStyle(.plain)
                    .disabled(store.isAssistantThinking)
                }
                .padding(14)
                .background(Color.black)
            }
            .background(Color.black)
            .navigationTitle("Ассистент")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button("Очистить") { store.clearChat() }
                        .foregroundStyle(DesignTokens.textMuted)
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Закрыть") { dismiss() }
                        .foregroundStyle(store.theme.accent.color)
                }
            }
        }
        .preferredColorScheme(.dark)
    }

    private var chatThreadBar: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                Button {
                    withAnimation(.easeInOut(duration: 0.2)) {
                        store.createNewChat()
                    }
                } label: {
                    HStack(spacing: 4) {
                        Image(systemName: "plus")
                            .font(.system(size: 11, weight: .bold))
                        Text("Новый")
                            .font(.system(size: 11, weight: .bold, design: .monospaced))
                    }
                    .foregroundStyle(.white)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 6)
                    .background(Color.white.opacity(0.08))
                    .overlay(
                        Capsule()
                            .strokeBorder(DesignTokens.borderStrong, lineWidth: 1)
                    )
                    .clipShape(Capsule())
                }
                .buttonStyle(.plain)

                ForEach(store.chatThreads) { thread in
                    let active = (thread.id == store.activeChatID)
                    Button {
                        withAnimation(.easeInOut(duration: 0.2)) {
                            store.selectChat(thread.id)
                        }
                    } label: {
                        Text(thread.title)
                            .font(.system(size: 12, weight: active ? .bold : .medium))
                            .foregroundStyle(active ? store.theme.accent.onColor : .white.opacity(0.8))
                            .lineLimit(1)
                            .padding(.horizontal, 12)
                            .padding(.vertical, 6)
                            .background(active ? store.theme.accent.color : Color.black)
                            .overlay(
                                Capsule()
                                    .strokeBorder(
                                        active ? Color.clear : Color.white.opacity(0.22),
                                        lineWidth: 1
                                    )
                            )
                            .clipShape(Capsule())
                    }
                    .buttonStyle(.plain)
                    .contextMenu {
                        Button(role: .destructive) {
                            store.deleteChat(id: thread.id)
                        } label: {
                            Label("Удалить чат", systemImage: "trash")
                        }
                    }
                }
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 8)
        }
        .background(Color.black)
        .overlay(alignment: .bottom) {
            Rectangle()
                .fill(Color.white.opacity(0.1))
                .frame(height: 1)
        }
    }

    private func sendCurrent() {
        let text = input
        input = ""
        store.sendAssistantMessage(text)
    }
}

// MARK: - 2. Добавление / редактирование ДЗ (+)

struct AddHomeworkSheetView: View {
    @EnvironmentObject private var store: AppStore
    @Environment(\.dismiss) private var dismiss

    let editing: HomeworkItem?

    @State private var subject: String = SampleData.subjects[0]
    @State private var text: String = ""
    @State private var dueDate: Date = SampleData.dayOffset(1)
    @State private var isImportant: Bool = false

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    Text("ПРЕДМЕТ")
                        .font(.system(size: 10, weight: .bold, design: .monospaced))
                        .foregroundStyle(DesignTokens.textMuted)

                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 8) {
                            ForEach(SampleData.subjects, id: \.self) { sub in
                                let active = (subject == sub)
                                Button {
                                    subject = sub
                                } label: {
                                    Text(sub)
                                        .font(.system(size: 12, weight: .semibold))
                                        .foregroundStyle(
                                            active ? store.theme.accent.onColor : .white
                                        )
                                        .padding(.horizontal, 12)
                                        .padding(.vertical, 7)
                                        .background(
                                            active ? store.theme.accent.color : Color.black
                                        )
                                        .clipShape(Capsule())
                                        .overlay(
                                            Capsule().strokeBorder(
                                                active ? .clear : DesignTokens.borderStrong,
                                                lineWidth: 1
                                            )
                                        )
                                }
                                .buttonStyle(.plain)
                            }
                        }
                    }

                    Text("ЧТО ЗАДАЛИ")
                        .font(.system(size: 10, weight: .bold, design: .monospaced))
                        .foregroundStyle(DesignTokens.textMuted)

                    TextEditor(text: $text)
                        .frame(minHeight: 100)
                        .scrollContentBackground(.hidden)
                        .padding(10)
                        .background(Color.white.opacity(0.06))
                        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                        .foregroundStyle(.white)

                    DatePicker("Срок сдачи", selection: $dueDate, displayedComponents: .date)
                        .foregroundStyle(.white)
                        .tint(store.theme.accent.color)

                    Toggle("Важное задание", isOn: $isImportant)
                        .foregroundStyle(.white)
                        .tint(store.theme.accent.color)

                    HStack(spacing: 12) {
                        if let existing = editing {
                            Button("Удалить") {
                                store.deleteHomework(id: existing.id)
                                dismiss()
                            }
                            .font(.system(size: 14, weight: .bold))
                            .foregroundStyle(Color(hex: 0xEF4444))
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 12)
                            .overlay(
                                Capsule().strokeBorder(Color(hex: 0xEF4444).opacity(0.7), lineWidth: 1)
                            )
                        }

                        Button("Сохранить") {
                            let clean = text.trimmingCharacters(in: .whitespacesAndNewlines)
                            guard !clean.isEmpty else { return }
                            let item = HomeworkItem(
                                id: editing?.id ?? UUID(),
                                subject: subject,
                                shortSubject: SampleData.shortName(for: subject),
                                dueDate: dueDate,
                                text: clean,
                                attachmentName: editing?.attachmentName,
                                isImportant: isImportant,
                                isSolved: editing?.isSolved ?? false,
                                isCdz: editing?.isCdz ?? false,
                                solution: editing?.solution,
                                cheatSheet: editing?.cheatSheet
                            )
                            store.saveHomework(item)
                            dismiss()
                        }
                        .font(.system(size: 14, weight: .bold))
                        .foregroundStyle(store.theme.accent.onColor)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 12)
                        .background(store.theme.accent.color)
                        .clipShape(Capsule())
                    }
                    .padding(.top, 8)
                }
                .padding(16)
            }
            .background(Color.black)
            .navigationTitle(editing == nil ? "Новое задание" : "Изменить ДЗ")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Закрыть") { dismiss() }
                        .foregroundStyle(store.theme.accent.color)
                }
            }
            .onAppear {
                if let e = editing {
                    subject = e.subject
                    text = e.text
                    dueDate = e.dueDate
                    isImportant = e.isImportant
                }
            }
        }
        .preferredColorScheme(.dark)
    }
}

// MARK: - 3. Шторка решения ДЗ

struct HomeworkDetailSheetView: View {
    @EnvironmentObject private var store: AppStore
    @Environment(\.dismiss) private var dismiss

    let item: HomeworkItem
    @State private var cheatMode: Bool = false

    private var liveItem: HomeworkItem {
        store.homework.first(where: { $0.id == item.id }) ?? item
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    Text(liveItem.text)
                        .font(.system(size: 15))
                        .foregroundStyle(.white)
                        .padding(14)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .oledCard(theme: store.theme, radius: 16)

                    if let file = liveItem.attachmentName {
                        Label(file, systemImage: "paperclip")
                            .font(.system(size: 12, weight: .medium))
                            .foregroundStyle(.white.opacity(0.8))
                    }

                    Toggle("Режим шпаргалки", isOn: $cheatMode)
                        .foregroundStyle(.white)
                        .tint(store.theme.accent.color)

                    let shownText = cheatMode
                        ? (liveItem.cheatSheet ?? "Пока нет шпаргалки. Нажми «Решить».")
                        : (liveItem.solution ?? "Пока не решено. Нажми «Решить».")

                    Text(shownText)
                        .font(.system(size: cheatMode ? 15 : 14, weight: cheatMode ? .semibold : .regular))
                        .foregroundStyle(.white)
                        .padding(14)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .oledCard(theme: store.theme, radius: 16)

                    HStack(spacing: 10) {
                        Button("Решить ⚡") {
                            Task { await store.solveSingle(liveItem) }
                        }
                        .font(.system(size: 14, weight: .bold))
                        .foregroundStyle(store.theme.accent.onColor)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 12)
                        .background(store.theme.accent.color)
                        .clipShape(Capsule())

                        Button("Скопировать решение") {
                            UIPasteboard.general.string = shownText
                            store.showToast("Решение скопировано")
                        }
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(.white)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 12)
                        .overlay(
                            Capsule().strokeBorder(DesignTokens.borderStrong, lineWidth: 1)
                        )
                    }

                    if liveItem.isCdz {
                        Button {
                            dismiss()
                            DispatchQueue.main.asyncAfter(deadline: .now() + 0.25) {
                                store.showCdzSolver = true
                            }
                        } label: {
                            Label("Открыть решатель ЦДЗ", systemImage: "sparkles")
                                .font(.system(size: 13, weight: .bold))
                                .foregroundStyle(.white)
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 11)
                                .background(Color.white.opacity(0.08))
                                .clipShape(Capsule())
                                .overlay(
                                    Capsule().strokeBorder(store.theme.accent.color.opacity(0.6), lineWidth: 1)
                                )
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(16)
            }
            .background(Color.black)
            .navigationTitle(liveItem.subject)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Закрыть") { dismiss() }
                        .foregroundStyle(store.theme.accent.color)
                }
            }
        }
        .preferredColorScheme(.dark)
    }
}

// MARK: - 4. Вход в МЭШ

struct MeshLoginSheetView: View {
    @EnvironmentObject private var store: AppStore
    @Environment(\.dismiss) private var dismiss

    @State private var statusText: String = "Войди в school.mos.ru — токен сохранится автоматически"
    @State private var errorText: String? = nil
    @State private var showManualToken: Bool = false
    @State private var tokenInput: String = ""

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                VStack(alignment: .leading, spacing: 8) {
                    HStack(spacing: 8) {
                        Circle()
                            .fill(store.meshConnected ? Color(hex: 0x22C55E) : store.theme.accent.color)
                            .frame(width: 8, height: 8)
                        Text(errorText ?? statusText)
                            .font(.system(size: 12))
                            .foregroundStyle(errorText == nil ? DesignTokens.textMuted : Color(hex: 0xEF4444))
                            .lineLimit(2)
                        Spacer()
                    }

                    HStack(spacing: 8) {
                        Button {
                            showManualToken.toggle()
                        } label: {
                            Text(showManualToken ? "Скрыть токен" : "Ввести вручную")
                                .font(.system(size: 12, weight: .medium))
                                .foregroundStyle(.white.opacity(0.85))
                                .padding(.horizontal, 12)
                                .padding(.vertical, 7)
                                .overlay(
                                    Capsule().strokeBorder(DesignTokens.borderStrong, lineWidth: 1)
                                )
                        }
                        .buttonStyle(.plain)

                        if store.meshConnected {
                            Button {
                                store.saveMeshToken("")
                                store.saveMeshCookies("")
                                MeshOAuth.clearTokens()
                                statusText = "Сессия МЭШ сброшена"
                                store.showToast("Токен очищен")
                            } label: {
                                Text("Выйти")
                                    .font(.system(size: 12, weight: .medium))
                                    .foregroundStyle(Color(hex: 0xEF4444))
                                    .padding(.horizontal, 10)
                                    .padding(.vertical, 7)
                            }
                            .buttonStyle(.plain)
                        }
                    }

                    if showManualToken {
                        HStack(spacing: 8) {
                            SecureField("Bearer-токен МЭШ", text: $tokenInput)
                                .font(.system(size: 12))
                                .foregroundStyle(.white)
                                .padding(10)
                                .background(Color.white.opacity(0.08))
                                .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))

                            Button("OK") {
                                store.saveMeshToken(tokenInput)
                                store.showToast(
                                    store.meshConnected ? "МЭШ подключён" : "Токен очищен"
                                )
                                dismiss()
                            }
                            .font(.system(size: 12, weight: .bold))
                            .foregroundStyle(store.theme.accent.onColor)
                            .padding(.horizontal, 14)
                            .padding(.vertical, 10)
                            .background(store.theme.accent.color)
                            .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                        }
                    }
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 12)
                .background(Color.black)

                Divider()
                    .background(DesignTokens.borderStrong)

                MeshLoginWebView(
                    onSnapshot: { snapshot in
                        store.saveMeshToken(snapshot.token)
                        if !snapshot.cookies.isEmpty {
                            store.saveMeshCookies(snapshot.cookies)
                        }
                        store.applyMeshSnapshot(
                            homework: snapshot.homework,
                            lessons: snapshot.lessons,
                            grades: snapshot.grades,
                            notify: false
                        )
                        let parts = [
                            "ДЗ: \(snapshot.homework.count)",
                            "Уроков: \(snapshot.lessons.count)",
                            "Оценок: \(snapshot.grades.count)"
                        ].joined(separator: " · ")
                        store.lastMeshSyncAt = Date()
                        store.lastMeshSummary = parts
                        store.lastMeshError = nil
                        errorText = nil
                        statusText = "Подключено · \(parts)"
                        store.showToast("МЭШ · \(parts)")
                        if !snapshot.homework.isEmpty || !snapshot.lessons.isEmpty || !snapshot.grades.isEmpty {
                            dismiss()
                        }
                    },
                    onError: { message in
                        store.lastMeshError = message
                        errorText = message
                    },
                    onStatus: { message in
                        statusText = message
                    }
                )
            }
            .background(Color.black)
            .navigationTitle("Вход в МЭШ")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Закрыть") { dismiss() }
                        .foregroundStyle(store.theme.accent.color)
                }
            }
            .onAppear {
                tokenInput = store.meshToken()
                if let err = store.lastMeshError {
                    errorText = err
                } else if let summary = store.lastMeshSummary, store.meshConnected {
                    statusText = "МЭШ подключён · \(summary)"
                } else if store.meshConnected {
                    statusText = "МЭШ подключён · автообновление каждые 2 мин"
                }
            }
        }
        .preferredColorScheme(.dark)
    }
}