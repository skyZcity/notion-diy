import Foundation

public enum AtomicFileWriter {
    public enum Error: Swift.Error, Equatable, Sendable {
        case simulatedFailure
    }

    public static func write(_ data: Data, to destination: URL) throws {
        #if DEBUG
        try write(data, to: destination, simulateFailureAfterWrite: false)
        #else
        try performWrite(data, to: destination, simulateFailureAfterWrite: false)
        #endif
    }

    #if DEBUG
    public static func write(
        _ data: Data,
        to destination: URL,
        simulateFailureAfterWrite: Bool
    ) throws {
        try performWrite(data, to: destination, simulateFailureAfterWrite: simulateFailureAfterWrite)
    }
    #endif

    private static func performWrite(
        _ data: Data,
        to destination: URL,
        simulateFailureAfterWrite: Bool
    ) throws {
        let directory = destination.deletingLastPathComponent()
        let temporaryURL = directory.appendingPathComponent(
            ".\(destination.lastPathComponent).\(UUID().uuidString).tmp",
            isDirectory: false
        )

        do {
            try data.write(to: temporaryURL, options: [])

            let handle = try FileHandle(forWritingTo: temporaryURL)
            defer { try? handle.close() }
            try handle.synchronize()

            #if DEBUG
            if simulateFailureAfterWrite {
                try? FileManager.default.removeItem(at: temporaryURL)
                throw Error.simulatedFailure
            }
            #endif

            _ = try FileManager.default.replaceItemAt(destination, withItemAt: temporaryURL)
        } catch {
            try? FileManager.default.removeItem(at: temporaryURL)
            throw error
        }
    }
}
