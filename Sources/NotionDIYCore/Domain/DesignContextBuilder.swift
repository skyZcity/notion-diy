import Foundation

public enum DesignContextBuilder {
    public static let designBudget = 20_000

    public static func build(
        pageID: UUID,
        title: String,
        blocks: [Block],
        design: DesignDocument?,
        blockBudget: Int = PageContextBuilder.defaultBudget,
        designBudget: Int = designBudget
    ) -> (text: String, truncated: Bool) {
        let page = PageContextBuilder.build(
            pageID: pageID,
            title: title,
            blocks: blocks,
            budget: blockBudget
        )
        var parts = [page.text]
        var truncated = page.truncated

        if let design {
            let encoder = JSONEncoder()
            encoder.outputFormatting = [.sortedKeys]
            if let data = try? encoder.encode(design),
               let json = String(data: data, encoding: .utf8),
               json.count <= designBudget
            {
                parts.append("designJSON:\n" + json)
            } else {
                truncated = true
                let nodeCount = countNodes(design.root)
                parts.append(
                    "designSummary: name=\(design.name) root=\(Int(design.root.width))x\(Int(design.root.height)) nodes=\(nodeCount) truncated=true"
                )
            }
        } else {
            parts.append("design: null")
        }

        return (parts.joined(separator: "\n\n"), truncated)
    }

    private static func countNodes(_ node: DesignNode) -> Int {
        1 + node.children.reduce(0) { $0 + countNodes($1) }
    }
}
