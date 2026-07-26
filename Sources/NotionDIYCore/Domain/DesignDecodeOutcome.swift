import Foundation

public enum DesignInputSource: String, Equatable, Sendable, Codable {
    case designIR
    case legacyDocument
    case unknown
}

public enum DesignDecodeDisposition: String, Equatable, Sendable, Codable {
    case strict
    case normalized
    case recovered
    case rejected
}

public enum DesignDiagnosticSeverity: String, Equatable, Sendable, Codable {
    case info
    case warning
    case error
}

public struct DesignDecodeDiagnostic: Equatable, Sendable, Codable {
    public let code: String
    public let severity: DesignDiagnosticSeverity
    public let path: String
    public let message: String
    public let before: String?
    public let after: String?

    public init(
        code: String,
        severity: DesignDiagnosticSeverity,
        path: String,
        message: String,
        before: String? = nil,
        after: String? = nil
    ) {
        self.code = code
        self.severity = severity
        self.path = path
        self.message = message
        self.before = before
        self.after = after
    }
}

public struct DesignDecodeMetrics: Equatable, Sendable, Codable {
    public let nodeCount: Int
    public let normalizationCount: Int
    public let recoveryCount: Int
    public let errorCount: Int

    public init(
        nodeCount: Int,
        normalizationCount: Int,
        recoveryCount: Int,
        errorCount: Int
    ) {
        self.nodeCount = nodeCount
        self.normalizationCount = normalizationCount
        self.recoveryCount = recoveryCount
        self.errorCount = errorCount
    }
}

public struct DesignDecodeOutcome: Equatable, Sendable {
    public let source: DesignInputSource
    public let disposition: DesignDecodeDisposition
    public let changeSet: DesignChangeSet?
    public let diagnostics: [DesignDecodeDiagnostic]
    public let metrics: DesignDecodeMetrics

    public init(
        source: DesignInputSource,
        disposition: DesignDecodeDisposition,
        changeSet: DesignChangeSet?,
        diagnostics: [DesignDecodeDiagnostic],
        metrics: DesignDecodeMetrics
    ) {
        self.source = source
        self.disposition = disposition
        self.changeSet = changeSet
        self.diagnostics = diagnostics
        self.metrics = metrics
    }

    public var canApply: Bool {
        disposition != .rejected && changeSet != nil
    }

    public var requiresRepairConfirmation: Bool {
        disposition == .recovered
    }

    public static func rejected(
        source: DesignInputSource,
        diagnostics: [DesignDecodeDiagnostic]
    ) -> DesignDecodeOutcome {
        DesignDecodeOutcome(
            source: source,
            disposition: .rejected,
            changeSet: nil,
            diagnostics: diagnostics,
            metrics: DesignDecodeMetrics(
                nodeCount: 0,
                normalizationCount: diagnostics.filter { $0.severity == .info }.count,
                recoveryCount: diagnostics.filter { $0.severity == .warning }.count,
                errorCount: diagnostics.filter { $0.severity == .error }.count
            )
        )
    }

    public var proposalActions: DesignProposalActions {
        switch disposition {
        case .strict:
            return DesignProposalActions(
                canApply: canApply,
                requiresConfirmation: false,
                canRetry: false,
                canUseHTML: false,
                canDismiss: true
            )
        case .normalized:
            return DesignProposalActions(
                canApply: canApply,
                requiresConfirmation: false,
                canRetry: false,
                canUseHTML: false,
                canDismiss: true
            )
        case .recovered:
            return DesignProposalActions(
                canApply: canApply,
                requiresConfirmation: true,
                canRetry: false,
                canUseHTML: false,
                canDismiss: true
            )
        case .rejected:
            return DesignProposalActions(
                canApply: false,
                requiresConfirmation: false,
                canRetry: true,
                canUseHTML: true,
                canDismiss: true
            )
        }
    }
}

public struct DesignProposalActions: Equatable, Sendable {
    public let canApply: Bool
    public let requiresConfirmation: Bool
    public let canRetry: Bool
    public let canUseHTML: Bool
    public let canDismiss: Bool

    public init(
        canApply: Bool,
        requiresConfirmation: Bool,
        canRetry: Bool,
        canUseHTML: Bool,
        canDismiss: Bool
    ) {
        self.canApply = canApply
        self.requiresConfirmation = requiresConfirmation
        self.canRetry = canRetry
        self.canUseHTML = canUseHTML
        self.canDismiss = canDismiss
    }
}
