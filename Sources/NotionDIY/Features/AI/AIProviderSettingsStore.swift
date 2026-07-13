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

    @Published var baseURLString: String
    @Published var model: String

    var configuration: AIProviderConfiguration? {
        let trimmed = baseURLString.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let url = URL(string: trimmed), !model.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            return nil
        }
        return AIProviderConfiguration(baseURL: url, model: model.trimmingCharacters(in: .whitespacesAndNewlines))
    }

    var hasAPIKey: Bool { keychain.load() != nil }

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
        objectWillChange.send()
    }

    func clearAPIKey() {
        keychain.clear()
        objectWillChange.send()
    }

    func loadAPIKey() -> String? { keychain.load() }
}
