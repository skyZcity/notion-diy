import Foundation
import NotionDIYCore

func runAppBundleChecks() throws {
    try checkAppBundleInfoPlistTemplate()
}

func checkAppBundleInfoPlistTemplate() throws {
    let plistURL = URL(fileURLWithPath: FileManager.default.currentDirectoryPath)
        .appendingPathComponent("Support/AppBundle/Info.plist")
    try check(
        FileManager.default.fileExists(atPath: plistURL.path),
        "Support/AppBundle/Info.plist should exist"
    )

    let data = try Data(contentsOf: plistURL)
    let object = try PropertyListSerialization.propertyList(from: data, options: [], format: nil)
    guard let plist = object as? [String: Any] else {
        throw CheckFailure(description: "Info.plist should decode as a dictionary")
    }

    try check(plist["CFBundleIdentifier"] as? String == "city.skyz.NotionDIY", "bundle id")
    try check(plist["CFBundleExecutable"] as? String == "NotionDIY", "executable name")
    try check(plist["CFBundlePackageType"] as? String == "APPL", "package type APPL")
    try check(plist["LSMinimumSystemVersion"] as? String == "15.0", "minimum system 15.0")
    try check(plist["CFBundleShortVersionString"] as? String == "0.1.0", "short version")

    let exported = plist["UTExportedTypeDeclarations"] as? [[String: Any]]
    try check(exported?.count == 1, "should export one UTI")
    try check(
        exported?.first?["UTTypeIdentifier"] as? String == "city.skyz.notiondiy.project",
        "project UTI id"
    )
    let tags = exported?.first?["UTTypeTagSpecification"] as? [String: Any]
    let extensions = tags?["public.filename-extension"] as? [String]
    try check(extensions == ["notdiy"], "filename extension notdiy")

    let documentTypes = plist["CFBundleDocumentTypes"] as? [[String: Any]]
    try check(documentTypes?.count == 1, "should declare one document type")
    try check(documentTypes?.first?["LSTypeIsPackage"] as? Bool == true, "document is package")
    let contentTypes = documentTypes?.first?["LSItemContentTypes"] as? [String]
    try check(
        contentTypes == ["city.skyz.notiondiy.project"],
        "document content type matches UTI"
    )
    try check(plist["CFBundleIconFile"] as? String == "AppIcon", "app icon file key")

    let iconURL = URL(fileURLWithPath: FileManager.default.currentDirectoryPath)
        .appendingPathComponent("Support/AppBundle/AppIcon.icns")
    try check(FileManager.default.fileExists(atPath: iconURL.path), "AppIcon.icns should exist")
}
