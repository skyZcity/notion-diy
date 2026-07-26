import Foundation

public struct AIChatMessage: Equatable, Sendable {
    public enum Role: String, Equatable, Sendable {
        case system, user, assistant
    }

    public var role: Role
    public var content: String

    public init(role: Role, content: String) {
        self.role = role
        self.content = content
    }
}

public enum AIStreamEvent: Equatable, Sendable {
    case contentDelta(String)
    case toolCallDelta(ToolCallStreamDelta)
    case finished(StreamFinishInfo)
}

public struct AIProviderConfiguration: Equatable, Sendable {
    public var baseURL: URL
    public var model: String

    public init(baseURL: URL, model: String) {
        self.baseURL = baseURL
        self.model = model
    }
}

public enum AIProviderError: Error, Equatable, Sendable {
    case missingAPIKey
    case invalidConfiguration
    case httpStatus(Int, body: String?)
    case decoding
    case cancelled
    case transport(String)
    case unsupported
}

public struct AIToolCall: Equatable, Sendable {
    public var id: String
    public var name: String
    public var argumentsJSON: String

    public init(id: String, name: String, argumentsJSON: String) {
        self.id = id
        self.name = name
        self.argumentsJSON = argumentsJSON
    }
}

public enum AIToolCompletionResult: Equatable, Sendable {
    case message(String)
    case toolCalls([AIToolCall])
}

public struct AIToolDefinition: Equatable, Sendable {
    public var name: String
    public var description: String
    public var parametersJSONSchema: String

    public init(name: String, description: String, parametersJSONSchema: String) {
        self.name = name
        self.description = description
        self.parametersJSONSchema = parametersJSONSchema
    }

    public static let proposeBlockChangeSet = AIToolDefinition(
        name: "propose_block_changeset",
        description: "Propose structured block edits for the current page as a validated ChangeSet.",
        parametersJSONSchema: """
        {
          "type": "object",
          "properties": {
            "pageID": { "type": "string", "format": "uuid" },
            "operations": {
              "type": "array",
              "items": {
                "oneOf": [
                  {
                    "type": "object",
                    "properties": {
                      "type": { "const": "insertParagraph" },
                      "afterBlockID": { "type": ["string", "null"], "format": "uuid" },
                      "plain": { "type": "string" }
                    },
                    "required": ["type", "plain"]
                  },
                  {
                    "type": "object",
                    "properties": {
                      "type": { "const": "insertHeading" },
                      "level": { "type": "integer", "minimum": 1, "maximum": 3 },
                      "afterBlockID": { "type": ["string", "null"], "format": "uuid" },
                      "plain": { "type": "string" }
                    },
                    "required": ["type", "level", "plain"]
                  },
                  {
                    "type": "object",
                    "properties": {
                      "type": { "const": "updateBlockPlain" },
                      "blockID": { "type": "string", "format": "uuid" },
                      "plain": { "type": "string" }
                    },
                    "required": ["type", "blockID", "plain"]
                  }
                ]
              }
            }
          },
          "required": ["pageID", "operations"]
        }
        """
    )

    public static let proposeDesignDocument = AIToolDefinition(
        name: "propose_design_document",
        description: "Propose a full DesignDocument replacement or first design for the current page. Prefer this for editable designs. Pass document as a JSON object, not a string. Every node should include type: frame|text|rect|instance. Critical: any node with visible copy must use type text and put the string in text (do not omit type — missing type on text becomes a filled frame and looks like a black bar). Use round rect for pie/arc/circle shapes. Use type instance only when componentID references document.components; otherwise use frame/rect. For text also set fontSize, optional fontWeight (700/bold), textAlign (left|center|right), and fontFamily when needed.",
        parametersJSONSchema: """
        {
          "type": "object",
          "properties": {
            "pageID": { "type": "string", "format": "uuid" },
            "document": {
              "oneOf": [
                {
                  "type": "object",
                  "properties": {
                    "schemaVersion": { "type": "integer" },
                    "id": { "type": "string", "format": "uuid" },
                    "pageID": { "type": "string", "format": "uuid" },
                    "name": { "type": "string" },
                    "root": { "type": "object" }
                  },
                  "required": ["schemaVersion", "id", "pageID", "name", "root"]
                },
                { "type": "string", "description": "Escaped JSON string of the document object (avoid if possible)" }
              ]
            }
          },
          "required": ["pageID", "document"]
        }
        """
    )

    public static let proposeDesignHTML = AIToolDefinition(
        name: "propose_design_html",
        description: "Propose a visual HTML/CSS mockup for preview only. Use when a structured DesignDocument is not practical. The HTML is not editable in the inspector.",
        parametersJSONSchema: """
        {
          "type": "object",
          "properties": {
            "pageID": { "type": "string", "format": "uuid" },
            "name": { "type": "string" },
            "html": { "type": "string", "description": "Full HTML document or body fragment" }
          },
          "required": ["pageID", "html"]
        }
        """
    )
}

public protocol AIProvider: Sendable {
    func streamChat(
        messages: [AIChatMessage],
        configuration: AIProviderConfiguration,
        apiKey: String,
        tools: [AIToolDefinition]?,
        sessionLog: AIStreamSessionLog?
    ) -> AsyncThrowingStream<AIStreamEvent, Error>

    func completeWithTools(
        messages: [AIChatMessage],
        configuration: AIProviderConfiguration,
        apiKey: String,
        tools: [AIToolDefinition]
    ) async throws -> AIToolCompletionResult
}

public extension AIProvider {
    func completeWithTools(
        messages: [AIChatMessage],
        configuration: AIProviderConfiguration,
        apiKey: String,
        tools: [AIToolDefinition]
    ) async throws -> AIToolCompletionResult {
        throw AIProviderError.unsupported
    }
}
