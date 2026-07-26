import Foundation

public enum BlockChangeSetDecoding {
    public static func decode(fromArgumentsJSON json: String) throws -> BlockChangeSet {
        guard let object = AIToolArgumentsJSONRepair.parse(json)?.object else {
            throw AIProviderError.decoding
        }
        guard let data = try? JSONSerialization.data(withJSONObject: object) else {
            throw AIProviderError.decoding
        }
        do {
            return try JSONDecoder().decode(BlockChangeSet.self, from: data)
        } catch {
            throw AIProviderError.decoding
        }
    }
}
