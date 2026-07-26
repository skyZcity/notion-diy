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

    private var canApply: Bool {
        guard pending.status == .pending,
              let changeSet = pending.changeSet
        else { return false }
        return selectedPageID == changeSet.pageID
    }

    var body: some View {
        if let changeSet = pending.changeSet {
            ChangeSetCardShell(
                title: L10n.tr("ai.designChangeset.title"),
                state: visualState,
                canApply: canApply,
                applyTitle: L10n.tr("ai.designChangeset.apply"),
                dismissTitle: L10n.tr("ai.designChangeset.dismiss"),
                appliedTitle: L10n.tr("ai.designChangeset.applied"),
                dismissedTitle: L10n.tr("ai.designChangeset.dismissed"),
                blockedMessage: L10n.tr("ai.designChangeset.blocked"),
                onApply: onApply,
                onDismiss: onDismiss
            ) {
                VStack(alignment: .leading, spacing: WorkspaceChrome.Spacing.xs) {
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
                }
            }
        } else {
            // Rejected outcome placeholder — Task 7 adds disposition badge, diagnostics, and explicit actions.
            ChromeCard {
                VStack(alignment: .leading, spacing: WorkspaceChrome.Spacing.sm) {
                    Text(L10n.tr("ai.designChangeset.title"))
                        .font(WorkspaceChrome.Typography.sectionTitle)

                    Text(L10n.tr("ai.designChangeset.error.decode"))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)

                    if pending.status == .dismissed {
                        Label(L10n.tr("ai.designChangeset.dismissed"), systemImage: "xmark.circle")
                            .font(WorkspaceChrome.Typography.caption.weight(.semibold))
                            .foregroundStyle(.secondary)
                    }
                }
            }
            .frame(maxWidth: 260, alignment: .leading)
        }
    }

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
