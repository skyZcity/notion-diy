import Foundation

/// Debounced, serial autosave driver for a `ProjectSession`.
@MainActor
public final class ProjectAutosaveController {
    public static let defaultDebounceNanoseconds: UInt64 = 500_000_000

    private let session: ProjectSession
    private let debounceNanoseconds: UInt64

    private var debounceTask: Task<Void, Never>?
    private var saveTask: Task<Void, Never>?
    private var needsRescheduleAfterSave = false

    public init(
        session: ProjectSession,
        debounceNanoseconds: UInt64 = ProjectAutosaveController.defaultDebounceNanoseconds
    ) {
        self.session = session
        self.debounceNanoseconds = debounceNanoseconds
    }

    /// Resets the debounce timer. When it fires, a serial save is started.
    public func scheduleSave() {
        guard session.isDirty else { return }

        if saveTask != nil {
            needsRescheduleAfterSave = true
        }

        debounceTask?.cancel()
        debounceTask = Task { @MainActor [weak self] in
            guard let self else { return }
            do {
                try await Task.sleep(nanoseconds: self.debounceNanoseconds)
            } catch {
                return
            }
            guard !Task.isCancelled else { return }
            self.debounceTask = nil
            self.startSaveIfNeeded()
        }
    }

    /// Cancels pending debounce and waits until dirty state is saved (or a failure leaves dirty).
    /// Returns `true` when the session is clean and not in a failed save state.
    @discardableResult
    public func flush() async -> Bool {
        debounceTask?.cancel()
        debounceTask = nil
        needsRescheduleAfterSave = false

        if let saveTask {
            await saveTask.value
        }

        while session.isDirty {
            startSaveIfNeeded()
            if let saveTask {
                await saveTask.value
            } else {
                break
            }
            if case .failed = session.saveStatus {
                break
            }
        }

        if case .failed = session.saveStatus {
            return false
        }
        return !session.isDirty
    }

    private func startSaveIfNeeded() {
        guard saveTask == nil else {
            if session.isDirty {
                needsRescheduleAfterSave = true
            }
            return
        }
        guard session.isDirty else { return }

        saveTask = Task { @MainActor [weak self] in
            guard let self else { return }
            await self.session.saveNow()
            self.saveTask = nil

            let shouldReschedule = self.needsRescheduleAfterSave || self.session.isDirty
            self.needsRescheduleAfterSave = false

            if shouldReschedule, self.session.isDirty, case .failed = self.session.saveStatus {
                return
            }

            if shouldReschedule, self.session.isDirty {
                self.scheduleSave()
            }
        }
    }
}
