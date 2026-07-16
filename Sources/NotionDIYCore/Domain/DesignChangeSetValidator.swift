import Foundation

public enum DesignChangeSetValidationError: Error, Equatable, Sendable {
    case pageMismatch
    case documentPageMismatch
    case invalidDocument(DesignValidationError)
}

public enum DesignChangeSetValidator {
    public static func validate(
        _ changeSet: DesignChangeSet,
        selectedPageID: UUID
    ) -> Result<Void, DesignChangeSetValidationError> {
        guard changeSet.pageID == selectedPageID else {
            return .failure(.pageMismatch)
        }
        guard changeSet.document.pageID == changeSet.pageID else {
            return .failure(.documentPageMismatch)
        }
        switch changeSet.document.validate() {
        case .success:
            return .success(())
        case .failure(let error):
            return .failure(.invalidDocument(error))
        }
    }
}
