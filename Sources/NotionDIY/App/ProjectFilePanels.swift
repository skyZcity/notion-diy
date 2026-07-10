import AppKit
import NotionDIYCore
import UniformTypeIdentifiers

enum ProjectFilePanels {
    private static let packageExtension = "notdiy"

    private static var packageContentType: UTType {
        UTType(filenameExtension: packageExtension) ?? .directory
    }

    /// Presents a save panel for a new `.notdiy` package path. Returns `nil` if cancelled
    /// or if the chosen path already exists.
    @MainActor
    static func pickCreateLocation(defaultName: String = "未命名项目") -> URL? {
        let panel = NSSavePanel()
        panel.title = "新建项目"
        panel.message = "选择新项目包的保存位置"
        panel.prompt = "创建"
        panel.nameFieldLabel = "项目名称："
        panel.canCreateDirectories = true
        panel.isExtensionHidden = false
        panel.allowsOtherFileTypes = false
        panel.allowedContentTypes = [packageContentType]
        panel.nameFieldStringValue = "\(defaultName).\(packageExtension)"

        guard panel.runModal() == .OK, let chosen = panel.url else {
            return nil
        }

        let packageURL = normalizedPackageURL(from: chosen)
        guard !FileManager.default.fileExists(atPath: packageURL.path) else {
            return nil
        }
        return packageURL
    }

    /// Presents an open panel for an existing `.notdiy` package. Returns `nil` if cancelled
    /// or if the selection is not a valid project package.
    @MainActor
    static func pickOpenPackage() -> URL? {
        let panel = NSOpenPanel()
        panel.title = "打开项目"
        panel.message = "选择一个 .notdiy 项目包"
        panel.prompt = "打开"
        panel.canChooseFiles = true
        panel.canChooseDirectories = true
        panel.allowsMultipleSelection = false
        panel.treatsFilePackagesAsDirectories = true
        panel.allowedContentTypes = [packageContentType]

        guard panel.runModal() == .OK, let chosen = panel.url else {
            return nil
        }

        let packageURL = normalizedPackageURL(from: chosen)
        guard ProjectPackageValidator.isValidPackage(at: packageURL) else {
            return nil
        }
        return packageURL
    }

    private static func normalizedPackageURL(from url: URL) -> URL {
        if url.pathExtension.lowercased() == packageExtension {
            return url
        }
        return url.appendingPathExtension(packageExtension)
    }
}
