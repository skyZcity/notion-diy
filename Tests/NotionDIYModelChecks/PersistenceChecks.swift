import Foundation
import NotionDIYCore

func runPersistenceChecks() throws {
    try checkAtomicWriterPreservesExistingFileOnFailure()
}

func checkAtomicWriterPreservesExistingFileOnFailure() throws {
    let directory = FileManager.default.temporaryDirectory
        .appendingPathComponent("notion-diy-check-\(UUID().uuidString)", isDirectory: true)
    try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
    defer { try? FileManager.default.removeItem(at: directory) }

    let target = directory.appendingPathComponent("project.json")
    try Data("{\"schemaVersion\":1}".utf8).write(to: target)

    do {
        try AtomicFileWriter.write(Data("not-json".utf8), to: target, simulateFailureAfterWrite: true)
        precondition(false, "Expected simulated failure")
    } catch {
        let preserved = try String(contentsOf: target, encoding: .utf8)
        precondition(preserved == "{\"schemaVersion\":1}", "Atomic writer must preserve old file")
    }
}
