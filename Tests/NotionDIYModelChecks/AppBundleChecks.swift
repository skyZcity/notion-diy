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
}
