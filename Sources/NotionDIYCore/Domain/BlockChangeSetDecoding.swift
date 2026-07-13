import Foundation

public enum BlockChangeSetDecoding {
    public static func decode(fromArgumentsJSON json: String) throws -> BlockChangeSet {
        guard let data = json.data(using: .utf8) else {
            throw AIProviderError.decoding
        }
        do {
            return try JSONDecoder().decode(BlockChangeSet.self, from: data)
        } catch {
            throw AIProviderError.decoding
        }
    }
}
