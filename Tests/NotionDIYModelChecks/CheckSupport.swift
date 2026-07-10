import Foundation

struct CheckFailure: Error, CustomStringConvertible {
    let description: String
}

func check(
    _ condition: @autoclosure () -> Bool,
    _ message: String
) throws {
    guard condition() else {
        throw CheckFailure(description: message)
    }
}

func fixedUUID(_ value: String) -> UUID {
    guard let uuid = UUID(uuidString: value) else {
        preconditionFailure("Invalid fixed UUID: \(value)")
    }
    return uuid
}
