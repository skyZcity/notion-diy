import NotionDIYCore
import SwiftUI

struct FileTreePane: View {
    var files: [PrototypeFile]

    var body: some View {
        GlassPanel {
            VStack(alignment: .leading, spacing: 14) {
                HStack {
                    Label("Files", systemImage: "folder")
                        .font(.headline)
                    Spacer()
                    Button(action: {}) {
                        Image(systemName: "plus")
                    }
                    .buttonStyle(.borderless)
                }

                OutlineGroup(files, children: \PrototypeFile.outlineChildren) { file in
                    Label(file.name, systemImage: iconName(for: file.kind))
                        .lineLimit(1)
                }

                Spacer()

                Text("\(files.reduce(0) { $0 + $1.leafCount }) generated items")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
    }

    private func iconName(for kind: PrototypeFile.Kind) -> String {
        switch kind {
        case .folder: "folder"
        case .screen: "rectangle"
        case .component: "shippingbox"
        case .asset: "photo"
        }
    }
}