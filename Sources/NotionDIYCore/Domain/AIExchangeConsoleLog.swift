import Foundation

#if canImport(Darwin)
import Darwin
#elseif canImport(Glibc)
import Glibc
#endif

/// Mirrors AI exchange traffic to stderr when running from a terminal (`swift run NotionDIY`).
/// Force on/off with `NOTIONDIY_AI_LOG=1` or `NOTIONDIY_AI_LOG=0`.
public enum AIExchangeConsoleLog {
    private static let prefix = "[NotionDIY AI]"

    public static func isEnabled() -> Bool {
        let env = ProcessInfo.processInfo.environment
        if env["NOTIONDIY_AI_LOG"] == "0" { return false }
        if env["NOTIONDIY_AI_LOG"] == "1" { return true }
        return isatty(STDERR_FILENO) != 0
    }

    public static func logExchangeStarted(
        exchangeID: UUID,
        model: String,
        mode: AIExchangeLog.Mode,
        requestBodyJSON: String
    ) {
        guard isEnabled() else { return }
        write(
            """
            \(prefix) exchange started id=\(exchangeID.uuidString) model=\(model) mode=\(mode.rawValue)
            \(prefix) → request (\(requestBodyJSON.utf8.count) bytes)
            \(requestBodyJSON)
            """
        )
    }

    public static func logSSELine(_ line: String) {
        guard isEnabled() else { return }
        write("\(prefix) ← \(line)")
    }

    public static func logToolDecodeFailure(toolName: String, detail: String) {
        guard isEnabled() else { return }
        write("\(prefix) tool decode failed name=\(toolName) detail=\(detail)")
    }

    public static func logExchangeFinished(
        exchangeID: UUID,
        log: AIExchangeLog,
        assembledResponseJSON: String?
    ) {
        guard isEnabled() else { return }
        var lines = [
            "\(prefix) exchange finished id=\(exchangeID.uuidString) model=\(log.model)"
        ]
        if let durationMs = log.durationMs {
            lines.append("\(prefix) duration=\(durationMs)ms")
        }
        if let usage = log.tokenUsage {
            lines.append(
                "\(prefix) tokens prompt=\(usage.prompt) completion=\(usage.completion) total=\(usage.total)"
            )
        }
        if let httpStatus = log.httpStatus {
            lines.append("\(prefix) httpStatus=\(httpStatus)")
        }
        if let errorSummary = log.errorSummary {
            lines.append("\(prefix) error=\(errorSummary)")
        }
        if let assembledResponseJSON, !assembledResponseJSON.isEmpty {
            lines.append("\(prefix) assembled tool response (\(assembledResponseJSON.utf8.count) bytes)")
            lines.append(assembledResponseJSON)
        }
        if !log.rawSSEResponse.isEmpty {
            lines.append("\(prefix) raw SSE (\(log.rawSSEResponse.utf8.count) bytes, \(log.rawSSEResponse.count(where: { $0 == "\n" }) + 1) lines)")
        }
        write(lines.joined(separator: "\n"))
    }

    private static func write(_ message: String) {
        guard let data = (message + "\n").data(using: .utf8) else { return }
        data.withUnsafeBytes { bytes in
            _ = fwrite(bytes.baseAddress, 1, bytes.count, stderr)
        }
        fflush(stderr)
    }
}
