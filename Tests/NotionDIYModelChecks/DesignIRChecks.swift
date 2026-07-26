import Foundation
import NotionDIYCore

func runDesignIRChecks() throws {
    try checkRejectedOutcomeHasNoChangeSet()
    try checkTruncatedDesignJSONIsRejected()
}

private func checkRejectedOutcomeHasNoChangeSet() throws {
    let outcome = DesignDecodeOutcome.rejected(
        source: .unknown,
        diagnostics: [
            DesignDecodeDiagnostic(
                code: "json.truncated",
                severity: .error,
                path: "$",
                message: "The JSON input is truncated."
            )
        ]
    )
    try check(outcome.disposition == .rejected, "Rejected outcome should report rejected")
    try check(outcome.changeSet == nil, "Rejected outcome must not contain a change set")
    try check(outcome.metrics.errorCount == 1, "Rejected outcome should count errors")
}

private func checkTruncatedDesignJSONIsRejected() throws {
    let outcome = DesignChangeSetDecoding.decodeOutcome(
        fromArgumentsJSON: #"{"version":1,"pageID":"00000000-0000-0000-0000-00000000d201""#
    )
    try check(outcome.disposition == .rejected, "Truncated design JSON must be rejected")
    try check(
        outcome.diagnostics.contains { $0.code == "json.truncated" },
        "Truncated input should expose json.truncated"
    )
}
