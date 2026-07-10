import NotionDIYCore
import SwiftUI

struct PrototypeWorkspaceView: View {
    private let workspace = PrototypeWorkspace.sample

    var body: some View {
        HStack(spacing: 0) {
            AIChatPanel(messages: workspace.messages)
                .frame(width: 340)
                .background(.bar)

            Divider()

            HStack(spacing: 14) {
                DesignPreviewPane(workspace: workspace)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)

                FileTreePane(files: workspace.files)
                    .frame(width: 260)
            }
            .padding(18)
            .background(workspaceBackground)
        }
        .toolbar {
            ToolbarItemGroup {
                Button("Run") {}
                Button("Export") {}
            }
        }
    }

    @ViewBuilder
    private var workspaceBackground: some View {
        if #available(macOS 15.0, *) {
            Color(nsColor: .underPageBackgroundColor)
                .overlay(.thinMaterial.opacity(0.45))
        } else {
            Color(nsColor: .controlBackgroundColor)
        }
    }
}