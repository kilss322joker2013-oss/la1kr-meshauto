import Foundation

enum AIProvider: String, CaseIterable, Identifiable, Codable {
    case zai = "Z.AI"
    case gemini = "Gemini"
    case deepseek = "DeepSeek"
    case openai = "OpenAI"
    case custom = "Свой"

    var id: String { rawValue }

    var defaultBaseURL: String {
        switch self {
        case .zai:
            return "https://api.z.ai/api/paas/v4"
        case .gemini:
            return "https://generativelanguage.googleapis.com/v1beta/openai"
        case .deepseek:
            return "https://api.deepseek.com/v1"
        case .openai:
            return "https://api.openai.com/v1"
        case .custom:
            return ""
        }
    }

    var defaultModel: String {
        switch self {
        case .zai: return "glm-4.7-flash"
        case .gemini: return "gemini-4-hydrogen"
        case .deepseek: return "deepseek-flash"
        case .openai: return "gpt-5.4"
        case .custom: return ""
        }
    }

    var presetModels: [String] {
        switch self {
        case .zai: return ["glm-4.7-flash", "glm-4.5-flash", "glm-4.7"]
        case .gemini: return ["gemini-4-hydrogen", "gemini-3.8-flash"]
        case .deepseek: return ["deepseek-flash", "deepseek-v4-pro"]
        case .openai: return ["gpt-5.4", "gpt-5.4-pro"]
        case .custom: return []
        }
    }
}

struct AIProfile: Codable, Equatable {
    var baseURL: String
    var model: String

    var chatCompletionsURL: URL? {
        var clean = baseURL
            .trimmingCharacters(in: .whitespacesAndNewlines)
        while clean.hasSuffix("/") {
            clean.removeLast()
        }
        guard !clean.isEmpty else { return nil }
        if !clean.hasSuffix("/chat/completions") {
            clean += "/chat/completions"
        }
        return URL(string: clean)
    }
}

struct AIConfig: Codable, Equatable {
    var activeProvider: AIProvider = .zai
    var fallbackProvider: AIProvider? = .gemini
    var profiles: [String: AIProfile] = AIConfig.defaultProfiles()

    static func defaultProfiles() -> [String: AIProfile] {
        var dict: [String: AIProfile] = [:]
        for item in AIProvider.allCases {
            dict[item.rawValue] = AIProfile(
                baseURL: item.defaultBaseURL,
                model: item.defaultModel
            )
        }
        return dict
    }

    func profile(for provider: AIProvider) -> AIProfile {
        profiles[provider.rawValue] ?? AIProfile(
            baseURL: provider.defaultBaseURL,
            model: provider.defaultModel
        )
    }

    mutating func setProfile(
        _ profile: AIProfile,
        for provider: AIProvider
    ) {
        profiles[provider.rawValue] = profile
    }

    var activeProfile: AIProfile {
        profile(for: activeProvider)
    }
}

struct TextbookDoc: Identifiable, Codable, Equatable {
    var id: UUID = UUID()
    var title: String
    var subject: String
    var fileName: String
    var pageCount: Int
    var chunkCount: Int
    var addedAt: Date = Date()
}

struct TextbookChunk: Identifiable, Codable, Equatable {
    var id: UUID = UUID()
    var docID: UUID
    var subject: String
    var page: Int
    var text: String
}