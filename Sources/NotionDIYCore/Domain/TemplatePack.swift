import Foundation

public enum TemplatePackError: Error, Equatable, Sendable {
    case unsupportedSchemaVersion(Int)
    case emptyName
    case emptyTemplates
    case invalidTemplate(UUID, String)
    case readFailed(String)
    case writeFailed(String)
}

/// Portable multi-template file (`.notdiytpl`).
public struct TemplatePackDocument: Codable, Equatable, Sendable {
    public static let currentSchemaVersion = 1
    public static let fileExtension = "notdiytpl"

    public var schemaVersion: Int
    public var name: String
    public var exportedAt: Date
    public var templates: [TemplateDocument]

    public init(
        schemaVersion: Int = TemplatePackDocument.currentSchemaVersion,
        name: String,
        exportedAt: Date = Date(),
        templates: [TemplateDocument]
    ) {
        self.schemaVersion = schemaVersion
        self.name = name
        self.exportedAt = exportedAt
        self.templates = templates
    }

    public func validate() -> Result<Void, TemplatePackError> {
        guard (1...Self.currentSchemaVersion).contains(schemaVersion) else {
            return .failure(.unsupportedSchemaVersion(schemaVersion))
        }
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else {
            return .failure(.emptyName)
        }
        guard !templates.isEmpty else {
            return .failure(.emptyTemplates)
        }
        for template in templates {
            switch template.validate() {
            case .success:
                continue
            case .failure(let error):
                return .failure(.invalidTemplate(template.id, String(describing: error)))
            }
        }
        return .success(())
    }
}

public enum TemplatePackIO {
    public static func makePack(
        name: String,
        templates: [TemplateDocument],
        exportedAt: Date = Date()
    ) -> Result<TemplatePackDocument, TemplatePackError> {
        let pack = TemplatePackDocument(name: name, exportedAt: exportedAt, templates: templates)
        switch pack.validate() {
        case .success:
            return .success(pack)
        case .failure(let error):
            return .failure(error)
        }
    }

    public static func write(_ pack: TemplatePackDocument, to url: URL) throws {
        switch pack.validate() {
        case .success:
            break
        case .failure(let error):
            throw error
        }
        do {
            let data = try JSONEncoder.projectEncoder.encode(pack)
            try AtomicFileWriter.write(data, to: url)
        } catch let error as TemplatePackError {
            throw error
        } catch let error as ProjectPackageError {
            throw TemplatePackError.writeFailed(String(describing: error))
        } catch {
            throw TemplatePackError.writeFailed(String(describing: error))
        }
    }

    public static func read(from url: URL) throws -> TemplatePackDocument {
        do {
            let data = try Data(contentsOf: url)
            var pack = try JSONDecoder.projectDecoder.decode(TemplatePackDocument.self, from: data)
            if pack.schemaVersion < TemplatePackDocument.currentSchemaVersion {
                pack.schemaVersion = TemplatePackDocument.currentSchemaVersion
            }
            switch pack.validate() {
            case .success:
                return pack
            case .failure(let error):
                throw error
            }
        } catch let error as TemplatePackError {
            throw error
        } catch {
            throw TemplatePackError.readFailed(String(describing: error))
        }
    }

    /// Copies templates with fresh IDs so imports never collide with existing project templates.
    public static func templatesPreparedForImport(
        from pack: TemplatePackDocument,
        now: Date = Date()
    ) -> [TemplateDocument] {
        pack.templates.map { source in
            TemplateDocument(
                schemaVersion: TemplateDocument.currentSchemaVersion,
                id: UUID(),
                name: source.name,
                kind: source.kind,
                blocks: source.blocks,
                database: source.database,
                createdAt: now,
                updatedAt: now
            )
        }
    }
}
