import NotionDIYCore
import SwiftUI

struct PendingDesignChangeSet: Identifiable, Equatable {
    enum Status: Equatable {
        case pending
        case applied
        case dismissed
        case blockedPageMismatch
    }

    var id: UUID
    var outcome: DesignDecodeOutcome
    var status: Status
    var wasEmpty: Bool
    var originalPrompt: String
    var requestedPageID: UUID

    var changeSet: DesignChangeSet? { outcome.changeSet }
}

struct DesignChangeSetCardView: View {
    let pending: PendingDesignChangeSet
    let selectedPageID: UUID?
    var onApply: () -> Void
    var onDismiss: () -> Void
    var onRetry: (() -> Void)?
    var onUseHTML: (() -> Void)?
    @StateObject private var disclosureState = DisclosureState()

    private var actions: DesignProposalActions {
        pending.outcome.proposalActions
    }

    private var canApply: Bool {
        guard pending.status == .pending,
              actions.canApply,
              let changeSet = pending.changeSet
        else { return false }
        return selectedPageID == changeSet.pageID
    }

    var body: some View {
        if actions.canRetry && !actions.canApply {
            rejectedCard
        } else if let changeSet = pending.changeSet {
            applicableCard(changeSet: changeSet)
        } else {
            rejectedCard
        }
    }

    // MARK: - Applicable card (strict / normalized / recovered)

    @ViewBuilder
    private func applicableCard(changeSet: DesignChangeSet) -> some View {
        ChangeSetCardShell(
            title: L10n.tr("ai.designChangeset.title"),
            state: visualState,
            canApply: canApply,
            applyTitle: actions.requiresConfirmation
                ? L10n.tr("ai.designChangeset.applyRecovered")
                : L10n.tr("ai.designChangeset.apply"),
            dismissTitle: L10n.tr("ai.designChangeset.dismiss"),
            appliedTitle: L10n.tr("ai.designChangeset.applied"),
            dismissedTitle: L10n.tr("ai.designChangeset.dismissed"),
            blockedMessage: L10n.tr("ai.designChangeset.blocked"),
            onApply: onApply,
            onDismiss: onDismiss
        ) {
            VStack(alignment: .leading, spacing: WorkspaceChrome.Spacing.xs) {
                dispositionBadge

                Text(
                    pending.wasEmpty
                        ? L10n.tr("ai.designChangeset.mode.create")
                        : L10n.tr("ai.designChangeset.mode.replace")
                )
                .font(.caption.weight(.medium))

                Text(L10n.tr("ai.designChangeset.documentName", changeSet.document.name))
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)

                Text(L10n.tr("ai.designChangeset.nodeCount", nodeCount(changeSet.document.root)))
                    .font(.caption)
                    .foregroundStyle(.secondary)

                if !pending.outcome.diagnostics.isEmpty {
                    diagnosticsDisclosure
                }
            }
        }
    }

    // MARK: - Rejected card

    @ViewBuilder
    private var rejectedCard: some View {
        ChangeSetCardShell(
            title: L10n.tr("ai.designChangeset.title"),
            state: visualState,
            canApply: false,
            applyTitle: "",
            dismissTitle: L10n.tr("ai.designChangeset.dismiss"),
            appliedTitle: L10n.tr("ai.designChangeset.applied"),
            dismissedTitle: L10n.tr("ai.designChangeset.dismissed"),
            blockedMessage: "",
            onApply: nil,
            onDismiss: onDismiss,
            secondaryActions: rejectedSecondaryActions
        ) {
            VStack(alignment: .leading, spacing: WorkspaceChrome.Spacing.xs) {
                dispositionBadge

                Text(L10n.tr("ai.designChangeset.rejectedSummary"))
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)

                if !pending.outcome.diagnostics.isEmpty {
                    diagnosticsDisclosure
                }
            }
        }
    }

    private var rejectedSecondaryActions: [CardShellAction] {
        var actions: [CardShellAction] = []
        if let onRetry {
            actions.append(CardShellAction(
                id: "retry",
                title: L10n.tr("ai.designChangeset.retryStructured"),
                role: nil,
                action: onRetry
            ))
        }
        if let onUseHTML {
            actions.append(CardShellAction(
                id: "html",
                title: L10n.tr("ai.designChangeset.useHTML"),
                role: nil,
                action: onUseHTML
            ))
        }
        return actions
    }

    // MARK: - Disposition badge

    @ViewBuilder
    private var dispositionBadge: some View {
        let config = dispositionConfig
        Label(config.label, systemImage: config.icon)
            .font(WorkspaceChrome.Typography.caption.weight(.semibold))
            .foregroundStyle(config.color)
    }

    private var dispositionConfig: DispositionBadgeConfig {
        switch pending.outcome.disposition {
        case .strict:
            return DispositionBadgeConfig(
                icon: "checkmark.shield.fill",
                color: WorkspaceChrome.Status.success,
                label: L10n.tr("ai.designChangeset.state.strict")
            )
        case .normalized:
            return DispositionBadgeConfig(
                icon: "wand.and.stars",
                color: WorkspaceChrome.Stroke.focused,
                label: L10n.tr("ai.designChangeset.state.normalized")
            )
        case .recovered:
            return DispositionBadgeConfig(
                icon: "exclamationmark.triangle.fill",
                color: WorkspaceChrome.Status.warning,
                label: L10n.tr("ai.designChangeset.state.recovered", pending.outcome.metrics.recoveryCount)
            )
        case .rejected:
            return DispositionBadgeConfig(
                icon: "xmark.octagon.fill",
                color: WorkspaceChrome.Status.destructive,
                label: L10n.tr("ai.designChangeset.state.rejected")
            )
        }
    }

    // MARK: - Diagnostics disclosure

    @ViewBuilder
    private var diagnosticsDisclosure: some View {
        DisclosureGroup(isExpanded: $disclosureState.isExpanded) {
            VStack(alignment: .leading, spacing: WorkspaceChrome.Spacing.xs) {
                ForEach(Array(pending.outcome.diagnostics.enumerated()), id: \.offset) { _, diag in
                    diagnosticRow(diag)
                }
            }
        } label: {
            HStack(spacing: WorkspaceChrome.Spacing.xs) {
                Text(disclosureState.isExpanded
                    ? L10n.tr("ai.designChangeset.diagnostics.hide")
                    : L10n.tr("ai.designChangeset.diagnostics.show"))
                Text(L10n.tr("ai.designChangeset.diagnostics.count", pending.outcome.diagnostics.count))
            }
            .font(WorkspaceChrome.Typography.caption)
            .foregroundStyle(.secondary)
            .fixedSize(horizontal: false, vertical: true)
        }
    }

    @ViewBuilder
    private func diagnosticRow(_ diag: DesignDecodeDiagnostic) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(diag.path)
                .font(.caption2.weight(.medium))
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
            Text(diag.message)
                .font(.caption2)
                .foregroundStyle(.primary)
                .fixedSize(horizontal: false, vertical: true)

            if let before = diag.before, let after = diag.after {
                Text(L10n.tr("ai.designChangeset.diagnostic.change", before, after))
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    // MARK: - Helpers

    private var visualState: ChangeSetCardVisualState {
        switch pending.status {
        case .pending:
            .pending
        case .blockedPageMismatch:
            .blocked
        case .applied:
            .applied
        case .dismissed:
            .dismissed
        }
    }

    private func nodeCount(_ node: DesignNode) -> Int {
        1 + node.children.reduce(0) { $0 + nodeCount($1) }
    }
}

private struct DispositionBadgeConfig {
    let icon: String
    let color: Color
    let label: String
}

@MainActor
private final class DisclosureState: ObservableObject {
    @Published var isExpanded = false
}
