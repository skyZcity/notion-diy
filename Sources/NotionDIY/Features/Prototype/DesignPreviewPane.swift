import NotionDIYCore
import SwiftUI

struct DesignPreviewPane: View {
    var workspace: PrototypeWorkspace

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            previewToolbar

            GlassPanel(padding: 0) {
                VStack(spacing: 0) {
                    macWindowChrome
                    canvasContent
                }
            }
        }
    }

    private var previewToolbar: some View {
        HStack(spacing: 10) {
            VStack(alignment: .leading, spacing: 3) {
                Text(workspace.title)
                    .font(.title2.weight(.semibold))
                Text("Live macOS prototype preview")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            Spacer()

            IconPill(systemName: "rectangle.3.group", label: "Canvas")
            IconPill(systemName: "slider.horizontal.3", label: "Inspect")
        }
    }

    private var macWindowChrome: some View {
        HStack(spacing: 8) {
            Circle().fill(.red.opacity(0.75)).frame(width: 12, height: 12)
            Circle().fill(.yellow.opacity(0.75)).frame(width: 12, height: 12)
            Circle().fill(.green.opacity(0.75)).frame(width: 12, height: 12)
            Spacer()
            Text("Preview")
                .font(.caption.weight(.medium))
                .foregroundStyle(.secondary)
            Spacer()
        }
        .padding(.horizontal, 18)
        .padding(.vertical, 12)
        .background(Color.primary.opacity(0.05))
    }

    private var canvasContent: some View {
        VStack(alignment: .leading, spacing: 18) {
            HStack(alignment: .top, spacing: 14) {
                prototypeRail
                prototypeBoard
            }

            HStack(spacing: 10) {
                ForEach(workspace.elements) { element in
                    VStack(alignment: .leading, spacing: 5) {
                        Image(systemName: iconName(for: element.kind))
                            .font(.headline)
                        Text(element.title)
                            .font(.caption.weight(.semibold))
                            .lineLimit(1)
                        Text(element.subtitle)
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                            .lineLimit(2)
                    }
                    .frame(maxWidth: .infinity, minHeight: 86, alignment: .topLeading)
                    .padding(12)
                    .background(Color.primary.opacity(0.06), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                }
            }
        }
        .padding(18)
    }

    private var prototypeRail: some View {
        VStack(alignment: .leading, spacing: 12) {
            Label("Prompt Stack", systemImage: "text.bubble")
                .font(.headline)
            Text("Intent, constraints, states, and references stay visible while the preview evolves.")
                .font(.caption)
                .foregroundStyle(.secondary)
            Spacer()
            IconPill(systemName: "keyboard", label: "Command first")
        }
        .frame(width: 170, alignment: .topLeading)
        .frame(minHeight: 280, alignment: .topLeading)
        .padding(14)
        .background(Color.accentColor.opacity(0.12), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
    }

    private var prototypeBoard: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                Text("Generated Workspace")
                    .font(.headline)
                Spacer()
                Image(systemName: "play.circle")
            }
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .fill(Color.primary.opacity(0.08))
                .overlay(alignment: .topLeading) {
                    VStack(alignment: .leading, spacing: 10) {
                        Text("Liquid Glass Surface")
                            .font(.title3.weight(.semibold))
                        Text("Preview UI updates as the AI conversation changes screens, files, and component states.")
                            .font(.callout)
                            .foregroundStyle(.secondary)
                    }
                    .padding(18)
                }
        }
        .frame(maxWidth: .infinity, minHeight: 280, alignment: .topLeading)
        .padding(14)
        .background(Color(nsColor: .controlBackgroundColor), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
    }

    private func iconName(for kind: PrototypeElement.ElementKind) -> String {
        switch kind {
        case .window: "macwindow"
        case .sidebar: "sidebar.left"
        case .toolbar: "toolbar"
        case .card: "rectangle.on.rectangle"
        case .control: "switch.2"
        }
    }
}