import Foundation
import NotionDIYCore

func runPluginChecks() throws {
    try checkPluginManifestEncodeDecode()
    try checkPluginManifestRejectsInvalid()
    try checkPluginPersistenceRoundTrip()
    try checkPluginLoadRejectsInvalidFile()
}

private func checkPluginManifestEncodeDecode() throws {
    let manifest = PluginManifest(
        id: "export.html",
        name: "HTML Export",
        version: "1.0.0",
        capabilities: ["export.html"],
        description: "Declares HTML export capability"
    )
    precondition(manifest.validate().succeeded)

    let data = try JSONEncoder.projectEncoder.encode(manifest)
    let decoded = try JSONDecoder.projectDecoder.decode(PluginManifest.self, from: data)
    precondition(decoded == manifest, "plugin manifest round-trip via JSON")
}

private func checkPluginManifestRejectsInvalid() throws {
    let emptyID = PluginManifest(id: "", name: "X", version: "1", capabilities: ["export.html"])
    precondition(emptyID.validate().failed)

    let badID = PluginManifest(id: "../evil", name: "X", version: "1", capabilities: ["export.html"])
    precondition(badID.validate().failed)

    let emptyName = PluginManifest(id: "ok", name: "  ", version: "1", capabilities: ["export.html"])
    precondition(emptyName.validate().failed)

    let emptyVersion = PluginManifest(id: "ok", name: "OK", version: "", capabilities: ["export.html"])
    precondition(emptyVersion.validate().failed)

    let emptyCapability = PluginManifest(id: "ok", name: "OK", version: "1", capabilities: [""])
    precondition(emptyCapability.validate().failed)

    let badCapability = PluginManifest(id: "ok", name: "OK", version: "1", capabilities: ["bad cap"])
    precondition(badCapability.validate().failed)
}

private func checkPluginPersistenceRoundTrip() throws {
    let root = FileManager.default.temporaryDirectory
        .appendingPathComponent("notiondiy-plugin-check-\(UUID().uuidString)", isDirectory: true)
    let packageURL = root.appendingPathComponent("Demo.notdiy", isDirectory: true)
    defer { try? FileManager.default.removeItem(at: root) }

    let homePageID = UUID(uuidString: "00000000-0000-0000-0000-000000000001")!
    var state = try ProjectPackageWriter.createDefaultProject(
        at: packageURL,
        title: "Plugin Demo",
        now: Date(timeIntervalSince1970: 1_700_000_100),
        id: UUID(uuidString: "00000000-0000-0000-0000-000000000200")!,
        homePageID: homePageID
    )

    let plugin = PluginManifest(
        id: "generator.react",
        name: "React Generator",
        version: "0.1.0",
        capabilities: ["generator.react"],
        description: "Read-only capability declaration"
    )
    precondition(plugin.validate().succeeded)
    state.pluginManifests[plugin.id] = plugin

    try ProjectPackageWriter.save(
        dirtyManifest: false,
        dirtyPageIDs: [],
        dirtyDesignIDs: [],
        dirtyDatabaseIDs: [],
        dirtyTemplateIDs: [],
        dirtyPluginIDs: [plugin.id],
        from: state,
        packageURL: packageURL
    )

    let pluginsDir = packageURL.appendingPathComponent(
        ProjectPackagePaths.pluginsDirectoryName,
        isDirectory: true
    )
    precondition(
        FileManager.default.fileExists(atPath: pluginsDir.path),
        "plugins/ directory should exist"
    )
    let pluginFile = ProjectPackagePaths.pluginURL(pluginID: plugin.id, in: packageURL)
    precondition(FileManager.default.fileExists(atPath: pluginFile.path), "plugin file should exist")

    let reloaded = try ProjectPackageReader.load(from: packageURL)
    guard let loaded = reloaded.pluginManifests[plugin.id] else {
        throw CheckFailure(description: "reloaded plugin missing")
    }
    precondition(loaded.name == "React Generator")
    precondition(loaded.capabilities == ["generator.react"])
    precondition(reloaded.pluginIssues.isEmpty)
}

private func checkPluginLoadRejectsInvalidFile() throws {
    let root = FileManager.default.temporaryDirectory
        .appendingPathComponent("notiondiy-plugin-bad-\(UUID().uuidString)", isDirectory: true)
    let packageURL = root.appendingPathComponent("Demo.notdiy", isDirectory: true)
    defer { try? FileManager.default.removeItem(at: root) }

    let homePageID = UUID(uuidString: "00000000-0000-0000-0000-000000000001")!
    _ = try ProjectPackageWriter.createDefaultProject(
        at: packageURL,
        title: "Plugin Bad",
        now: Date(timeIntervalSince1970: 1_700_000_100),
        id: UUID(uuidString: "00000000-0000-0000-0000-000000000200")!,
        homePageID: homePageID
    )

    let pluginsDir = packageURL.appendingPathComponent(
        ProjectPackagePaths.pluginsDirectoryName,
        isDirectory: true
    )
    try FileManager.default.createDirectory(at: pluginsDir, withIntermediateDirectories: true)

    let badManifest = """
    {"schemaVersion":1,"id":"bad.plugin","name":"","version":"1","capabilities":["export.html"]}
    """
    let badURL = pluginsDir.appendingPathComponent("bad.plugin.json")
    try badManifest.write(to: badURL, atomically: true, encoding: .utf8)

    let mismatchManifest = """
    {"schemaVersion":1,"id":"other.id","name":"Mismatch","version":"1","capabilities":["export.html"]}
    """
    let mismatchURL = pluginsDir.appendingPathComponent("mismatch.json")
    try mismatchManifest.write(to: mismatchURL, atomically: true, encoding: .utf8)

    let reloaded = try ProjectPackageReader.load(from: packageURL)
    precondition(reloaded.pluginManifests.isEmpty, "invalid plugins should not load")
    precondition(reloaded.pluginIssues["bad.plugin"] != nil, "empty name should record issue")
    precondition(reloaded.pluginIssues["other.id"] != nil, "id mismatch should record issue")
}

private extension Result where Failure == PluginValidationError {
    var succeeded: Bool {
        if case .success = self { return true }
        return false
    }

    var failed: Bool { !succeeded }
}
