import Foundation

public enum TemplateCommands {
    public static func savePageAsTemplate(
        pageID: UUID,
        name: String,
        templateID: UUID = UUID(),
        now: Date = Date(),
        in state: inout ProjectState
    ) -> CommandResult {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else {
            return .failure(.emptyTitle)
        }
        guard state.manifest.pages.contains(where: { $0.id == pageID }) else {
            return .failure(.targetNotFound)
        }
        guard let pageDocument = state.pageDocuments[pageID] else {
            return .failure(.targetNotFound)
        }
        if state.templateDocuments[templateID] != nil {
            return .failure(.duplicateID)
        }

        let template = TemplateDocument(
            id: templateID,
            name: trimmed,
            kind: .page,
            blocks: pageDocument.blocks,
            database: nil,
            createdAt: now,
            updatedAt: now
        )
        switch template.validate() {
        case .success:
            break
        case .failure:
            return .failure(.emptyTitle)
        }
        state.templateDocuments[templateID] = template
        return .success(dirtyManifest: false)
    }

    public static func saveDatabaseAsTemplate(
        pageID: UUID,
        name: String,
        templateID: UUID = UUID(),
        now: Date = Date(),
        in state: inout ProjectState
    ) -> CommandResult {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else {
            return .failure(.emptyTitle)
        }
        guard let record = state.manifest.pages.first(where: { $0.id == pageID }),
              let databaseID = record.databaseID,
              var database = state.databaseDocuments[databaseID]
        else {
            return .failure(.targetNotFound)
        }
        if state.templateDocuments[templateID] != nil {
            return .failure(.duplicateID)
        }

        database.rows = []
        let template = TemplateDocument(
            id: templateID,
            name: trimmed,
            kind: .database,
            blocks: [],
            database: database,
            createdAt: now,
            updatedAt: now
        )
        switch template.validate() {
        case .success:
            break
        case .failure:
            return .failure(.emptyTitle)
        }
        state.templateDocuments[templateID] = template
        return .success(dirtyManifest: false)
    }

    public static func deleteTemplate(
        templateID: UUID,
        in state: inout ProjectState
    ) -> CommandResult {
        guard state.templateDocuments.removeValue(forKey: templateID) != nil else {
            return .failure(.targetNotFound)
        }
        return .success(dirtyManifest: false)
    }

    /// Creates a page or database page from a template. Caller must pass `dirtyDatabaseIDs` when kind is database.
    public static func createFromTemplate(
        templateID: UUID,
        parentID: UUID?,
        pageID: UUID = UUID(),
        databaseID: UUID = UUID(),
        now: Date = Date(),
        in state: inout ProjectState
    ) -> CommandResult {
        guard let template = state.templateDocuments[templateID] else {
            return .failure(.targetNotFound)
        }

        switch template.kind {
        case .page:
            let create = ProjectCommands.createPage(
                title: template.name,
                parentID: parentID,
                now: now,
                id: pageID,
                in: &state
            )
            guard create.succeeded else { return create }
            let blocks = TemplateMaterializer.remapBlocks(template.blocks, now: now)
            state.pageDocuments[pageID] = PageDocument(
                pageID: pageID,
                contentVersion: 1,
                blocks: blocks
            )
            return .success(dirtyManifest: true, dirtyPageIDs: [pageID])

        case .database:
            guard let snapshot = template.database else {
                return .failure(.targetNotFound)
            }
            let create = ProjectCommands.createDatabasePage(
                title: template.name,
                parentID: parentID,
                now: now,
                pageID: pageID,
                databaseID: databaseID,
                in: &state
            )
            guard create.succeeded else { return create }
            let remapped = TemplateMaterializer.remapDatabase(
                snapshot,
                id: databaseID,
                pageID: pageID,
                now: now
            )
            switch remapped.validate() {
            case .success:
                break
            case .failure:
                return .failure(.targetNotFound)
            }
            state.databaseDocuments[databaseID] = remapped
            return .success(dirtyManifest: true, dirtyPageIDs: [pageID])
        }
    }

    /// Imports templates that already have fresh IDs (see `TemplatePackIO.templatesPreparedForImport`).
    public static func importTemplates(
        _ templates: [TemplateDocument],
        in state: inout ProjectState
    ) -> CommandResult {
        guard !templates.isEmpty else {
            return .failure(.emptyTitle)
        }
        for template in templates {
            if state.templateDocuments[template.id] != nil {
                return .failure(.duplicateID)
            }
            switch template.validate() {
            case .success:
                break
            case .failure:
                return .failure(.emptyTitle)
            }
        }
        for template in templates {
            state.templateDocuments[template.id] = template
        }
        return .success(dirtyManifest: false)
    }
}
