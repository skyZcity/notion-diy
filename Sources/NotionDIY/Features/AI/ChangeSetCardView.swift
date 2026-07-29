import NotionDIYCore
import SwiftUI

struct PendingChangeSet: Identifiable, Equatable {
    enum Status: Equatable {
        case pending
        case applied
        case dismissed
        case blockedPageMismatch
    }

    var id: UUID
    var changeSet: BlockChangeSet
    var status: Status
}

struct ChangeSetCardView: View {
    let pending: PendingChangeSet
    let selectedPageID: UUID?
    var onApply: () -> Void
    var onDismiss: () -> Void

    private var canApply: Bool {
        pending.status == .pending && selectedPageID == pending.changeSet.pageID
    }

    var body: some View {
        ChangeSetCardShell(
            title: L10n.tr("ai.changeset.title"),
            state: visualState,
            canApply: canApply,
            applyTitle: L10n.tr("ai.changeset.apply"),
            dismissTitle: L10n.tr("ai.changeset.dismiss"),
            appliedTitle: L10n.tr("ai.changeset.applied"),
            dismissedTitle: L10n.tr("ai.changeset.dismissed"),
            blockedMessage: L10n.tr("ai.changeset.blocked"),
            onApply: onApply,
            onDismiss: onDismiss
        ) {
            VStack(alignment: .leading, spacing: WorkspaceChrome.Spacing.xs) {
                ForEach(Array(pending.changeSet.operations.enumerated()), id: \.offset) { _, operation in
                    Text(operationSummary(operation))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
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

    private func operationSummary(_ operation: BlockChangeOperation) -> String {
        switch operation {
        case .insertParagraph(_, let plain):
            return L10n.tr("ai.changeset.op.insertParagraph", Self.preview(plain))
        case .insertHeading(let level, _, let plain):
            return L10n.tr("ai.changeset.op.insertHeading", level, Self.preview(plain))
        case .updateBlockPlain(_, let plain):
            return L10n.tr("ai.changeset.op.updateBlock", Self.preview(plain))
        }
    }

    private static func preview(_ text: String, maxLength: Int = 60) -> String {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard trimmed.count > maxLength else { return trimmed }
        return String(trimmed.prefix(maxLength)) + "…"
    }
}
