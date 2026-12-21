import Foundation

public final class OpenAIASREngine: ASREngine {
    private let session: URLSession

    public init(session: URLSession = .shared) {
        self.session = session
    }

    public func transcribe(_ request: ASRRequest) async throws -> String {
        guard request.config.isConfigured else {
            throw PipelineError.missingEndpoint("ASR")
        }

        let endpointURL = try EndpointURLResolver.asrURL(from: request.config.baseURL)
        let boundary = "ButeaVoice-\(UUID().uuidString)"
        let body = buildMultipartBody(request: request, boundary: boundary)

        var urlRequest = URLRequest(url: endpointURL)
        urlRequest.httpMethod = "POST"
        urlRequest.timeoutInterval = max(5, request.config.timeoutSeconds)
        urlRequest.setValue(
            "multipart/form-data; boundary=\(boundary)",
            forHTTPHeaderField: "Content-Type"
        )
        let trimmedKey = request.apiKey?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        if !trimmedKey.isEmpty {
            urlRequest.setValue("Bearer \(trimmedKey)", forHTTPHeaderField: "Authorization")
        }
        urlRequest.httpBody = body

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

        guard (200...299).contains(httpResponse.statusCode) else {
            let text = String(data: data, encoding: .utf8) ?? ""
            throw PipelineError.httpError(statusCode: httpResponse.statusCode, body: text)
        }

        let transcript = parseTranscript(from: data)
            .trimmingCharacters(in: .whitespacesAndNewlines)

        guard !transcript.isEmpty else {
            throw PipelineError.emptyOutput("ASR")
        }
        return transcript
    }

    public func testConnection(config: EndpointConfig, apiKey: String?) async -> ConnectionCheckResult {
        await EndpointProbe.check(session: session, config: config, apiKey: apiKey)
    }

    private func buildMultipartBody(request: ASRRequest, boundary: String) -> Data {
        var body = Data()

        func appendField(name: String, value: String) {
            body.append(Data("--\(boundary)\r\n".utf8))
            body.append(Data("Content-Disposition: form-data; name=\"\(name)\"\r\n\r\n".utf8))
            body.append(Data("\(value)\r\n".utf8))
        }

        let model = request.config.model.trimmingCharacters(in: .whitespacesAndNewlines)
        if !model.isEmpty {
            appendField(name: "model", value: model)
        }

        appendField(name: "response_format", value: "json")

        if let language = request.language?.trimmingCharacters(in: .whitespacesAndNewlines),
           !language.isEmpty,
           language.lowercased() != "auto" {
            appendField(name: "language", value: language)
        }

        if let prompt = request.prompt?.trimmingCharacters(in: .whitespacesAndNewlines),
           !prompt.isEmpty {
            appendField(name: "prompt", value: prompt)
        }

        body.append(Data("--\(boundary)\r\n".utf8))
        body.append(
            Data("Content-Disposition: form-data; name=\"file\"; filename=\"audio.wav\"\r\n".utf8)
        )
        body.append(Data("Content-Type: audio/wav\r\n\r\n".utf8))
        body.append(request.audioWAV)
        body.append(Data("\r\n".utf8))
        body.append(Data("--\(boundary)--\r\n".utf8))

        return body
    }

    private func parseTranscript(from data: Data) -> String {
        if let json = try? JSONDecoder().decode(TranscriptionResponse.self, from: data),
           let text = json.text {
            return text
        }
        return String(data: data, encoding: .utf8) ?? ""
    }

    private struct TranscriptionResponse: Decodable {
        let text: String?
    }
}
