import Foundation

public final class OpenAITransformEngine: TransformEngine {
    private let session: URLSession

    public init(session: URLSession = .shared) {
        self.session = session
    }

    public func transform(_ request: TransformRequest) async throws -> String {
        guard request.config.isConfigured else {
            throw PipelineError.missingEndpoint("LLM")
        }

        let endpointURL = try EndpointURLResolver.chatCompletionsURL(from: request.config.baseURL)
        let systemPrompt = Self.buildSystemPrompt(
            mode: request.mode,
            glossaryText: request.glossaryText
        )
        let isTranslationMode = !request.mode.targetLanguage.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        // Wrap non-translation transcripts to prevent chat models from answering spoken questions.
        let userContent = isTranslationMode
            ? request.rawTranscript
            : "<transcript>\n\(request.rawTranscript)\n</transcript>"
        let model = request.config.model.trimmingCharacters(in: .whitespacesAndNewlines)

        let (data, httpResponse) = try await performChatRequest(
            endpointURL: endpointURL,
            model: model,
            systemPrompt: systemPrompt,
            userContent: userContent,
            config: request.config,
            apiKey: request.apiKey,
            disableThinking: request.config.disableThinking
        )

        let finalData: Data
        let finalResponse: HTTPURLResponse
        if request.config.disableThinking,
           httpResponse.statusCode == 400,
           Self.shouldRetryWithoutThinkingKwargs(responseData: data) {
            (finalData, finalResponse) = try await performChatRequest(
                endpointURL: endpointURL,
                model: model,
                systemPrompt: systemPrompt,
                userContent: userContent,
                config: request.config,
                apiKey: request.apiKey,
                disableThinking: false
            )
        } else {
            finalData = data
            finalResponse = httpResponse
        }

        guard (200...299).contains(finalResponse.statusCode) else {
            let text = String(data: finalData, encoding: .utf8) ?? ""
            throw PipelineError.httpError(statusCode: finalResponse.statusCode, body: text)
        }

        let decoded: ChatCompletionResponse
        do {
            decoded = try JSONDecoder().decode(ChatCompletionResponse.self, from: finalData)
        } catch {
            throw PipelineError.invalidResponse(error.localizedDescription)
        }

        guard let content = decoded.choices.first?.message.content else {
            throw PipelineError.emptyOutput("LLM")
        }

        let cleaned = Self.stripTranscriptTags(Self.stripReasoningBlocks(content))
            .trimmingCharacters(in: .whitespacesAndNewlines)

        guard !cleaned.isEmpty else {
            throw PipelineError.emptyOutput("LLM")
        }
        return cleaned
    }

    public func testConnection(config: EndpointConfig, apiKey: String?) async -> ConnectionCheckResult {
        await EndpointProbe.check(session: session, config: config, apiKey: apiKey)
    }

    public static func buildSystemPrompt(mode: VoiceMode, glossaryText: String) -> String {
        var sections: [String] = []
        let basePrompt = mode.systemPrompt.trimmingCharacters(in: .whitespacesAndNewlines)
        if !basePrompt.isEmpty {
            sections.append(basePrompt)
        }

        let targetLang = mode.targetLanguage.trimmingCharacters(in: .whitespacesAndNewlines)
        if !targetLang.isEmpty {
            sections.append("目标输出语言：\(targetLang)")
        }

        let glossaryTerms = glossaryText
            .components(separatedBy: CharacterSet.newlines.union(CharacterSet(charactersIn: ",，;；")))
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
        if !glossaryTerms.isEmpty {
            sections.append("专有名词与拼写词表（请优先保持这些准确写法）：\(glossaryTerms.joined(separator: ", "))")
        }

        sections.append("输出要求：仅返回最终处理后的纯文本，不要输出解释、前后缀、思考过程或 Markdown 代码块围栏。")
        return sections.joined(separator: "\n\n")
    }

    /// Removes `<think>...</think>` blocks emitted by reasoning models served behind
    /// OpenAI-compatible gateways.
    public static func stripReasoningBlocks(_ text: String) -> String {
        var result = text
        while let start = result.range(of: "<think>", options: .caseInsensitive),
              let end = result.range(of: "</think>", options: .caseInsensitive, range: start.upperBound..<result.endIndex) {
            result.removeSubrange(start.lowerBound..<end.upperBound)
        }
        return result
    }

    public static func stripTranscriptTags(_ text: String) -> String {
        text
            .replacingOccurrences(of: "<transcript>", with: "", options: .caseInsensitive)
            .replacingOccurrences(of: "</transcript>", with: "", options: .caseInsensitive)
    }

    private func performChatRequest(
        endpointURL: URL,
        model: String,
        systemPrompt: String,
        userContent: String,
        config: EndpointConfig,
        apiKey: String?,
        disableThinking: Bool
    ) async throws -> (Data, HTTPURLResponse) {
        let payload = ChatCompletionRequest(
            model: model,
            temperature: 0.1,
            messages: [
                ChatMessage(role: "system", content: systemPrompt),
                ChatMessage(role: "user", content: userContent)
            ],
            chat_template_kwargs: disableThinking ? ChatTemplateKwargs(enable_thinking: false) : nil
        )

        var urlRequest = URLRequest(url: endpointURL)
        urlRequest.httpMethod = "POST"
        urlRequest.timeoutInterval = max(5, config.timeoutSeconds)
        urlRequest.setValue("application/json", forHTTPHeaderField: "Content-Type")
        let trimmedKey = apiKey?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        if !trimmedKey.isEmpty {
            urlRequest.setValue("Bearer \(trimmedKey)", forHTTPHeaderField: "Authorization")
        }
        urlRequest.httpBody = try JSONEncoder().encode(payload)

        let data: Data
        let response: URLResponse
        do {
            (data, response) = try await session.data(for: urlRequest)
        } catch {
            throw PipelineError.network(error.localizedDescription)
        }

        guard let httpResponse = response as? HTTPURLResponse else {
            throw PipelineError.invalidResponse("非 HTTP 响应")
        }
        return (data, httpResponse)
    }

    private static func shouldRetryWithoutThinkingKwargs(responseData: Data) -> Bool {
        let body = (String(data: responseData, encoding: .utf8) ?? "").lowercased()
        return body.contains("chat_template_kwargs")
            || body.contains("enable_thinking")
            || body.contains("unrecognized")
            || body.contains("additional properties")
    }

    private struct ChatTemplateKwargs: Encodable {
        let enable_thinking: Bool
    }

    private struct ChatCompletionRequest: Encodable {
        let model: String
        let temperature: Double
        let messages: [ChatMessage]
        let chat_template_kwargs: ChatTemplateKwargs?
    }

    private struct ChatMessage: Codable {
        let role: String
        let content: String
    }

    private struct ChatCompletionResponse: Decodable {
        let choices: [Choice]

        struct Choice: Decodable {
            let message: ChatMessage
        }
    }
}
