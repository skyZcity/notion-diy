import Foundation
import NotionDIYCore

func runPersistenceChecks() throws {
    try checkAtomicWriterReplacesTargetContentOnSuccess()
    try checkAtomicWriterPreservesExistingFileOnFailure()
    try checkAtomicWriterSucceedsWithSpacedDirectory()
    try checkProjectPackagePaths()
}

func checkAtomicWriterReplacesTargetContentOnSuccess() throws {
    let directory = try makeTemporaryCheckDirectory(named: "atomic-success")
    defer { try? FileManager.default.removeItem(at: directory) }

    let target = directory.appendingPathComponent("project.json")
    try Data("{\"schemaVersion\":1}".utf8).write(to: target)

    let replacement = Data("{\"schemaVersion\":2,\"title\":\"updated\"}".utf8)
    try AtomicFileWriter.write(replacement, to: target)

    let written = try Data(contentsOf: target)
    try check(written == replacement, "Atomic writer success path must replace target with new data")
    let leftoverTemps = try temporaryFiles(in: directory)
    try check(leftoverTemps.isEmpty, "Atomic writer success path must leave no temporary files")
}

func checkAtomicWriterPreservesExistingFileOnFailure() throws {
    let directory = try makeTemporaryCheckDirectory(named: "atomic-failure")
    defer { try? FileManager.default.removeItem(at: directory) }

    let target = directory.appendingPathComponent("project.json")
    let original = Data("{\"schemaVersion\":1}".utf8)
    try original.write(to: target)

    do {
        try AtomicFileWriter.write(Data("not-json".utf8), to: target, simulateFailureAfterWrite: true)
        throw CheckFailure(description: "Expected simulated failure")
    } catch AtomicFileWriter.Error.simulatedFailure {
        let preserved = try Data(contentsOf: target)
        try check(preserved == original, "Atomic writer must preserve old file on failure")
        let leftoverTemps = try temporaryFiles(in: directory)
        try check(leftoverTemps.isEmpty, "Atomic writer failure path must leave no temporary files")
    }
}

func checkAtomicWriterSucceedsWithSpacedDirectory() throws {
    let parent = try makeTemporaryCheckDirectory(named: "atomic-spaced-parent")
    defer { try? FileManager.default.removeItem(at: parent) }

    let directory = parent.appendingPathComponent("project package dir", isDirectory: true)
    try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)

    let target = directory.appendingPathComponent("project.json")
    try Data("old".utf8).write(to: target)

    let replacement = Data("new-with-spaces".utf8)
    try AtomicFileWriter.write(replacement, to: target)

    let written = try Data(contentsOf: target)
    try check(written == replacement, "Atomic writer must succeed when directory path contains spaces")
    let leftoverTemps = try temporaryFiles(in: directory)
    try check(leftoverTemps.isEmpty, "Spaced-path write must leave no temporary files")
}

func checkProjectPackagePaths() throws {
    let packageURL = URL(fileURLWithPath: "/tmp/Demo Project.notdiy", isDirectory: true)
    let pageID = fixedUUID("00000000-0000-4000-8000-00000000000A")

    try check(
        ProjectPackagePaths.manifestFileName == "project.json",
        "Manifest file name must be project.json"
    )
    try check(
        ProjectPackagePaths.pagesDirectoryName == "pages",
        "Pages directory name must be pages"
    )
    try check(
        ProjectPackagePaths.trashDirectoryName == "trash",
        "Trash directory name must be trash"
    )
    try check(
        ProjectPackagePaths.assetsDirectoryName == "assets",
        "Assets directory name must be assets"
    )
    try check(
        ProjectPackagePaths.manifestURL(in: packageURL).lastPathComponent == "project.json",
        "manifestURL must append project.json"
    )
    try check(
        ProjectPackagePaths.pageURL(pageID: pageID, in: packageURL, isTrashed: false).path
            .hasSuffix("/pages/\(pageID.uuidString.lowercased()).json"),
        "Active pageURL must live under pages/ with lowercase UUID"
    )
    try check(
        ProjectPackagePaths.pageURL(pageID: pageID, in: packageURL, isTrashed: true).path
            .hasSuffix("/trash/\(pageID.uuidString.lowercased()).json"),
        "Trashed pageURL must live under trash/ with lowercase UUID"
    )
}

private func makeTemporaryCheckDirectory(named prefix: String) throws -> URL {
    let directory = FileManager.default.temporaryDirectory
        .appendingPathComponent("notion-diy-\(prefix)-\(UUID().uuidString)", isDirectory: true)
    try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
    return directory
}

private func temporaryFiles(in directory: URL) throws -> [URL] {
    try FileManager.default.contentsOfDirectory(
        at: directory,
        includingPropertiesForKeys: nil,
        options: []
    )
    .filter { $0.lastPathComponent.hasSuffix(".tmp") }
}
