import Foundation

public struct AppBundleConfig: Codable, Equatable, Sendable {
    public var schemaVersion: Int
    public var settings: AppSettings
    public var modes: [VoiceMode]

    public init(
        schemaVersion: Int = 1,
        settings: AppSettings = AppSettings(),
        modes: [VoiceMode] = VoiceMode.builtInDefaults
    ) {
        self.schemaVersion = schemaVersion
        self.settings = settings
        self.modes = modes
    }
}

public final class ConfigStore: Sendable {
    public let directoryURL: URL
    public var fileURL: URL { directoryURL.appendingPathComponent("config.json") }

    public init(directoryURL: URL = ConfigStore.defaultDirectoryURL()) {
        self.directoryURL = directoryURL
    }

    public static func defaultDirectoryURL() -> URL {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first!
        return base.appendingPathComponent("ChirpType", isDirectory: true)
    }

    public func load() -> AppBundleConfig {
        guard let data = try? Data(contentsOf: fileURL),
              let decoded = try? makeDecoder().decode(AppBundleConfig.self, from: data) else {
            return AppBundleConfig()
        }
        return normalize(decoded)
    }

    public func save(_ config: AppBundleConfig) throws {
        let normalized = normalize(config)
        try FileManager.default.createDirectory(at: directoryURL, withIntermediateDirectories: true)
        let data = try makeEncoder().encode(normalized)
        try data.write(to: fileURL, options: .atomic)
    }

    public func exportSanitizedJSON(from config: AppBundleConfig) throws -> Data {
        let normalized = normalize(config)
        return try makeEncoder().encode(normalized)
    }

    public func importJSON(_ data: Data) throws -> AppBundleConfig {
        let decoded = try makeDecoder().decode(AppBundleConfig.self, from: data)
        return normalize(decoded)
    }

    private func normalize(_ config: AppBundleConfig) -> AppBundleConfig {
        var result = config
        if result.modes.isEmpty {
            result.modes = VoiceMode.builtInDefaults
        }
        for index in result.modes.indices where result.modes[index].id == VoiceMode.agentModeID {
            if result.modes[index].systemPrompt == VoiceMode.legacyV01AgentSystemPrompt {
                result.modes[index].systemPrompt = VoiceMode.defaultAgentSystemPrompt
            }
        }
        if !result.modes.contains(where: { $0.id == result.settings.selectedModeID }) {
            result.settings.selectedModeID = result.modes[0].id
        }
        result.settings.clipboardRestoreDelayMs = max(60, min(1000, result.settings.clipboardRestoreDelayMs))
        result.settings.maxToggleDurationSeconds = max(15, min(600, result.settings.maxToggleDurationSeconds))
        result.settings.minRecordingDurationSeconds = max(0.1, min(2.0, result.settings.minRecordingDurationSeconds))
        return result
    }

    private func makeEncoder() -> JSONEncoder {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        return encoder
    }

    private func makeDecoder() -> JSONDecoder {
        JSONDecoder()
    }
}
