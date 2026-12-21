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
        let url = base.appendingPathComponent("butea-voice-tests-\(UUID().uuidString)", isDirectory: true)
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
        updated.settings.glossaryText = "Butea Voice"
        try store.save(updated)

        let reloaded = store.load()
        XCTAssertEqual(reloaded.settings.asrConfig.baseURL, "https://example.invalid/v1")
        XCTAssertEqual(reloaded.settings.glossaryText, "Butea Voice")

        let exported = try store.exportSanitizedJSON(from: reloaded)
        let exportedString = String(data: exported, encoding: .utf8) ?? ""
        XCTAssertFalse(exportedString.contains("Bearer"))
        XCTAssertFalse(exportedString.contains("sk-"))

        let reimported = try store.importJSON(exported)
        XCTAssertEqual(reimported, reloaded)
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
