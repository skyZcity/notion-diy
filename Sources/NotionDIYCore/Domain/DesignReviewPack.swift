import Foundation

public enum DesignReviewExportError: Error, Equatable, Sendable {
    case outputExists
    case encodingFailed
    case writeFailed
}

/// One page entry in `review.json`.
public struct DesignReviewPackPage: Codable, Equatable, Sendable {
    public var pageID: UUID
    public var name: String
    public var fileName: String

    public init(pageID: UUID, name: String, fileName: String) {
        self.pageID = pageID
        self.name = name
        self.fileName = fileName
    }
}

/// Metadata for an offline `.notdiyreview` package (`review.json`).
public struct DesignReviewPackDocument: Codable, Equatable, Sendable {
    public static let currentSchemaVersion = 1
    public static let packageExtension = "notdiyreview"
    public static let metadataFileName = "review.json"

    public var schemaVersion: Int
    public var title: String
    public var exportedAt: Date
    public var device: DesignPreviewDevice
    public var startPageID: UUID
    public var pages: [DesignReviewPackPage]

    public init(
        schemaVersion: Int = DesignReviewPackDocument.currentSchemaVersion,
        title: String,
        exportedAt: Date,
        device: DesignPreviewDevice,
        startPageID: UUID,
        pages: [DesignReviewPackPage]
    ) {
        self.schemaVersion = schemaVersion
        self.title = title
        self.exportedAt = exportedAt
        self.device = device
        self.startPageID = startPageID
        self.pages = pages
    }
}

public enum DesignReviewExporter {
    public static func export(
        title: String,
        startPageID: UUID,
        pages: [DesignHTMLExportPage],
        device: DesignPreviewDevice,
        toPackageDirectory packageDirectory: URL,
        rendererJavaScript: String,
        exportedAt: Date = Date(),
        library: [DesignComponent] = []
    ) throws {
        if FileManager.default.fileExists(atPath: packageDirectory.path) {
            throw DesignReviewExportError.outputExists
        }

        do {
            try FileManager.default.createDirectory(
                at: packageDirectory,
                withIntermediateDirectories: true
            )
        } catch {
            throw DesignReviewExportError.writeFailed
        }

        do {
            try DesignHTMLExporter.exportSite(
                startPageID: startPageID,
                pages: pages,
                device: device,
                toDirectory: packageDirectory,
                rendererJavaScript: rendererJavaScript,
                library: library
            )
        } catch let error as DesignHTMLExportError {
            try? FileManager.default.removeItem(at: packageDirectory)
            switch error {
            case .outputExists:
                throw DesignReviewExportError.outputExists
            case .encodingFailed:
                throw DesignReviewExportError.encodingFailed
            case .directoryMissing, .writeFailed:
                throw DesignReviewExportError.writeFailed
            }
        } catch {
            try? FileManager.default.removeItem(at: packageDirectory)
            throw DesignReviewExportError.writeFailed
        }

        let metadata = DesignReviewPackDocument(
            title: title,
            exportedAt: exportedAt,
            device: device,
            startPageID: startPageID,
            pages: pages.map { page in
                DesignReviewPackPage(
                    pageID: page.pageID,
                    name: page.document.name,
                    fileName: pageFileName(pageID: page.pageID, startPageID: startPageID)
                )
            }
        )

        let metadataURL = packageDirectory.appendingPathComponent(DesignReviewPackDocument.metadataFileName)
        do {
            let data = try JSONEncoder.projectEncoder.encode(metadata)
            try AtomicFileWriter.write(data, to: metadataURL)
        } catch {
            try? FileManager.default.removeItem(at: packageDirectory)
            throw DesignReviewExportError.writeFailed
        }
    }

    public static func readMetadata(from packageDirectory: URL) throws -> DesignReviewPackDocument {
        let metadataURL = packageDirectory.appendingPathComponent(DesignReviewPackDocument.metadataFileName)
        let data = try Data(contentsOf: metadataURL)
        return try JSONDecoder.projectDecoder.decode(DesignReviewPackDocument.self, from: data)
    }

    private static func pageFileName(pageID: UUID, startPageID: UUID) -> String {
        pageID == startPageID ? "index.html" : "page-\(pageID.uuidString).html"
    }
}
