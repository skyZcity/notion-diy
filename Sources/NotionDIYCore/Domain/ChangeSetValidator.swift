import Foundation

public enum ChangeSetValidator {
    public static func validate(
        _ changeSet: BlockChangeSet,
        selectedPageID: UUID,
        document: PageDocument
    ) -> Result<Void, ChangeSetValidationError> {
        guard !changeSet.operations.isEmpty else {
            return .failure(.emptyOperations)
        }

        guard changeSet.pageID == selectedPageID else {
            return .failure(.pageMismatch)
        }

        let knownBlockIDs = Set(document.flattenedBlocks.map(\.id))

        for operation in changeSet.operations {
            switch operation {
            case .insertParagraph(let afterBlockID, let plain):
                if let afterBlockID, !knownBlockIDs.contains(afterBlockID) {
                    return .failure(.unknownBlockID(afterBlockID))
                }
                if plain.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                    return .failure(.emptyPlain)
                }
            case .insertHeading(let level, let afterBlockID, let plain):
                guard (1...3).contains(level) else {
                    return .failure(.unsupportedHeadingLevel(level))
                }
                if let afterBlockID, !knownBlockIDs.contains(afterBlockID) {
                    return .failure(.unknownBlockID(afterBlockID))
                }
                if plain.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                    return .failure(.emptyPlain)
                }
            case .updateBlockPlain(let blockID, let plain):
                if !knownBlockIDs.contains(blockID) {
                    return .failure(.unknownBlockID(blockID))
                }
                if plain.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                    return .failure(.emptyPlain)
                }
            }
        }

        return .success(())
    }
}
