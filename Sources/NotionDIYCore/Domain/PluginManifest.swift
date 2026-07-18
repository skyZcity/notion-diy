import Foundation

public enum PluginValidationError: Error, Equatable, Sendable {
    case unsupportedSchemaVersion(Int)
    case emptyID
    case invalidID(String)
    case emptyName
    case emptyVersion
    case emptyCapability
    case invalidCapability(String)
}

/// Read-only local plugin declaration. Capabilities are opaque strings; no code is loaded or executed.
public struct PluginManifest: Identifiable, Codable, Equatable, Sendable {
    public static let currentSchemaVersion = 1

    public var schemaVersion: Int
    public let id: String
    public var name: String
    public var version: String
    public var capabilities: [String]
    public var description: String?

    public init(
        schemaVersion: Int = PluginManifest.currentSchemaVersion,
        id: String,
        name: String,
        version: String,
        capabilities: [String],
        description: String? = nil
    ) {
        self.schemaVersion = schemaVersion
        self.id = id
        self.name = name
        self.version = version
        self.capabilities = capabilities
        self.description = description
    }

    public func validate() -> Result<Void, PluginValidationError> {
        guard (1...PluginManifest.currentSchemaVersion).contains(schemaVersion) else {
            return .failure(.unsupportedSchemaVersion(schemaVersion))
        }
        let trimmedID = id.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedID.isEmpty else {
            return .failure(.emptyID)
        }
        guard Self.isValidPluginID(trimmedID) else {
            return .failure(.invalidID(trimmedID))
        }
        let trimmedName = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedName.isEmpty else {
            return .failure(.emptyName)
        }
        let trimmedVersion = version.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedVersion.isEmpty else {
            return .failure(.emptyVersion)
        }
        for capability in capabilities {
            let trimmed = capability.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !trimmed.isEmpty else {
                return .failure(.emptyCapability)
            }
            guard Self.isValidCapability(trimmed) else {
                return .failure(.invalidCapability(trimmed))
            }
        }
        return .success(())
    }

    public static func isValidPluginID(_ id: String) -> Bool {
        guard !id.isEmpty, id == id.trimmingCharacters(in: .whitespacesAndNewlines) else {
            return false
        }
        guard !id.contains("/"), !id.contains("\\"), !id.contains("..") else {
            return false
        }
        let allowed = CharacterSet(charactersIn: "abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789._-")
        return id.unicodeScalars.allSatisfy { allowed.contains($0) }
    }

    public static func isValidCapability(_ capability: String) -> Bool {
        guard !capability.isEmpty else { return false }
        guard capability == capability.trimmingCharacters(in: .whitespacesAndNewlines) else {
            return false
        }
        let allowed = CharacterSet(charactersIn: "abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789._-")
        return capability.unicodeScalars.allSatisfy { allowed.contains($0) }
    }
}
