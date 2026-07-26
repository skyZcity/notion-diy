import NotionDIYCore
import SwiftUI

struct PendingDesignHTMLChangeSet: Identifiable, Equatable {
    enum Status: Equatable {
        case pending
        case applied
        case dismissed
        case blockedPageMismatch
    }

    var id: UUID
    var changeSet: DesignHTMLChangeSet
    var status: Status
}

struct DesignHTMLChangeSetCardView: View {
    let pending: PendingDesignHTMLChangeSet
    let selectedPageID: UUID?
    var onApply: () -> Void
    var onDismiss: () -> Void

    private var canApply: Bool {
        pending.status == .pending && selectedPageID == pending.changeSet.pageID
    }

    var body: some View {
        ChangeSetCardShell(
            title: L10n.tr("ai.designHTML.title"),
            state: visualState,
            canApply: canApply,
            applyTitle: L10n.tr("ai.designHTML.apply"),
            dismissTitle: L10n.tr("ai.designHTML.dismiss"),
            appliedTitle: L10n.tr("ai.designHTML.applied"),
            dismissedTitle: L10n.tr("ai.designHTML.dismissed"),
            blockedMessage: L10n.tr("ai.designHTML.blocked"),
            onApply: onApply,
            onDismiss: onDismiss
        ) {
            VStack(alignment: .leading, spacing: WorkspaceChrome.Spacing.xs) {
                Text(L10n.tr("ai.designHTML.mode"))
                    .font(.caption.weight(.medium))

                Text(L10n.tr("ai.designHTML.name", pending.changeSet.name))
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)

                Text(L10n.tr("ai.designHTML.savable"))
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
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
}
