import XCTest
@testable import VoiceCore

final class ConfigAndHistoryStoreTests: XCTestCase {
    private func makeTempDirectory() throws -> URL {
        let base: URL
        if let envTmp = ProcessInfo.processInfo.environment["TMPDIR"], !envTmp.isEmpty {
            base = URL(fileURLWithPath: envTmp, isDirectory: true)
        } else {
            base = FileManager.default.temporaryDirectory
        }
        let url = base.appendingPathComponent("chirptype-tests-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        return url
    }

    func testConfigStoreBootstrapsDefaultsAndRoundTripsWithoutSecrets() throws {
        let dir = try makeTempDirectory()
        defer { try? FileManager.default.removeItem(at: dir) }

        let store = ConfigStore(directoryURL: dir)
        let initial = store.load()
        XCTAssertEqual(initial.modes.count, 4)
        XCTAssertEqual(initial.settings.selectedModeID, VoiceMode.agentModeID)
        XCTAssertEqual(initial.settings.asrConfig.baseURL, "")
        XCTAssertEqual(initial.settings.defaultLLMConfig.baseURL, "")

        var updated = initial
        updated.settings.asrConfig.baseURL = "https://example.invalid/v1"
        updated.settings.asrConfig.model = "whisper-1"
        updated.settings.glossaryText = "ChirpType"
        try store.save(updated)

        let reloaded = store.load()
        XCTAssertEqual(reloaded.settings.asrConfig.baseURL, "https://example.invalid/v1")
        XCTAssertEqual(reloaded.settings.glossaryText, "ChirpType")

        let exported = try store.exportSanitizedJSON(from: reloaded)
        let exportedString = String(data: exported, encoding: .utf8) ?? ""
        XCTAssertFalse(exportedString.contains("Bearer"))
        XCTAssertFalse(exportedString.contains("sk-"))

        let reimported = try store.importJSON(exported)
        XCTAssertEqual(reimported, reloaded)
    }

    func testConfigStoreUpgradesLegacyV01AgentPromptAndDefaultsDisableThinking() throws {
        let dir = try makeTempDirectory()
        defer { try? FileManager.default.removeItem(at: dir) }

        let legacyJSON = """
        {
          "schemaVersion": 1,
          "settings": {
            "selectedModeID": "\(VoiceMode.agentModeID.uuidString)",
            "pttKey": "rightOption",
            "enableDoubleTapToggle": true,
            "globalOutputMode": "autoPaste",
            "clipboardRestoreDelayMs": 120,
            "hudPosition": "topCenter",
            "soundFeedbackEnabled": true,
            "maxToggleDurationSeconds": 120,
            "minRecordingDurationSeconds": 0.35,
            "asrConfig": {
              "baseURL": "https://example.invalid/v1",
              "model": "whisper-1",
              "keychainAccount": "asr.default"
            },
            "defaultLLMConfig": {
              "baseURL": "https://example.invalid/v1",
              "model": "qwen-test",
              "keychainAccount": "llm.default",
              "timeoutSeconds": 45
            },
            "glossaryText": "",
            "hasCompletedOnboarding": true
          },
          "modes": [
            {
              "id": "\(VoiceMode.agentModeID.uuidString)",
              "name": "Agent 指令",
              "icon": "terminal",
              "asrLanguage": "auto",
              "skipTransform": false,
              "targetLanguage": "",
              "systemPrompt": "\(VoiceMode.legacyV01AgentSystemPrompt)",
              "outputPolicy": "followGlobal"
            }
          ]
        }
        """
        let store = ConfigStore(directoryURL: dir)
        try Data(legacyJSON.utf8).write(to: store.fileURL)

        let loaded = store.load()
        XCTAssertTrue(loaded.settings.asrConfig.disableThinking)
        XCTAssertTrue(loaded.settings.defaultLLMConfig.disableThinking)
        XCTAssertEqual(loaded.modes[0].systemPrompt, VoiceMode.defaultAgentSystemPrompt)

        // Custom user prompt must NOT be overwritten.
        var customConfig = loaded
        customConfig.modes[0].systemPrompt = "My custom Agent prompt."
        try store.save(customConfig)
        XCTAssertEqual(store.load().modes[0].systemPrompt, "My custom Agent prompt.")
    }

    func testHistoryStoreCapsAtTwentyNewestFirst() throws {
        let dir = try makeTempDirectory()
        defer { try? FileManager.default.removeItem(at: dir) }

        let store = HistoryStore(directoryURL: dir, maxItems: 20)
        var current = store.load()

        for index in 1...25 {
            let item = HistoryItem(
                modeName: "Agent 指令",
                rawTranscript: "raw \(index)",
                finalText: "final \(index)",
                durationSeconds: 1.5,
                deliveryKind: .pasted
            )
            current = try store.append(item, to: current)
        }

        XCTAssertEqual(current.count, 20)
        XCTAssertEqual(current.first?.finalText, "final 25")
        XCTAssertEqual(current.last?.finalText, "final 6")

        let reloaded = store.load()
        XCTAssertEqual(reloaded.count, 20)
        XCTAssertEqual(reloaded.first?.finalText, "final 25")
    }
}
