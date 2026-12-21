import Foundation

public struct TransformRequest: Sendable {
    public let rawTranscript: String
    public let mode: VoiceMode
    public let glossaryText: String
    public let config: EndpointConfig
    public let apiKey: String?

    public init(
        rawTranscript: String,
        mode: VoiceMode,
        glossaryText: String = "",
        config: EndpointConfig,
        apiKey: String? = nil
    ) {
        self.rawTranscript = rawTranscript
        self.mode = mode
        self.glossaryText = glossaryText
        self.config = config
        self.apiKey = apiKey
    }
}

public protocol TransformEngine: Sendable {
    func transform(_ request: TransformRequest) async throws -> String
    func testConnection(config: EndpointConfig, apiKey: String?) async -> ConnectionCheckResult
}
