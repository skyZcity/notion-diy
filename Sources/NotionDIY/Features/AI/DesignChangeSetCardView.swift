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
    var changeSet: DesignChangeSet
    var status: Status
    var wasEmpty: Bool
}

struct DesignChangeSetCardView: View {
    let pending: PendingDesignChangeSet
    let selectedPageID: UUID?
    var onApply: () -> Void
    var onDismiss: () -> Void

    private var canApply: Bool {
        pending.status == .pending && selectedPageID == pending.changeSet.pageID
    }

    var body: some View {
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

                Text(L10n.tr("ai.designChangeset.documentName", pending.changeSet.document.name))
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)

                Text(L10n.tr("ai.designChangeset.nodeCount", nodeCount(pending.changeSet.document.root)))
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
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
