import Foundation
import NotionDIYCore
import SwiftUI

@MainActor
final class AIProviderSettingsStore: ObservableObject {
    static let shared = AIProviderSettingsStore()

    private let defaults: UserDefaults
    private let keychain = KeychainAPIKeyStore()

    private enum Keys {
        static let baseURL = "ai.baseURL"
        static let model = "ai.model"
    }

    private enum APIKeyCache {
        case unset
        case loaded(String?)
    }

    private var apiKeyCache: APIKeyCache = .unset

    @Published var baseURLString: String
    @Published var model: String

    var configuration: AIProviderConfiguration? {
        let trimmed = baseURLString.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let url = URL(string: trimmed), !model.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            return nil
        }
        return AIProviderConfiguration(baseURL: url, model: model.trimmingCharacters(in: .whitespacesAndNewlines))
    }

    var hasAPIKey: Bool { loadAPIKey() != nil }

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        self.baseURLString = defaults.string(forKey: Keys.baseURL) ?? "https://api.openai.com/v1"
        self.model = defaults.string(forKey: Keys.model) ?? "gpt-4o-mini"
    }

    func savePreferences() {
        defaults.set(baseURLString, forKey: Keys.baseURL)
        defaults.set(model, forKey: Keys.model)
    }

    func saveAPIKey(_ key: String) throws {
        let trimmed = key.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { throw AIProviderError.missingAPIKey }
        try keychain.save(trimmed)
        apiKeyCache = .loaded(trimmed)
        objectWillChange.send()
    }

    func clearAPIKey() {
        keychain.clear()
        apiKeyCache = .loaded(nil)
        objectWillChange.send()
    }

    func loadAPIKey() -> String? {
        switch apiKeyCache {
        case .unset:
            let key = keychain.load()
            apiKeyCache = .loaded(key)
            return key
        case .loaded(let key):
            return key
        }
    }

    /// Prefetch Keychain once at launch so later AI sends do not re-prompt.
    func warmAPIKeyCache() {
        _ = loadAPIKey()
    }
}
