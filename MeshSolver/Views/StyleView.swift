import SwiftUI
import UniformTypeIdentifiers

struct StyleView: View {
    @EnvironmentObject private var store: AppStore

    @State private var draftKey: String = ""
    @State private var draftBaseURL: String = ""
    @State private var draftModel: String = ""
    @State private var isTestingAI: Bool = false
    @State private var testStatusText: String? = nil
    @State private var testStatusOK: Bool = false

    @State private var showFileImporter: Bool = false
    @State private var bookSubject: String = SampleData.subjects[0]
    @State private var bookTitle: String = ""

    var body: some View {
        ScrollView(showsIndicators: false) {
            VStack(spacing: store.theme.compactDensity ? 10 : 14) {
                headerRow
                accentSection
                geometrySection
                contrastSection
                backgroundSection
                animationSection
                clockAndDropsSection
                aiSection
                textbooksSection
            }
            .padding(.horizontal, 16)
            .padding(.top, 10)
            .padding(.bottom, 104)
        }
        .onAppear { loadProviderDraft(store.aiConfig.activeProvider) }
        .fileImporter(
            isPresented: $showFileImporter,
            allowedContentTypes: [.pdf, .image, .plainText],
            allowsMultipleSelection: false
        ) { result in
            if case .success(let urls) = result, let url = urls.first {
                store.importTextbook(
                    url: url,
                    subject: bookSubject,
                    title: bookTitle
                )
                bookTitle = ""
            }
        }
    }

    private var headerRow: some View {
        HStack {
            Text("Стиль")
                .font(.system(size: 28, weight: .bold))
                .foregroundStyle(.white)
            Spacer()
            Button("Сброс") {
                store.resetTheme()
            }
            .font(.system(size: 12, weight: .bold))
            .foregroundStyle(store.theme.accent.onColor)
            .padding(.horizontal, 14)
            .padding(.vertical, 7)
            .background(store.theme.accent.color)
            .clipShape(Capsule())
        }
    }

    private var accentSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            sectionTitle("АКЦЕНТНЫЙ ЦВЕТ")
            HStack(spacing: 12) {
                ForEach(AccentOption.allCases) { opt in
                    let active = (store.theme.accent == opt)
                    Button {
                        withAnimation(.spring(response: 0.3, dampingFraction: 0.8)) {
                            store.theme.accent = opt
                        }
                    } label: {
                        Circle()
                            .fill(opt.color)
                            .frame(width: 34, height: 34)
                            .overlay(
                                Circle()
                                    .strokeBorder(
                                        active ? Color.white : Color.clear,
                                        lineWidth: 2
                                    )
                                    .padding(-4)
                            )
                    }
                    .buttonStyle(.plain)
                }
                Spacer()
            }
            Text("Красный зарезервирован только для К/Р и двоек.")
                .font(.system(size: 11))
                .foregroundStyle(DesignTokens.textMuted)
        }
        .padding(14)
        .oledCard(theme: store.theme)
    }

    private var geometrySection: some View {
        VStack(alignment: .leading, spacing: 12) {
            sectionTitle("ФОРМА И ПЛОТНОСТЬ")

            HStack {
                Text("Скругление карточек")
                    .font(.system(size: 13, weight: .medium))
                    .foregroundStyle(.white)
                Spacer()
                HStack(spacing: 6) {
                    ForEach([8.0, 14.0, 22.0], id: \.self) { val in
                        let active = Int(store.theme.cardRadius) == Int(val)
                        Button {
                            withAnimation(.easeInOut(duration: 0.2)) {
                                store.theme.cardRadius = val
                            }
                        } label: {
                            Text("\(Int(val))")
                                .font(.system(size: 11, weight: .bold, design: .monospaced))
                                .foregroundStyle(active ? store.theme.accent.onColor : .white)
                                .padding(.horizontal, 10)
                                .padding(.vertical, 5)
                                .background(active ? store.theme.accent.color : Color.white.opacity(0.08))
                                .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                        }
                        .buttonStyle(.plain)
                    }
                }
            }

            HStack {
                Text("Толщина обводки")
                    .font(.system(size: 13, weight: .medium))
                    .foregroundStyle(.white)
                Spacer()
                HStack(spacing: 6) {
                    ForEach([0.5, 1.0, 1.5], id: \.self) { val in
                        let active = abs(store.theme.borderWidth - val) < 0.1
                        Button {
                            withAnimation(.easeInOut(duration: 0.2)) {
                                store.theme.borderWidth = val
                            }
                        } label: {
                            Text(String(format: "%.1f", val))
                                .font(.system(size: 11, weight: .bold, design: .monospaced))
                                .foregroundStyle(active ? store.theme.accent.onColor : .white)
                                .padding(.horizontal, 9)
                                .padding(.vertical, 5)
                                .background(active ? store.theme.accent.color : Color.white.opacity(0.08))
                                .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                        }
                        .buttonStyle(.plain)
                    }
                }
            }

            Toggle("Компактный режим", isOn: $store.theme.compactDensity)
                .tint(store.theme.accent.color)
                .foregroundStyle(.white)
                .font(.system(size: 14, weight: .medium))
        }
        .padding(14)
        .oledCard(theme: store.theme)
    }

    private var contrastSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            sectionTitle("КОНТРАСТ И МОДУЛИ")
            Toggle("Максимальный OLED (21:1)", isOn: $store.theme.maxOLEDContrast)
                .tint(store.theme.accent.color)
                .foregroundStyle(.white)
                .font(.system(size: 14, weight: .medium))
            Toggle("Неоновая обводка карточек", isOn: $store.theme.neonBorder)
                .tint(store.theme.accent.color)
                .foregroundStyle(.white)
                .font(.system(size: 14, weight: .medium))
            Toggle("Баннер контрольных", isOn: $store.theme.showKrBanner)
                .tint(store.theme.accent.color)
                .foregroundStyle(.white)
                .font(.system(size: 14, weight: .medium))
            Toggle("Показывать отмазки", isOn: $store.theme.showExcuseCard)
                .tint(store.theme.accent.color)
                .foregroundStyle(.white)
                .font(.system(size: 14, weight: .medium))
        }
        .padding(14)
        .oledCard(theme: store.theme)
    }

    private var backgroundSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            sectionTitle("ФОНОВЫЙ ЭФФЕКТ")
            SpringSegmentedPicker(
                items: BackgroundEffect.allCases,
                selection: store.theme.effect,
                title: { $0.rawValue },
                accent: store.theme.accent.color,
                onColor: store.theme.accent.onColor
            ) { store.theme.effect = $0 }

            sliderRow(
                label: "Интенсивность",
                valueText: "\(Int(store.theme.effectIntensity * 100))%"
            )
            Slider(value: $store.theme.effectIntensity, in: 0.1...1.0)
                .tint(store.theme.accent.color)
        }
        .padding(14)
        .oledCard(theme: store.theme, radius: 18)
    }

    private var animationSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            sectionTitle("АНИМАЦИИ И РАЗМЫТИЕ")
            sliderRow(
                label: "Сила размытия",
                valueText: "\(Int(store.theme.blurStrength)) px"
            )
            Slider(value: $store.theme.blurStrength, in: 0...24, step: 1)
                .tint(store.theme.accent.color)

            sliderRow(
                label: "Скорость анимаций",
                valueText: String(format: "%.1fx", store.theme.animSpeed)
            )
            Slider(value: $store.theme.animSpeed, in: 0.5...2.0, step: 0.1)
                .tint(store.theme.accent.color)
        }
        .padding(14)
        .oledCard(theme: store.theme, radius: 18)
    }

    private var clockAndDropsSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            sectionTitle("ЧАСЫ И КАПЛИ")
            SpringSegmentedPicker(
                items: ClockStyle.allCases,
                selection: store.theme.clockStyle,
                title: { $0.rawValue },
                accent: store.theme.accent.color,
                onColor: store.theme.accent.onColor
            ) { store.theme.clockStyle = $0 }

            SpringSegmentedPicker(
                items: DropAnimation.allCases,
                selection: store.theme.dropAnimation,
                title: { $0.rawValue },
                accent: store.theme.accent.color,
                onColor: store.theme.accent.onColor
            ) { store.theme.dropAnimation = $0 }
        }
        .padding(14)
        .oledCard(theme: store.theme, radius: 18)
    }

    private var aiSection: some View {
        let provider = store.aiConfig.activeProvider
        return VStack(alignment: .leading, spacing: 12) {
            HStack {
                sectionTitle("ИИ-ПРОВАЙДЕРЫ")
                Spacer()
                Text(store.hasAPIKey(for: provider) ? "КЛЮЧ ОК" : "НЕТ КЛЮЧА")
                    .font(.system(size: 10, weight: .bold, design: .monospaced))
                    .foregroundStyle(
                        store.hasAPIKey(for: provider)
                            ? Color(hex: 0x4ADE80)
                            : Color(hex: 0xFBBF24)
                    )
            }

            SpringSegmentedPicker(
                items: AIProvider.allCases,
                selection: provider,
                title: { $0.rawValue },
                accent: store.theme.accent.color,
                onColor: store.theme.accent.onColor
            ) { next in
                store.aiConfig.activeProvider = next
                loadProviderDraft(next)
            }

            oledField("Base URL", text: $draftBaseURL)
            oledField("Модель", text: $draftModel)

            if !provider.presetModels.isEmpty {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 6) {
                        ForEach(provider.presetModels, id: \.self) { m in
                            let active = (draftModel == m)
                            Button {
                                draftModel = m
                            } label: {
                                Text(m)
                                    .font(.system(size: 11, weight: .semibold, design: .monospaced))
                                    .foregroundStyle(active ? store.theme.accent.onColor : .white.opacity(0.85))
                                    .padding(.horizontal, 10)
                                    .padding(.vertical, 5)
                                    .background(active ? store.theme.accent.color : Color.white.opacity(0.08))
                                    .clipShape(Capsule())
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
            }

            SecureField("API-ключ (хранится в Keychain)", text: $draftKey)
                .font(.system(size: 13))
                .foregroundStyle(.white)
                .padding(10)
                .background(Color.white.opacity(0.06))
                .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))

            HStack {
                Text("Резервный провайдер")
                    .font(.system(size: 12))
                    .foregroundStyle(DesignTokens.textMuted)
                Spacer()
                Picker("Резервный провайдер", selection: Binding<AIProvider?>(
                    get: { store.aiConfig.fallbackProvider },
                    set: { store.aiConfig.fallbackProvider = $0 }
                )) {
                    Text("Нет").tag(AIProvider?.none)
                    ForEach(AIProvider.allCases) { p in
                        Text(p.rawValue).tag(AIProvider?.some(p))
                    }
                }
                .tint(store.theme.accent.color)
            }

            if let status = testStatusText {
                Text(status)
                    .font(.system(size: 11, design: .monospaced))
                    .foregroundStyle(testStatusOK ? Color(hex: 0x4ADE80) : Color(hex: 0xEF4444))
                    .lineLimit(3)
            }

            HStack(spacing: 8) {
                Button {
                    store.aiConfig.setProfile(
                        AIProfile(baseURL: draftBaseURL, model: draftModel),
                        for: provider
                    )
                    store.saveAPIKey(draftKey, for: provider)
                    store.showToast("Сохранено · \(provider.rawValue)")
                } label: {
                    Text("Сохранить")
                        .font(.system(size: 13, weight: .bold))
                        .foregroundStyle(store.theme.accent.onColor)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 10)
                        .background(store.theme.accent.color)
                        .clipShape(Capsule())
                }
                .buttonStyle(.plain)

                Button {
                    guard !isTestingAI else { return }
                    store.aiConfig.setProfile(
                        AIProfile(baseURL: draftBaseURL, model: draftModel),
                        for: provider
                    )
                    store.saveAPIKey(draftKey, for: provider)
                    isTestingAI = true
                    testStatusText = "Проверяю \(provider.rawValue)..."
                    testStatusOK = false
                    Task {
                        defer { isTestingAI = false }
                        do {
                            let reply = try await AIService.testConnection(
                                provider: provider,
                                baseURL: draftBaseURL,
                                model: draftModel,
                                apiKey: draftKey
                            )
                            testStatusOK = true
                            testStatusText = "ОК · \(reply)"
                        } catch {
                            testStatusOK = false
                            testStatusText = error.localizedDescription
                        }
                    }
                } label: {
                    Text(isTestingAI ? "Проверка..." : "Проверить ИИ")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(.white)
                        .padding(.horizontal, 14)
                        .padding(.vertical, 10)
                        .overlay(
                            Capsule().strokeBorder(DesignTokens.borderStrong, lineWidth: 1)
                        )
                }
                .buttonStyle(.plain)
            }
        }
        .padding(14)
        .oledCard(theme: store.theme, radius: 18)
    }

    private var textbooksSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                sectionTitle("УЧЕБНИКИ (PDF / ФОТО)")
                Spacer()
                if store.isImportingTextbook {
                    ProgressView().scaleEffect(0.75)
                }
            }

            oledField("Название (необязательно)", text: $bookTitle)

            Picker("Предмет", selection: $bookSubject) {
                ForEach(SampleData.subjects, id: \.self) { sub in
                    Text(sub).tag(sub)
                }
            }
            .tint(store.theme.accent.color)

            Button {
                showFileImporter = true
            } label: {
                HStack(spacing: 6) {
                    Image(systemName: "doc.badge.plus")
                    Text("Прикрепить учебник")
                }
                .font(.system(size: 13, weight: .bold))
                .foregroundStyle(store.theme.accent.onColor)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 10)
                .background(store.theme.accent.color)
                .clipShape(Capsule())
            }
            .buttonStyle(.plain)

            ForEach(store.textbooks) { doc in
                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(doc.title)
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundStyle(.white)
                        Text("\(doc.subject) · \(doc.pageCount) стр.")
                            .font(.system(size: 11))
                            .foregroundStyle(DesignTokens.textMuted)
                    }
                    Spacer()
                    Button {
                        store.deleteTextbook(id: doc.id)
                    } label: {
                        Image(systemName: "trash")
                            .font(.system(size: 13))
                            .foregroundStyle(Color(hex: 0xEF4444))
                    }
                    .buttonStyle(.plain)
                }
                .padding(.top, 4)
            }
        }
        .padding(14)
        .oledCard(theme: store.theme, radius: 18)
    }

    private func loadProviderDraft(_ provider: AIProvider) {
        let p = store.aiConfig.profile(for: provider)
        draftBaseURL = p.baseURL
        draftModel = p.model
        draftKey = store.apiKey(for: provider)
    }

    private func sectionTitle(_ text: String) -> some View {
        Text(text)
            .font(.system(size: 11, weight: .semibold, design: .monospaced))
            .tracking(0.9)
            .foregroundStyle(DesignTokens.textMuted)
    }

    private func sliderRow(label: String, valueText: String) -> some View {
        HStack {
            Text(label)
                .font(.system(size: 13))
                .foregroundStyle(.white)
            Spacer()
            Text(valueText)
                .font(.system(size: 12, weight: .semibold, design: .monospaced))
                .monospacedDigit()
                .foregroundStyle(store.theme.accent.color)
        }
    }

    private func oledField(_ placeholder: String, text: Binding<String>) -> some View {
        TextField(placeholder, text: text)
            .font(.system(size: 13))
            .foregroundStyle(.white)
            .textInputAutocapitalization(.never)
            .autocorrectionDisabled()
            .padding(10)
            .background(Color.white.opacity(0.06))
            .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
    }
}