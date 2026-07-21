import AppKit
import NotionDIYCore
import UniformTypeIdentifiers

enum ProjectFilePanels {
    private static let packageExtension = ProjectPackageUTTypes.projectExtension

    enum SelectionError: Error, Equatable {
        case cancelled
        case pathExists
        case invalidPackage
    }

    /// Presents a save panel for a new `.notdiy` package path.
    @MainActor
    static func pickCreateLocation(
        defaultName: String = L10n.tr("panel.create.defaultName")
    ) -> Result<URL, SelectionError> {
        let panel = NSSavePanel()
        panel.title = L10n.tr("panel.create.title")
        panel.message = L10n.tr("panel.create.message")
        panel.prompt = L10n.tr("panel.create.prompt")
        panel.nameFieldLabel = L10n.tr("panel.create.nameLabel")
        panel.canCreateDirectories = true
        panel.isExtensionHidden = false
        panel.allowsOtherFileTypes = true
        // Avoid unregistered dynamic UTType filters that break confirmation on SwiftPM apps.
        panel.allowedContentTypes = []
        panel.nameFieldStringValue = "\(defaultName).\(packageExtension)"

        guard panel.runModal() == .OK, let chosen = panel.url else {
            return .failure(.cancelled)
        }

        let packageURL = normalizedPackageURL(from: chosen)
        if FileManager.default.fileExists(atPath: packageURL.path) {
            // Save panel may leave an empty placeholder; remove only empty shells.
            if isRemovablePlaceholder(at: packageURL) {
                try? FileManager.default.removeItem(at: packageURL)
            } else {
                return .failure(.pathExists)
            }
        }
        return .success(packageURL)
    }

    /// Presents an open panel for an existing `.notdiy` package.
    @MainActor
    static func pickOpenPackage() -> Result<URL, SelectionError> {
        let panel = NSOpenPanel()
        panel.title = L10n.tr("panel.open.title")
        panel.message = L10n.tr("panel.open.message")
        panel.prompt = L10n.tr("panel.open.prompt")
        panel.canChooseFiles = true
        panel.canChooseDirectories = true
        panel.allowsMultipleSelection = false
        panel.treatsFilePackagesAsDirectories = true
        panel.allowedContentTypes = []
        panel.allowsOtherFileTypes = true

        guard panel.runModal() == .OK, let chosen = panel.url else {
            return .failure(.cancelled)
        }

        let packageURL = normalizedPackageURL(from: chosen)
        guard ProjectPackageValidator.isValidPackage(at: packageURL) else {
            return .failure(.invalidPackage)
        }
        return .success(packageURL)
    }

    /// Presents an open panel for choosing an export destination directory.
    @MainActor
    static func pickExportDirectory() -> Result<URL, SelectionError> {
        let panel = NSOpenPanel()
        panel.title = L10n.tr("panel.export.title")
        panel.message = L10n.tr("panel.export.message")
        panel.prompt = L10n.tr("panel.export.prompt")
        panel.canChooseFiles = false
        panel.canChooseDirectories = true
        panel.canCreateDirectories = true
        panel.allowsMultipleSelection = false

        guard panel.runModal() == .OK, let chosen = panel.url else {
            return .failure(.cancelled)
        }
        return .success(chosen)
    }

    /// Save panel for a `.notdiyreview` design review pack directory.
    @MainActor
    static func pickReviewPackExportLocation(
        defaultName: String = "design-review"
    ) -> Result<URL, SelectionError> {
        let panel = NSSavePanel()
        panel.title = L10n.tr("panel.reviewExport.title")
        panel.message = L10n.tr("panel.reviewExport.message")
        panel.prompt = L10n.tr("panel.reviewExport.prompt")
        panel.nameFieldLabel = L10n.tr("panel.reviewExport.nameLabel")
        panel.canCreateDirectories = true
        panel.isExtensionHidden = false
        panel.allowsOtherFileTypes = true
        panel.allowedContentTypes = []
        panel.nameFieldStringValue = "\(defaultName).\(DesignReviewPackDocument.packageExtension)"

        guard panel.runModal() == .OK, let chosen = panel.url else {
            return .failure(.cancelled)
        }
        return .success(normalizedReviewPackURL(from: chosen))
    }

    @MainActor
    static func pickTemplatePackExportLocation(
        defaultName: String = "templates"
    ) -> Result<URL, SelectionError> {
        let panel = NSSavePanel()
        panel.title = "导出模板包"
        panel.message = "选择模板包保存位置。"
        panel.prompt = "导出"
        panel.nameFieldLabel = "名称："
        panel.canCreateDirectories = true
        panel.isExtensionHidden = false
        panel.allowsOtherFileTypes = true
        panel.allowedContentTypes = []
        panel.nameFieldStringValue = "\(defaultName).\(TemplatePackDocument.fileExtension)"

        guard panel.runModal() == .OK, let chosen = panel.url else {
            return .failure(.cancelled)
        }
        return .success(normalizedTemplatePackURL(from: chosen))
    }

    /// Save panel for generated source code (`.swift`, `.tsx`, etc.).
    @MainActor
    static func pickGeneratedSourceSaveLocation(
        defaultName: String,
        fileExtension: String
    ) -> Result<URL, SelectionError> {
        let panel = NSSavePanel()
        panel.title = "导出生成代码"
        panel.message = "选择生成代码的保存位置。"
        panel.prompt = "保存"
        panel.nameFieldLabel = "名称："
        panel.canCreateDirectories = true
        panel.isExtensionHidden = false
        panel.allowsOtherFileTypes = true
        panel.allowedContentTypes = []
        panel.nameFieldStringValue = fileExtension.isEmpty
            ? defaultName
            : "\(defaultName).\(fileExtension)"

        guard panel.runModal() == .OK, let chosen = panel.url else {
            return .failure(.cancelled)
        }

        if fileExtension.isEmpty || chosen.pathExtension.lowercased() == fileExtension.lowercased() {
            return .success(chosen)
        }
        return .success(chosen.appendingPathExtension(fileExtension))
    }

    /// Open panel for an existing `.notdiytpl` template pack.
    @MainActor
    static func pickTemplatePackImport() -> Result<URL, SelectionError> {
        let panel = NSOpenPanel()
        panel.title = "导入模板包"
        panel.message = "选择要导入的 .notdiytpl 文件。"
        panel.prompt = "导入"
        panel.canChooseFiles = true
        panel.canChooseDirectories = false
        panel.allowsMultipleSelection = false
        panel.allowedContentTypes = []
        panel.allowsOtherFileTypes = true

        guard panel.runModal() == .OK, let chosen = panel.url else {
            return .failure(.cancelled)
        }
        return .success(chosen)
    }

    static func normalizedPackageURL(from url: URL) -> URL {
        if url.pathExtension.lowercased() == packageExtension {
            return url
        }
        return url.appendingPathExtension(packageExtension)
    }

    private static func normalizedReviewPackURL(from url: URL) -> URL {
        if url.pathExtension.lowercased() == DesignReviewPackDocument.packageExtension {
            return url
        }
        return url.appendingPathExtension(DesignReviewPackDocument.packageExtension)
    }

    private static func normalizedTemplatePackURL(from url: URL) -> URL {
        if url.pathExtension.lowercased() == TemplatePackDocument.fileExtension {
            return url
        }
        return url.appendingPathExtension(TemplatePackDocument.fileExtension)
    }

    private static func isRemovablePlaceholder(at url: URL) -> Bool {
        var isDirectory: ObjCBool = false
        guard FileManager.default.fileExists(atPath: url.path, isDirectory: &isDirectory) else {
            return false
        }

        if isDirectory.boolValue {
            let contents = (try? FileManager.default.contentsOfDirectory(
                at: url,
                includingPropertiesForKeys: nil
            )) ?? []
            return contents.isEmpty
        }

        let attributes = try? FileManager.default.attributesOfItem(atPath: url.path)
        let size = attributes?[.size] as? NSNumber
        return size?.intValue == 0
    }
}
