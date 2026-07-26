import Foundation

public struct DesignIR: Equatable, Sendable, Codable {
    public let version: Int
    public let pageID: UUID
    public let name: String
    public let viewport: DesignIRViewport
    public let root: String
    public let nodes: [DesignIRNode]
    public let colorTokens: [DesignIRColorToken]
    public let numberTokens: [DesignIRNumberToken]
    public let components: [DesignIRComponent]

    public init(
        version: Int,
        pageID: UUID,
        name: String,
        viewport: DesignIRViewport,
        root: String,
        nodes: [DesignIRNode],
        colorTokens: [DesignIRColorToken] = [],
        numberTokens: [DesignIRNumberToken] = [],
        components: [DesignIRComponent] = []
    ) {
        self.version = version
        self.pageID = pageID
        self.name = name
        self.viewport = viewport
        self.root = root
        self.nodes = nodes
        self.colorTokens = colorTokens
        self.numberTokens = numberTokens
        self.components = components
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        version = try container.decode(Int.self, forKey: .version)
        pageID = try container.decode(UUID.self, forKey: .pageID)
        name = try container.decode(String.self, forKey: .name)
        viewport = try container.decode(DesignIRViewport.self, forKey: .viewport)
        root = try container.decode(String.self, forKey: .root)
        nodes = try container.decode([DesignIRNode].self, forKey: .nodes)
        colorTokens = try container.decodeIfPresent([DesignIRColorToken].self, forKey: .colorTokens) ?? []
        numberTokens = try container.decodeIfPresent([DesignIRNumberToken].self, forKey: .numberTokens) ?? []
        components = try container.decodeIfPresent([DesignIRComponent].self, forKey: .components) ?? []
    }
}

public struct DesignIRViewport: Equatable, Sendable, Codable {
    public let width: Double
    public let height: Double

    public init(width: Double, height: Double) {
        self.width = width
        self.height = height
    }
}

public enum DesignIRNodeKind: String, Equatable, Sendable, Codable {
    case frame
    case text
    case rect
    case instance
}

public struct DesignIRNode: Equatable, Sendable, Codable {
    public let key: String
    public let kind: DesignIRNodeKind
    public let name: String?
    public let layout: DesignIRLayout
    public let text: String?
    public let typography: DesignIRTypography?
    public let style: DesignIRStyle?
    public let interaction: DesignIRInteraction?
    public let instance: DesignIRInstanceReference?
    public let numberBindings: DesignIRNumberBindings?
    public let responsive: DesignIRResponsiveOverrides?
    public let children: [String]

    public init(
        key: String,
        kind: DesignIRNodeKind,
        name: String? = nil,
        layout: DesignIRLayout,
        text: String? = nil,
        typography: DesignIRTypography? = nil,
        style: DesignIRStyle? = nil,
        interaction: DesignIRInteraction? = nil,
        instance: DesignIRInstanceReference? = nil,
        numberBindings: DesignIRNumberBindings? = nil,
        responsive: DesignIRResponsiveOverrides? = nil,
        children: [String] = []
    ) {
        self.key = key
        self.kind = kind
        self.name = name
        self.layout = layout
        self.text = text
        self.typography = typography
        self.style = style
        self.interaction = interaction
        self.instance = instance
        self.numberBindings = numberBindings
        self.responsive = responsive
        self.children = children
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        key = try container.decode(String.self, forKey: .key)
        kind = try container.decode(DesignIRNodeKind.self, forKey: .kind)
        name = try container.decodeIfPresent(String.self, forKey: .name)
        layout = try container.decode(DesignIRLayout.self, forKey: .layout)
        text = try container.decodeIfPresent(String.self, forKey: .text)
        typography = try container.decodeIfPresent(DesignIRTypography.self, forKey: .typography)
        style = try container.decodeIfPresent(DesignIRStyle.self, forKey: .style)
        interaction = try container.decodeIfPresent(DesignIRInteraction.self, forKey: .interaction)
        instance = try container.decodeIfPresent(DesignIRInstanceReference.self, forKey: .instance)
        numberBindings = try container.decodeIfPresent(DesignIRNumberBindings.self, forKey: .numberBindings)
        responsive = try container.decodeIfPresent(DesignIRResponsiveOverrides.self, forKey: .responsive)
        children = try container.decodeIfPresent([String].self, forKey: .children) ?? []
    }
}

public struct DesignIRLayout: Equatable, Sendable, Codable {
    public let x: Double
    public let y: Double
    public let width: Double
    public let height: Double

    public init(x: Double, y: Double, width: Double, height: Double) {
        self.x = x
        self.y = y
        self.width = width
        self.height = height
    }
}

public struct DesignIRTypography: Equatable, Sendable, Codable {
    public let fontSize: Double?
    public let fontWeight: String?
    public let textAlign: String?
    public let fontFamily: String?

    public init(
        fontSize: Double? = nil,
        fontWeight: String? = nil,
        textAlign: String? = nil,
        fontFamily: String? = nil
    ) {
        self.fontSize = fontSize
        self.fontWeight = fontWeight
        self.textAlign = textAlign
        self.fontFamily = fontFamily
    }
}

public struct DesignIRStyle: Equatable, Sendable, Codable {
    public let fill: String?
    public let hoverFill: String?
    public let pressFill: String?
    public let transitionMs: Double?
    public let opacity: Double?
    public let stroke: String?
    public let strokeWidth: Double?
    public let cornerRadius: Double?

    public init(
        fill: String? = nil,
        hoverFill: String? = nil,
        pressFill: String? = nil,
        transitionMs: Double? = nil,
        opacity: Double? = nil,
        stroke: String? = nil,
        strokeWidth: Double? = nil,
        cornerRadius: Double? = nil
    ) {
        self.fill = fill
        self.hoverFill = hoverFill
        self.pressFill = pressFill
        self.transitionMs = transitionMs
        self.opacity = opacity
        self.stroke = stroke
        self.strokeWidth = strokeWidth
        self.cornerRadius = cornerRadius
    }
}

public struct DesignIRInteraction: Equatable, Sendable, Codable {
    public let linkURL: String?
    public let linkPageID: UUID?

    public init(linkURL: String? = nil, linkPageID: UUID? = nil) {
        self.linkURL = linkURL
        self.linkPageID = linkPageID
    }
}

public struct DesignIRInstanceReference: Equatable, Sendable, Codable {
    public let component: String
    public let variant: String?

    public init(component: String, variant: String? = nil) {
        self.component = component
        self.variant = variant
    }
}

public struct DesignIRNumberBindings: Equatable, Sendable, Codable {
    public let x: String?
    public let y: String?
    public let width: String?
    public let height: String?
    public let fontSize: String?
    public let cornerRadius: String?

    public init(
        x: String? = nil,
        y: String? = nil,
        width: String? = nil,
        height: String? = nil,
        fontSize: String? = nil,
        cornerRadius: String? = nil
    ) {
        self.x = x
        self.y = y
        self.width = width
        self.height = height
        self.fontSize = fontSize
        self.cornerRadius = cornerRadius
    }
}

public struct DesignIRResponsiveOverrides: Equatable, Sendable, Codable {
    public let compact: DesignIRLayout?
    public let regular: DesignIRLayout?

    public init(compact: DesignIRLayout? = nil, regular: DesignIRLayout? = nil) {
        self.compact = compact
        self.regular = regular
    }
}

public struct DesignIRColorToken: Equatable, Sendable, Codable {
    public let key: String
    public let name: String
    public let color: String

    public init(key: String, name: String, color: String) {
        self.key = key
        self.name = name
        self.color = color
    }
}

public struct DesignIRNumberToken: Equatable, Sendable, Codable {
    public let key: String
    public let name: String
    public let value: Double

    public init(key: String, name: String, value: Double) {
        self.key = key
        self.name = name
        self.value = value
    }
}

public struct DesignIRComponentVariant: Equatable, Sendable, Codable {
    public let key: String
    public let name: String
    public let root: String

    public init(key: String, name: String, root: String) {
        self.key = key
        self.name = name
        self.root = root
    }
}

public struct DesignIRComponent: Equatable, Sendable, Codable {
    public let key: String
    public let name: String
    public let root: String
    public let variants: [DesignIRComponentVariant]

    public init(
        key: String,
        name: String,
        root: String,
        variants: [DesignIRComponentVariant] = []
    ) {
        self.key = key
        self.name = name
        self.root = root
        self.variants = variants
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        key = try container.decode(String.self, forKey: .key)
        name = try container.decode(String.self, forKey: .name)
        root = try container.decode(String.self, forKey: .root)
        variants = try container.decodeIfPresent([DesignIRComponentVariant].self, forKey: .variants) ?? []
    }
}
