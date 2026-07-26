import Foundation

public enum WorkspaceDesktopLayoutPolicy {
    public enum Pane: Sendable {
        case pageTree
        case ai
    }

    public enum ResizeOrigin: Sendable {
        case systemLayout
        case dividerInteraction
    }

    public struct Allocation: Equatable, Sendable {
        public let pageTreeWidth: Double?
        public let aiWidth: Double?
        public let mainWidth: Double
        public let dividerCount: Int
    }

    public static let dividerWidth = 8.0
    public static let minimumMainWidth = 240.0

    private static let pageTreeRange = 200.0 ... 280.0
    private static let aiRange = 320.0 ... 420.0

    public static func usesCompactLayout(containerWidth: Double) -> Bool {
        containerWidth < WorkspaceLayoutPreferences.compactBreakpoint
    }

    public static func allocation(
        containerWidth: Double,
        mode: WorkspaceMode,
        isFileTreeVisible: Bool,
        pageTreeWidth: Double,
        aiWidth: Double
    ) -> Allocation {
        let resolvedPageTreeWidth = isFileTreeVisible
            ? clamped(pageTreeWidth, to: pageTreeRange)
            : nil
        let resolvedAIWidth = mode == .prototype
            ? clamped(aiWidth, to: aiRange)
            : nil
        let dividerCount = [resolvedPageTreeWidth, resolvedAIWidth]
            .compactMap { $0 }
            .count
        let sidebarWidth = [resolvedPageTreeWidth, resolvedAIWidth]
            .compactMap { $0 }
            .reduce(0, +)
        let availableMainWidth = containerWidth
            - sidebarWidth
            - (Double(dividerCount) * dividerWidth)

        return Allocation(
            pageTreeWidth: resolvedPageTreeWidth,
            aiWidth: resolvedAIWidth,
            mainWidth: max(minimumMainWidth, availableMainWidth),
            dividerCount: dividerCount
        )
    }

    public static func resizedWidth(
        pane: Pane,
        startingWidth: Double,
        translation: Double
    ) -> Double {
        clamped(startingWidth + translation, to: range(for: pane))
    }

    public static func persistedWidth(
        pane: Pane,
        proposedWidth: Double,
        origin: ResizeOrigin
    ) -> Double? {
        guard origin == .dividerInteraction else { return nil }
        return clamped(proposedWidth, to: range(for: pane))
    }

    private static func range(for pane: Pane) -> ClosedRange<Double> {
        switch pane {
        case .pageTree:
            pageTreeRange
        case .ai:
            aiRange
        }
    }

    private static func clamped(
        _ value: Double,
        to range: ClosedRange<Double>
    ) -> Double {
        guard value.isFinite else {
            return range.lowerBound
        }
        return min(max(value, range.lowerBound), range.upperBound)
    }
}
