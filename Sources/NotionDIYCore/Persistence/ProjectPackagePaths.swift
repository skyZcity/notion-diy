import Foundation

public enum ProjectPackagePaths {
    public static let manifestFileName = "project.json"
    public static let pagesDirectoryName = "pages"
    public static let trashDirectoryName = "trash"
    public static let assetsDirectoryName = "assets"
    public static let designsDirectoryName = "designs"
    public static let htmlDesignsDirectoryName = "designs-html"
    public static let databasesDirectoryName = "databases"
    public static let templatesDirectoryName = "templates"
    public static let pluginsDirectoryName = "plugins"
    public static let componentsDirectoryName = "components"

    public static func manifestURL(in packageURL: URL) -> URL {
        packageURL.appendingPathComponent(manifestFileName, isDirectory: false)
    }

    public static func pageURL(pageID: UUID, in packageURL: URL, isTrashed: Bool) -> URL {
        let directoryName = isTrashed ? trashDirectoryName : pagesDirectoryName
        return packageURL
            .appendingPathComponent(directoryName, isDirectory: true)
            .appendingPathComponent("\(pageID.uuidString.lowercased()).json", isDirectory: false)
    }

    public static func designURL(designID: UUID, in packageURL: URL) -> URL {
        packageURL
            .appendingPathComponent(designsDirectoryName, isDirectory: true)
            .appendingPathComponent("\(designID.uuidString.lowercased()).json", isDirectory: false)
    }

    public static func htmlDesignURL(designID: UUID, in packageURL: URL) -> URL {
        packageURL
            .appendingPathComponent(htmlDesignsDirectoryName, isDirectory: true)
            .appendingPathComponent("\(designID.uuidString.lowercased()).json", isDirectory: false)
    }

    public static func databaseURL(databaseID: UUID, in packageURL: URL) -> URL {
        packageURL
            .appendingPathComponent(databasesDirectoryName, isDirectory: true)
            .appendingPathComponent("\(databaseID.uuidString.lowercased()).json", isDirectory: false)
    }

    public static func templateURL(templateID: UUID, in packageURL: URL) -> URL {
        packageURL
            .appendingPathComponent(templatesDirectoryName, isDirectory: true)
            .appendingPathComponent("\(templateID.uuidString.lowercased()).json", isDirectory: false)
    }

    public static func pluginURL(pluginID: String, in packageURL: URL) -> URL {
        packageURL
            .appendingPathComponent(pluginsDirectoryName, isDirectory: true)
            .appendingPathComponent("\(pluginID).json", isDirectory: false)
    }

    public static func componentURL(componentID: UUID, in packageURL: URL) -> URL {
        packageURL
            .appendingPathComponent(componentsDirectoryName, isDirectory: true)
            .appendingPathComponent("\(componentID.uuidString.lowercased()).json", isDirectory: false)
    }
}
