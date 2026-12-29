import Foundation

public struct EndpointConfig: Codable, Equatable, Sendable {
    public var baseURL: String
    public var model: String
    public var keychainAccount: String
    public var timeoutSeconds: Double
    public var disableThinking: Bool

    public init(
        baseURL: String = "",
        model: String = "",
        keychainAccount: String,
        timeoutSeconds: Double = 30,
        disableThinking: Bool = true
    ) {
        self.baseURL = baseURL
        self.model = model
        self.keychainAccount = keychainAccount
        self.timeoutSeconds = timeoutSeconds
        self.disableThinking = disableThinking
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.baseURL = try container.decode(String.self, forKey: .baseURL)
        self.model = try container.decode(String.self, forKey: .model)
        self.keychainAccount = try container.decode(String.self, forKey: .keychainAccount)
        self.timeoutSeconds = try container.decodeIfPresent(Double.self, forKey: .timeoutSeconds) ?? 30
        self.disableThinking = try container.decodeIfPresent(Bool.self, forKey: .disableThinking) ?? true
    }

    public var isConfigured: Bool {
        !baseURL.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }
}

public enum EndpointURLError: LocalizedError, Equatable, Sendable {
    case emptyBaseURL
    case invalidBaseURL(String)

    public var errorDescription: String? {
        switch self {
        case .emptyBaseURL:
            return "未配置服务地址（Base URL）"
        case .invalidBaseURL(let value):
            return "无效的服务地址：\(value)"
        }
    }
}

public enum EndpointURLResolver {
    public static func asrURL(from rawBaseURL: String) throws -> URL {
        try resolve(rawBaseURL: rawBaseURL, endpointSuffix: "/audio/transcriptions")
    }

    public static func chatCompletionsURL(from rawBaseURL: String) throws -> URL {
        try resolve(rawBaseURL: rawBaseURL, endpointSuffix: "/chat/completions")
    }

    public static func probeURLs(from rawBaseURL: String) -> [URL] {
        guard let normalized = try? normalizedBase(from: rawBaseURL) else {
            return []
        }

        var stripped = normalized
        for suffix in ["/audio/transcriptions", "/chat/completions"] {
            if stripped.lowercased().hasSuffix(suffix) {
                stripped = String(stripped.dropLast(suffix.count))
                break
            }
        }
        stripped = trimTrailingSlashes(stripped)

        let v1Base = stripped.lowercased().hasSuffix("/v1") ? stripped : stripped + "/v1"
        let rootBase = stripped.lowercased().hasSuffix("/v1")
            ? trimTrailingSlashes(String(stripped.dropLast(3)))
            : stripped

        var urls: [URL] = []
        if let modelsURL = validURL(v1Base + "/models") {
            urls.append(modelsURL)
        }
        if let healthURL = validURL(rootBase + "/health") {
            urls.append(healthURL)
        }
        return urls
    }

    private static func resolve(rawBaseURL: String, endpointSuffix: String) throws -> URL {
        let base = try normalizedBase(from: rawBaseURL)
        let lower = base.lowercased()

        let finalString: String
        if lower.hasSuffix(endpointSuffix.lowercased()) {
            finalString = base
        } else if lower.hasSuffix("/v1") {
            finalString = base + endpointSuffix
        } else {
            finalString = base + "/v1" + endpointSuffix
        }

        guard let url = validURL(finalString) else {
            throw EndpointURLError.invalidBaseURL(rawBaseURL)
        }
        return url
    }

    private static func normalizedBase(from rawBaseURL: String) throws -> String {
        let trimmed = trimTrailingSlashes(rawBaseURL.trimmingCharacters(in: .whitespacesAndNewlines))
        guard !trimmed.isEmpty else {
            throw EndpointURLError.emptyBaseURL
        }
        guard let url = validURL(trimmed), url.host != nil else {
            throw EndpointURLError.invalidBaseURL(rawBaseURL)
        }
        return trimmed
    }

    private static func validURL(_ string: String) -> URL? {
        guard let components = URLComponents(string: string),
              let scheme = components.scheme?.lowercased(),
              scheme == "http" || scheme == "https",
              let host = components.host,
              !host.isEmpty else {
            return nil
        }
        return components.url
    }

    private static func trimTrailingSlashes(_ value: String) -> String {
        var result = value
        while result.hasSuffix("/") {
            result.removeLast()
        }
        return result
    }
}
