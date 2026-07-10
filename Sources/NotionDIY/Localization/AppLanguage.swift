import Foundation
import SwiftUI

enum AppLanguage: String, CaseIterable, Identifiable {
    case system
    case chinese
    case english

    var id: String { rawValue }

    var menuTitle: String {
        switch self {
        case .system: return L10n.tr("language.system")
        case .chinese: return "简体中文"
        case .english: return "English"
        }
    }

    var localeIdentifier: String? {
        switch self {
        case .system: return nil
        case .chinese: return "zh-Hans"
        case .english: return "en"
        }
    }
}

@MainActor
final class AppLanguageStore: ObservableObject {
    static let shared = AppLanguageStore()

    private static let defaultsKey = "notiondiy.appLanguage"

    @Published private(set) var language: AppLanguage {
        didSet {
            UserDefaults.standard.set(language.rawValue, forKey: Self.defaultsKey)
        }
    }

    var locale: Locale {
        if let identifier = language.localeIdentifier {
            return Locale(identifier: identifier)
        }
        return .autoupdatingCurrent
    }

    var resolvedLanguageCode: String {
        if let identifier = language.localeIdentifier {
            return identifier
        }
        let preferred = Locale.preferredLanguages.first ?? "en"
        if preferred.hasPrefix("zh") {
            return "zh-Hans"
        }
        return "en"
    }

    init() {
        if let raw = UserDefaults.standard.string(forKey: Self.defaultsKey),
           let stored = AppLanguage(rawValue: raw)
        {
            language = stored
        } else {
            language = .system
        }
    }

    func setLanguage(_ language: AppLanguage) {
        self.language = language
    }
}
