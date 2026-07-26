import Foundation

public struct TokenUsage: Equatable, Sendable {
    public var prompt: Int
    public var completion: Int
    public var total: Int

    public init(prompt: Int, completion: Int, total: Int) {
        self.prompt = prompt
        self.completion = completion
        self.total = total
    }
}

public struct AIExchangeLog: Equatable, Sendable {
    public enum Mode: String, Sendable {
        case streamChat
        case toolsStream
    }

    public var startedAt: Date
    public var finishedAt: Date?
    public var model: String
    public var mode: Mode
    public var tokenUsage: TokenUsage?
    public var httpStatus: Int?
    public var errorSummary: String?
    public var requestBodyJSON: String
    public var rawSSEResponse: String
    public var assembledResponseJSON: String?

    public var durationMs: Int? {
        guard let finishedAt else { return nil }
        return Int(finishedAt.timeIntervalSince(startedAt) * 1000)
    }

    public var isInProgress: Bool {
        finishedAt == nil
    }

    public init(
        startedAt: Date = .now,
        finishedAt: Date? = nil,
        model: String,
        mode: Mode,
        tokenUsage: TokenUsage? = nil,
        httpStatus: Int? = nil,
        errorSummary: String? = nil,
        requestBodyJSON: String = "",
        rawSSEResponse: String = "",
        assembledResponseJSON: String? = nil
    ) {
        self.startedAt = startedAt
        self.finishedAt = finishedAt
        self.model = model
        self.mode = mode
        self.tokenUsage = tokenUsage
        self.httpStatus = httpStatus
        self.errorSummary = errorSummary
        self.requestBodyJSON = requestBodyJSON
        self.rawSSEResponse = rawSSEResponse
        self.assembledResponseJSON = assembledResponseJSON
    }
}

public final class AIStreamSessionLog: @unchecked Sendable {
    public let requestBodyJSON: String
    private let lock = NSLock()
    private var rawSSEResponse = ""
    private var httpStatus: Int?
    private var errorSummary: String?

    public init(requestBodyJSON: String) {
        self.requestBodyJSON = requestBodyJSON
    }

    public func appendRawLine(_ line: String) {
        lock.lock()
        defer { lock.unlock() }
        if rawSSEResponse.isEmpty {
            rawSSEResponse = line
        } else {
            rawSSEResponse += "\n" + line
        }
        AIExchangeConsoleLog.logSSELine(line)
    }

    public func appendRawText(_ text: String) {
        lock.lock()
        defer { lock.unlock() }
        if rawSSEResponse.isEmpty {
            rawSSEResponse = text
        } else {
            rawSSEResponse += text
        }
    }

    public func setHTTPStatus(_ status: Int) {
        lock.lock()
        defer { lock.unlock() }
        httpStatus = status
    }

    public func setErrorSummary(_ summary: String) {
        lock.lock()
        defer { lock.unlock() }
        errorSummary = summary
    }

    public func snapshot() -> (rawSSEResponse: String, httpStatus: Int?, errorSummary: String?) {
        lock.lock()
        defer { lock.unlock() }
        return (rawSSEResponse, httpStatus, errorSummary)
    }
}
