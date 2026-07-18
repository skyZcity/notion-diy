import Foundation
import NotionDIYCore

@MainActor
func runAutosaveChecks() async throws {
    try await checkAutosaveDebouncesConsecutiveEdits()
    try await checkAutosaveFlushPersistsLatestState()
    try await checkAutosaveFlushReturnsFalseOnFailure()
    try await checkAutosaveFailureKeepsDirty()
    try await checkAutosaveReschedulesWhenDirtyDuringSave()
    try await checkSaveNowDoesNotOverlapConcurrentWrites()
    try await checkDirtyDuringSaveKeepsNonSavingStatusUntilNextWrite()
}

@MainActor
private func checkAutosaveDebouncesConsecutiveEdits() async throws {
    let harness = try AutosaveCheckHarness()
    defer { harness.cleanup() }

    let controller = ProjectAutosaveController(
        session: harness.session,
        debounceNanoseconds: 40_000_000
    )

    for title in ["A", "B", "C"] {
        let result = ProjectCommands.renamePage(
            id: harness.session.homePageID,
            newTitle: title,
            in: &harness.session.state
        )
        try check(result.succeeded, "Rename to \(title) must succeed")
        harness.session.markDirty(from: result)
        controller.scheduleSave()
    }

    try await waitUntil(timeoutNanoseconds: 500_000_000) {
        harness.session.saveStatus == .saved && !harness.session.isDirty
    }

    try check(
        harness.saver.saveCount == 1,
        "Debounced autosave must merge consecutive edits into one save, got \(harness.saver.saveCount)"
    )

    let loaded = try ProjectPackageReader.load(from: harness.session.packageURL)
    let home = try unwrap(
        loaded.manifest.pages.first(where: { $0.id == harness.session.homePageID }),
        "Home page must exist after debounce save"
    )
    try check(home.title == "C", "Debounced save must persist the latest page title")
}

@MainActor
private func checkAutosaveFlushPersistsLatestState() async throws {
    let harness = try AutosaveCheckHarness()
    defer { harness.cleanup() }

    let controller = ProjectAutosaveController(
        session: harness.session,
        debounceNanoseconds: 500_000_000
    )

    let result = ProjectCommands.renamePage(
        id: harness.session.homePageID,
        newTitle: "Flushed Title",
        in: &harness.session.state
    )
    try check(result.succeeded, "Rename before flush must succeed")
    harness.session.markDirty(from: result)
    controller.scheduleSave()

    let flushed = await controller.flush()

    try check(flushed, "Successful flush must return true")
    try check(!harness.session.isDirty, "Flush must clear dirty after successful save")
    try check(harness.session.saveStatus == .saved, "Flush must leave saveStatus as saved")
    try check(harness.saver.saveCount >= 1, "Flush must trigger at least one save")

    let loaded = try ProjectPackageReader.load(from: harness.session.packageURL)
    let home = try unwrap(
        loaded.manifest.pages.first(where: { $0.id == harness.session.homePageID }),
        "Home page must exist after flush"
    )
    try check(home.title == "Flushed Title", "Flush must persist the latest page title")
}

@MainActor
private func checkAutosaveFlushReturnsFalseOnFailure() async throws {
    let harness = try AutosaveCheckHarness(failingSaver: true)
    defer { harness.cleanup() }

    let controller = ProjectAutosaveController(
        session: harness.session,
        debounceNanoseconds: 500_000_000
    )

    let result = ProjectCommands.renamePage(
        id: harness.session.homePageID,
        newTitle: "Flush Fail",
        in: &harness.session.state
    )
    try check(result.succeeded, "Rename before failed flush must succeed")
    harness.session.markDirty(from: result)
    controller.scheduleSave()

    let flushed = await controller.flush()

    try check(!flushed, "Failed flush must return false so close/switch can be blocked")
    try check(harness.session.isDirty, "Failed flush must retain dirty state")
    if case .failed(let reason) = harness.session.saveStatus {
        try check(!reason.isEmpty, "Failed flush must expose a non-empty reason")
    } else {
        throw CheckFailure(description: "saveStatus must be .failed after flush failure")
    }
}

@MainActor
private func checkAutosaveFailureKeepsDirty() async throws {
    let harness = try AutosaveCheckHarness(failingSaver: true)
    defer { harness.cleanup() }

    let controller = ProjectAutosaveController(
        session: harness.session,
        debounceNanoseconds: 20_000_000
    )

    let result = ProjectCommands.renamePage(
        id: harness.session.homePageID,
        newTitle: "Will Fail",
        in: &harness.session.state
    )
    try check(result.succeeded, "Rename before failed save must succeed")
    harness.session.markDirty(from: result)
    controller.scheduleSave()

    try await waitUntil(timeoutNanoseconds: 500_000_000) {
        if case .failed = harness.session.saveStatus { return true }
        return false
    }

    try check(harness.session.isDirty, "Failed save must retain dirty state")
    try check(harness.session.dirtyManifest, "Failed save must retain dirtyManifest")
    if case .failed(let reason) = harness.session.saveStatus {
        try check(!reason.isEmpty, "Failed saveStatus must include a reason")
    } else {
        throw CheckFailure(description: "saveStatus must be .failed after writer error")
    }

    let loaded = try ProjectPackageReader.load(from: harness.session.packageURL)
    let home = try unwrap(
        loaded.manifest.pages.first(where: { $0.id == harness.session.homePageID }),
        "Home page must still load after failed save"
    )
    try check(home.title == "Home", "Failed save must not persist the dirty rename")
}

@MainActor
private func checkAutosaveReschedulesWhenDirtyDuringSave() async throws {
    let harness = try AutosaveCheckHarness(saveDelayNanoseconds: 80_000_000)
    defer { harness.cleanup() }

    let controller = ProjectAutosaveController(
        session: harness.session,
        debounceNanoseconds: 20_000_000
    )

    let first = ProjectCommands.renamePage(
        id: harness.session.homePageID,
        newTitle: "First",
        in: &harness.session.state
    )
    try check(first.succeeded, "First rename must succeed")
    harness.session.markDirty(from: first)
    controller.scheduleSave()

    try await waitUntil(timeoutNanoseconds: 500_000_000) {
        harness.session.saveStatus == .saving
    }

    let second = ProjectCommands.renamePage(
        id: harness.session.homePageID,
        newTitle: "Second",
        in: &harness.session.state
    )
    try check(second.succeeded, "Second rename during save must succeed")
    harness.session.markDirty(from: second)
    controller.scheduleSave()

    try await waitUntil(timeoutNanoseconds: 1_000_000_000) {
        harness.session.saveStatus == .saved && !harness.session.isDirty
    }

    try check(
        harness.saver.saveCount >= 2,
        "Dirty edits during an in-flight save must trigger another save, got \(harness.saver.saveCount)"
    )

    let loaded = try ProjectPackageReader.load(from: harness.session.packageURL)
    let home = try unwrap(
        loaded.manifest.pages.first(where: { $0.id == harness.session.homePageID }),
        "Home page must exist after rescheduled save"
    )
    try check(home.title == "Second", "Rescheduled save must persist the latest title")
}

@MainActor
private func checkSaveNowDoesNotOverlapConcurrentWrites() async throws {
    let harness = try AutosaveCheckHarness(saveDelayNanoseconds: 80_000_000)
    defer { harness.cleanup() }

    let first = ProjectCommands.renamePage(
        id: harness.session.homePageID,
        newTitle: "Concurrent-A",
        in: &harness.session.state
    )
    try check(first.succeeded, "First rename before concurrent saveNow must succeed")
    harness.session.markDirty(from: first)

    let saveOne = Task { @MainActor in
        await harness.session.saveNow()
    }

    try await waitUntil(timeoutNanoseconds: 500_000_000) {
        harness.session.saveStatus == .saving || harness.saver.inFlightCount > 0
    }

    let mid = ProjectCommands.renamePage(
        id: harness.session.homePageID,
        newTitle: "Concurrent-B",
        in: &harness.session.state
    )
    try check(mid.succeeded, "Rename during in-flight save must succeed")
    harness.session.markDirty(from: mid)

    let saveTwo = Task { @MainActor in
        await harness.session.saveNow()
    }

    await saveOne.value
    await saveTwo.value

    if harness.session.isDirty {
        await harness.session.saveNow()
    }

    try check(
        harness.saver.maxInFlightCount == 1,
        "Concurrent saveNow must not overlap package writes, maxInFlight=\(harness.saver.maxInFlightCount)"
    )
    try check(!harness.session.isDirty, "Reentrant saveNow path must eventually clear dirty")
    try check(harness.session.saveStatus == .saved, "Reentrant saveNow path must end as saved")
    try check(
        harness.saver.saveCount >= 2,
        "Dirty edit during save must still flush in a later pass, got \(harness.saver.saveCount)"
    )

    let loaded = try ProjectPackageReader.load(from: harness.session.packageURL)
    let home = try unwrap(
        loaded.manifest.pages.first(where: { $0.id == harness.session.homePageID }),
        "Home page must exist after concurrent saveNow"
    )
    try check(home.title == "Concurrent-B", "Final save must persist the latest concurrent title")
}

@MainActor
private func checkDirtyDuringSaveKeepsNonSavingStatusUntilNextWrite() async throws {
    let harness = try AutosaveCheckHarness(saveDelayNanoseconds: 80_000_000)
    defer { harness.cleanup() }

    let controller = ProjectAutosaveController(
        session: harness.session,
        debounceNanoseconds: 200_000_000
    )

    let first = ProjectCommands.renamePage(
        id: harness.session.homePageID,
        newTitle: "Status-A",
        in: &harness.session.state
    )
    try check(first.succeeded, "First rename for status check must succeed")
    harness.session.markDirty(from: first)
    controller.scheduleSave()

    try await waitUntil(timeoutNanoseconds: 500_000_000) {
        harness.session.saveStatus == .saving
    }

    let second = ProjectCommands.renamePage(
        id: harness.session.homePageID,
        newTitle: "Status-B",
        in: &harness.session.state
    )
    try check(second.succeeded, "Second rename during save for status check must succeed")
    harness.session.markDirty(from: second)
    controller.scheduleSave()

    try await waitUntil(timeoutNanoseconds: 1_000_000_000) {
        harness.saver.saveCount >= 1 && harness.session.isDirty && harness.session.saveStatus != .saving
    }

    try check(harness.session.isDirty, "After first pass, newer dirty must remain")
    try check(
        harness.session.saveStatus != .saving,
        "saveStatus must not stay .saving while only waiting for debounce/reschedule"
    )

    await controller.flush()

    try check(!harness.session.isDirty, "Flush after dirty-during-save must clear dirty")
    try check(harness.session.saveStatus == .saved, "Flush after dirty-during-save must end as saved")
    try check(
        harness.saver.saveCount >= 2,
        "Flush must write the newer dirty pass, got \(harness.saver.saveCount)"
    )

    let loaded = try ProjectPackageReader.load(from: harness.session.packageURL)
    let home = try unwrap(
        loaded.manifest.pages.first(where: { $0.id == harness.session.homePageID }),
        "Home page must exist after status flush"
    )
    try check(home.title == "Status-B", "Flush must persist the latest title after non-saving wait")
}

@MainActor
private final class AutosaveCheckHarness {
    let session: ProjectSession
    let saver: RecordingProjectPackageSaver
    private let packageURL: URL

    init(failingSaver: Bool = false, saveDelayNanoseconds: UInt64 = 0) throws {
        let parent = FileManager.default.temporaryDirectory
            .appendingPathComponent("notion-diy-autosave-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: parent, withIntermediateDirectories: true)
        let packageURL = parent.appendingPathComponent("Demo.notdiy", isDirectory: true)
        self.packageURL = packageURL

        let now = Date(timeIntervalSince1970: 1_700_000_000)
        let projectID = fixedUUID("00000000-0000-0000-0000-000000000601")
        let homePageID = fixedUUID("00000000-0000-0000-0000-000000000602")
        _ = try ProjectPackageWriter.createDefaultProject(
            at: packageURL,
            title: "Autosave Demo",
            now: now,
            id: projectID,
            homePageID: homePageID
        )

        let saver = RecordingProjectPackageSaver(
            shouldFail: failingSaver,
            delayNanoseconds: saveDelayNanoseconds
        )
        self.saver = saver
        self.session = try ProjectSession.open(at: packageURL, saver: saver)
    }

    func cleanup() {
        try? FileManager.default.removeItem(at: packageURL.deletingLastPathComponent())
    }
}

private final class RecordingProjectPackageSaver: ProjectPackageSaving, @unchecked Sendable {
    private let lock = NSLock()
    private let shouldFail: Bool
    private let delayNanoseconds: UInt64
    private var _saveCount = 0
    private var _inFlightCount = 0
    private var _maxInFlightCount = 0

    var saveCount: Int {
        lock.lock()
        defer { lock.unlock() }
        return _saveCount
    }

    var inFlightCount: Int {
        lock.lock()
        defer { lock.unlock() }
        return _inFlightCount
    }

    var maxInFlightCount: Int {
        lock.lock()
        defer { lock.unlock() }
        return _maxInFlightCount
    }

    init(shouldFail: Bool, delayNanoseconds: UInt64) {
        self.shouldFail = shouldFail
        self.delayNanoseconds = delayNanoseconds
    }

    func save(
        dirtyManifest: Bool,
        dirtyPageIDs: Set<UUID>,
        dirtyDesignIDs: Set<UUID>,
        dirtyDatabaseIDs: Set<UUID>,
        dirtyTemplateIDs: Set<UUID>,
        dirtyPluginIDs: Set<String>,
        dirtyComponentLibraryIDs: Set<UUID>,
        movedToTrash: Set<UUID>,
        restoredFromTrash: Set<UUID>,
        from state: ProjectState,
        packageURL: URL
    ) throws {
        lock.lock()
        _inFlightCount += 1
        _maxInFlightCount = max(_maxInFlightCount, _inFlightCount)
        lock.unlock()
        defer {
            lock.lock()
            _inFlightCount -= 1
            lock.unlock()
        }

        if delayNanoseconds > 0 {
            let delay = delayNanoseconds
            let semaphore = DispatchSemaphore(value: 0)
            DispatchQueue.global().async {
                Thread.sleep(forTimeInterval: Double(delay) / 1_000_000_000)
                semaphore.signal()
            }
            semaphore.wait()
        }

        lock.lock()
        _saveCount += 1
        lock.unlock()

        if shouldFail {
            throw ProjectPackageError.writeFailed("injected autosave failure")
        }

        try ProjectPackageWriter.save(
            dirtyManifest: dirtyManifest,
            dirtyPageIDs: dirtyPageIDs,
            dirtyDesignIDs: dirtyDesignIDs,
            dirtyDatabaseIDs: dirtyDatabaseIDs,
            dirtyTemplateIDs: dirtyTemplateIDs,
            dirtyPluginIDs: dirtyPluginIDs,
            dirtyComponentLibraryIDs: dirtyComponentLibraryIDs,
            movedToTrash: movedToTrash,
            restoredFromTrash: restoredFromTrash,
            from: state,
            packageURL: packageURL
        )
    }
}

@MainActor
private func waitUntil(
    timeoutNanoseconds: UInt64,
    pollNanoseconds: UInt64 = 5_000_000,
    condition: @MainActor () -> Bool
) async throws {
    let deadline = DispatchTime.now().uptimeNanoseconds + timeoutNanoseconds
    while DispatchTime.now().uptimeNanoseconds < deadline {
        if condition() {
            return
        }
        try await Task.sleep(nanoseconds: pollNanoseconds)
    }
    throw CheckFailure(description: "Timed out waiting for autosave condition")
}
