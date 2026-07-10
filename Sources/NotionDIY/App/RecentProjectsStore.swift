import Foundation

/// Tracks recently opened project package paths in `UserDefaults` (max 10).
final class RecentProjectsStore {
    static let defaultKey = "notionDIY.recentProjectPaths"
    static let defaultLimit = 10

    private let defaults: UserDefaults
    private let key: String
    private let limit: Int
    private let fileManager: FileManager

    init(
        defaults: UserDefaults = .standard,
        key: String = RecentProjectsStore.defaultKey,
        limit: Int = RecentProjectsStore.defaultLimit,
        fileManager: FileManager = .default
    ) {
        self.defaults = defaults
        self.key = key
        self.limit = max(1, limit)
        self.fileManager = fileManager
    }

    /// Returns recent package URLs, dropping any paths that no longer exist.
    func recentURLs() -> [URL] {
        let stored = defaults.stringArray(forKey: key) ?? []
        var existing: [URL] = []
        var pruned = false

        for path in stored {
            if fileManager.fileExists(atPath: path) {
                existing.append(URL(fileURLWithPath: path, isDirectory: true))
            } else {
                pruned = true
            }
        }

        if pruned {
            save(existing)
        }
        return existing
    }

    /// Records a successful open/create, moving the path to the front and capping at `limit`.
    func recordOpen(_ url: URL) {
        let standardized = url.standardizedFileURL
        var urls = recentURLs().filter {
            $0.standardizedFileURL != standardized
        }
        urls.insert(standardized, at: 0)
        if urls.count > limit {
            urls = Array(urls.prefix(limit))
        }
        save(urls)
    }

    func remove(_ url: URL) {
        let standardized = url.standardizedFileURL
        let urls = recentURLs().filter {
            $0.standardizedFileURL != standardized
        }
        save(urls)
    }

    private func save(_ urls: [URL]) {
        defaults.set(urls.map(\.path), forKey: key)
    }
}
