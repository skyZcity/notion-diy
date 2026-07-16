import Foundation

public enum DesignChangeSetDecoding {
    public static func decode(fromArgumentsJSON json: String) throws -> DesignChangeSet {
        guard let data = json.data(using: .utf8) else {
            throw AIProviderError.decoding
        }
        do {
            return try JSONDecoder().decode(DesignChangeSet.self, from: data)
        } catch {
            throw AIProviderError.decoding
        }
    }
}
