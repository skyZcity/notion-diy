import SwiftUI

@MainActor
private final class AISettingsViewModel: ObservableObject {
    @Published var apiKeyDraft = ""
    @Published var saveError: String?

    func save(using settings: AIProviderSettingsStore) {
        settings.savePreferences()
        let trimmed = apiKeyDraft.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else {
            saveError = nil
            return
        }
        do {
            try settings.saveAPIKey(trimmed)
            apiKeyDraft = ""
            saveError = nil
        } catch {
            saveError = error.localizedDescription
        }
    }

    func clearKey(using settings: AIProviderSettingsStore) {
        settings.clearAPIKey()
        apiKeyDraft = ""
        saveError = nil
    }
}

struct AISettingsView: View {
    @EnvironmentObject private var settings: AIProviderSettingsStore
    @StateObject private var model = AISettingsViewModel()

    var body: some View {
        Form {
            Section {
                TextField(L10n.tr("ai.settings.baseURL"), text: $settings.baseURLString)
                    .textFieldStyle(.roundedBorder)

                TextField(L10n.tr("ai.settings.model"), text: $settings.model)
                    .textFieldStyle(.roundedBorder)
            }

            Section {
                if settings.hasAPIKey {
                    LabeledContent(L10n.tr("ai.settings.apiKey")) {
                        Text(L10n.tr("ai.settings.saved"))
                            .foregroundStyle(.secondary)
                    }
                }

                SecureField(L10n.tr("ai.settings.keyHint"), text: $model.apiKeyDraft)
                    .textFieldStyle(.roundedBorder)
            }

            if let saveError = model.saveError {
                Section {
                    Text(saveError)
                        .foregroundStyle(.red)
                        .font(.caption)
                }
            }

            Section {
                Button(L10n.tr("ai.settings.save")) {
                    model.save(using: settings)
                }
                .keyboardShortcut(.defaultAction)

                if settings.hasAPIKey {
                    Button(L10n.tr("ai.settings.clearKey"), role: .destructive) {
                        model.clearKey(using: settings)
                    }
                }
            }
        }
        .formStyle(.grouped)
        .padding()
        .frame(minWidth: 420, minHeight: 360)
    }
}
