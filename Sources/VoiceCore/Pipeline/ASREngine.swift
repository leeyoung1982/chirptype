import Foundation

public struct ConnectionCheckResult: Equatable, Sendable {
    public let ok: Bool
    public let statusCode: Int?
    public let latencyMs: Int
    public let message: String

    public init(ok: Bool, statusCode: Int?, latencyMs: Int, message: String) {
        self.ok = ok
        self.statusCode = statusCode
        self.latencyMs = latencyMs
        self.message = message
    }
}

public enum PipelineError: LocalizedError, Equatable, Sendable {
    case missingEndpoint(String)
    case httpError(statusCode: Int, body: String)
    case invalidResponse(String)
    case emptyOutput(String)
    case network(String)

    public var errorDescription: String? {
        switch self {
        case .missingEndpoint(let label):
            return "未配置 \(label) 服务地址"
        case .httpError(let statusCode, let body):
            let trimmed = body.trimmingCharacters(in: .whitespacesAndNewlines)
            if trimmed.isEmpty {
                return "服务返回 HTTP \(statusCode)"
            }
            let snippet = String(trimmed.prefix(120))
            return "HTTP \(statusCode)：\(snippet)"
        case .invalidResponse(let message):
            return "响应解析失败：\(message)"
        case .emptyOutput(let stage):
            return "\(stage) 返回为空"
        case .network(let message):
            return "网络请求失败：\(message)"
        }
    }
}

public struct ASRRequest: Sendable {
    public let audioWAV: Data
    public let language: String?
    public let prompt: String?
    public let config: EndpointConfig
    public let apiKey: String?

    public init(
        audioWAV: Data,
        language: String? = nil,
        prompt: String? = nil,
        config: EndpointConfig,
        apiKey: String? = nil
    ) {
        self.audioWAV = audioWAV
        self.language = language
        self.prompt = prompt
        self.config = config
        self.apiKey = apiKey
    }
}

public protocol ASREngine: Sendable {
    func transcribe(_ request: ASRRequest) async throws -> String
    func testConnection(config: EndpointConfig, apiKey: String?) async -> ConnectionCheckResult
}

enum EndpointProbe {
    static func check(
        session: URLSession,
        config: EndpointConfig,
        apiKey: String?
    ) async -> ConnectionCheckResult {
        let urls = EndpointURLResolver.probeURLs(from: config.baseURL)
        guard !urls.isEmpty else {
            return ConnectionCheckResult(
                ok: false,
                statusCode: nil,
                latencyMs: 0,
                message: "请先填写有效的 http/https Base URL"
            )
        }

        let trimmedKey = apiKey?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        var lastError = "无法连接到服务"
        var lastStatus: Int?
        var lastLatency = 0

        for url in urls {
            var request = URLRequest(url: url)
            request.httpMethod = "GET"
            request.timeoutInterval = 8
            if !trimmedKey.isEmpty {
                request.setValue("Bearer \(trimmedKey)", forHTTPHeaderField: "Authorization")
            }

            let start = Date()
            do {
                let (_, response) = try await session.data(for: request)
                let latencyMs = Int((Date().timeIntervalSince(start) * 1000).rounded())
                let statusCode = (response as? HTTPURLResponse)?.statusCode ?? 0
                lastStatus = statusCode
                lastLatency = latencyMs

                if (200...299).contains(statusCode) {
                    return ConnectionCheckResult(
                        ok: true,
                        statusCode: statusCode,
                        latencyMs: latencyMs,
                        message: "连接成功（\(url.path)，HTTP \(statusCode)，\(latencyMs) ms）"
                    )
                }
                lastError = "服务响应 HTTP \(statusCode)（\(url.path)）"
            } catch {
                lastLatency = Int((Date().timeIntervalSince(start) * 1000).rounded())
                lastError = error.localizedDescription
            }
        }

        return ConnectionCheckResult(
            ok: false,
            statusCode: lastStatus,
            latencyMs: lastLatency,
            message: lastError
        )
    }
}
