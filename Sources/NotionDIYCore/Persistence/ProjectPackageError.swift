import Foundation

public enum ProjectPackageError: Error, Equatable, Sendable {
    case invalidPackage(String)
    case manifestMissing
    case decodingFailed(String)
    case schemaUnsupported(found: Int, supported: Int)
    case pageMissing(UUID)
    case pageIDMismatch(expected: UUID, found: UUID)
    case writeFailed(String)
    case validationFailed(String)
}
