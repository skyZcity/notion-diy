import Foundation

public enum DesignChangeSetDecodeError: Error, Equatable, Sendable, LocalizedError {
    case invalidArgumentsUTF8
    case invalidJSONObject(String)
    case documentStillStringAfterRepair
    case decoding(String)
    case rejected(String)

    public var errorDescription: String? {
        switch self {
        case .invalidArgumentsUTF8:
            return "Tool arguments were not valid UTF-8 text."
        case .invalidJSONObject(let detail):
            return detail
        case .documentStillStringAfterRepair:
            return "The design document field was a string but could not be parsed as JSON."
        case .decoding(let detail):
            return detail
        case .rejected(let detail):
            return detail
        }
    }
}
