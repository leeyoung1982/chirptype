import Foundation
import os
import XCTest
@testable import VoiceCore

private final class MockAudioProvider: AudioInputProvider, @unchecked Sendable {
    let rmsLevelStream: AsyncStream<Float>
    private let continuation: AsyncStream<Float>.Continuation
    var nextDuration: Double = 1.2
    var nextPeakRMS: Float = 0.4
    var nextDeviceName: String = "Test Mic"
    private let lock = OSAllocatedUnfairLock<(startCount: Int, cancelCount: Int)>(
        initialState: (0, 0)
    )

    var startCount: Int { lock.withLock { $0.startCount } }
    var cancelCount: Int { lock.withLock { $0.cancelCount } }

    init() {
        var cont: AsyncStream<Float>.Continuation!
        self.rmsLevelStream = AsyncStream { cont = $0 }
        self.continuation = cont
    }

    func availableDevices() -> [AudioDeviceDescriptor] { [] }

    func startCapture(preferredDeviceUID: String?) throws {
        lock.withLock { $0.startCount += 1 }
    }

    func stopCapture() throws -> CapturedAudio {
        CapturedAudio(
            wavData: Data("WAV".utf8),
            durationSeconds: nextDuration,
            peakRMS: nextPeakRMS,
            deviceName: nextDeviceName
        )
    }

    func cancelCapture() {
        lock.withLock { $0.cancelCount += 1 }
    }
}

private final class MockASREngine: ASREngine, @unchecked Sendable {
    var resultText: String = "你好世界"
    private let lock = OSAllocatedUnfairLock<ASRRequest?>(initialState: nil)
    var lastRequest: ASRRequest? { lock.withLock { $0 } }

    func transcribe(_ request: ASRRequest) async throws -> String {
        lock.withLock { $0 = request }
        return resultText
    }

    func testConnection(config: EndpointConfig, apiKey: String?) async -> ConnectionCheckResult {
        ConnectionCheckResult(ok: true, statusCode: 200, latencyMs: 10, message: "ok")
    }
}

private final class MockTransformEngine: TransformEngine, @unchecked Sendable {
    var resultText: String = "Transformed output"
    private let lock = OSAllocatedUnfairLock<TransformRequest?>(initialState: nil)
    var lastRequest: TransformRequest? { lock.withLock { $0 } }

    func transform(_ request: TransformRequest) async throws -> String {
        lock.withLock { $0 = request }
        return resultText
    }

    func testConnection(config: EndpointConfig, apiKey: String?) async -> ConnectionCheckResult {
        ConnectionCheckResult(ok: true, statusCode: 200, latencyMs: 12, message: "ok")
    }
}

@MainActor
private final class MockTextInjector: TextInjector {
    var nextResult: DeliveryKind = .pasted
    var deliveredTexts: [String] = []
    var lastPreferredMode: GlobalOutputMode?

    func deliver(text: String, preferredMode: GlobalOutputMode, restoreDelayMs: Int) async -> DeliveryKind {
        deliveredTexts.append(text)
        lastPreferredMode = preferredMode
        return nextResult
    }
}

@MainActor
final class VoiceSessionCoordinatorTests: XCTestCase {
    private func makeCoordinator() throws -> (
        VoiceSessionCoordinator,
        MockAudioProvider,
        MockASREngine,
        MockTransformEngine,
        MockTextInjector,
        InMemorySecretStore,
        URL
    ) {
        let base: URL
        if let envTmp = ProcessInfo.processInfo.environment["TMPDIR"], !envTmp.isEmpty {
            base = URL(fileURLWithPath: envTmp, isDirectory: true)
        } else {
            base = FileManager.default.temporaryDirectory
        }
        let tempDir = base
            .appendingPathComponent("butea-coord-tests-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: tempDir, withIntermediateDirectories: true)

        let audio = MockAudioProvider()
        let asr = MockASREngine()
        let llm = MockTransformEngine()
        let injector = MockTextInjector()
        let secrets = InMemorySecretStore(initialValues: [
            "asr.default": "asr-key",
            "llm.default": "llm-key"
        ])
        let configStore = ConfigStore(directoryURL: tempDir)
        let historyStore = HistoryStore(directoryURL: tempDir)

        let coordinator = VoiceSessionCoordinator(
            audioProvider: audio,
            asrEngine: asr,
            transformEngine: llm,
            textInjector: injector,
            secretStore: secrets,
            configStore: configStore,
            historyStore: historyStore
        )
        coordinator.settings.asrConfig.baseURL = "https://example.invalid/v1"
        coordinator.settings.asrConfig.model = "whisper-1"
        coordinator.settings.defaultLLMConfig.baseURL = "https://example.invalid/v1"
        coordinator.settings.defaultLLMConfig.model = "gpt-test"
        coordinator.settings.glossaryText = "ChirpType"
        coordinator.saveConfig()

        return (coordinator, audio, asr, llm, injector, secrets, tempDir)
    }

    func testFullPTTFlowTransformsDeliversAndStoresHistory() async throws {
        let (coordinator, audio, asr, llm, injector, _, dir) = try makeCoordinator()
        defer {
            coordinator.shutdown()
            try? FileManager.default.removeItem(at: dir)
        }

        await coordinator.handle(.begin(modeID: nil, kind: .ptt))
        XCTAssertTrue(coordinator.state.isRecording)
        XCTAssertEqual(audio.startCount, 1)

        await coordinator.handle(.end)
        XCTAssertTrue(asr.lastRequest?.prompt?.contains("规范标点") == true)
        XCTAssertTrue(asr.lastRequest?.prompt?.contains("ChirpType") == true)
        XCTAssertEqual(llm.lastRequest?.config.model, "gpt-test")
        XCTAssertEqual(injector.deliveredTexts, ["Transformed output"])
        XCTAssertEqual(coordinator.history.count, 1)
        XCTAssertEqual(coordinator.history[0].rawTranscript, "你好世界")
        XCTAssertEqual(coordinator.history[0].finalText, "Transformed output")
        XCTAssertEqual(coordinator.state, .completed(.pasted, preview: "Transformed output"))
    }

    func testShortPressIsSilentlyDiscarded() async throws {
        let (coordinator, audio, asr, llm, injector, _, dir) = try makeCoordinator()
        defer {
            coordinator.shutdown()
            try? FileManager.default.removeItem(at: dir)
        }

        audio.nextDuration = 0.2
        await coordinator.handle(.begin(modeID: nil, kind: .ptt))
        await coordinator.handle(.end)

        XCTAssertEqual(coordinator.state, .idle)
        XCTAssertNil(asr.lastRequest)
        XCTAssertNil(llm.lastRequest)
        XCTAssertTrue(injector.deliveredTexts.isEmpty)
        XCTAssertTrue(coordinator.history.isEmpty)
    }

    func testCancelReturnsToIdle() async throws {
        let (coordinator, audio, _, _, injector, _, dir) = try makeCoordinator()
        defer {
            coordinator.shutdown()
            try? FileManager.default.removeItem(at: dir)
        }

        await coordinator.handle(.begin(modeID: nil, kind: .ptt))
        await coordinator.handle(.cancel)

        XCTAssertEqual(audio.cancelCount, 1)
        XCTAssertEqual(coordinator.state, .idle)
        XCTAssertTrue(injector.deliveredTexts.isEmpty)
    }

    func testSkipTransformAndPerModeLLMOverrideAndASROnlyFallback() async throws {
        let (coordinator, _, asr, llm, injector, secrets, dir) = try makeCoordinator()
        defer {
            coordinator.shutdown()
            try? FileManager.default.removeItem(at: dir)
        }

        // 1. Verbatim mode skips LLM.
        coordinator.selectMode(VoiceMode.verbatimModeID)
        await coordinator.handle(.begin(modeID: nil, kind: .ptt))
        await coordinator.handle(.end)
        XCTAssertNil(llm.lastRequest)
        XCTAssertEqual(injector.deliveredTexts.last, asr.resultText)

        // 2. Per-mode LLM override takes precedence over global default LLM.
        if let idx = coordinator.modes.firstIndex(where: { $0.id == VoiceMode.multiLangModeID }) {
            let account = coordinator.modes[idx].llmOverride?.keychainAccount ?? "mode.override.llm"
            try secrets.save("override-key", account: account)
            coordinator.modes[idx].llmOverride = ModeLLMOverride(
                enabled: true,
                baseURL: "https://override.example.invalid/v1",
                model: "translator-model",
                keychainAccount: account
            )
            coordinator.selectMode(VoiceMode.multiLangModeID)
        }
        injector.nextResult = .copiedFallbackSecureInput
        await coordinator.handle(.begin(modeID: nil, kind: .ptt))
        await coordinator.handle(.end)
        XCTAssertEqual(llm.lastRequest?.config.baseURL, "https://override.example.invalid/v1")
        XCTAssertEqual(llm.lastRequest?.config.model, "translator-model")
        XCTAssertEqual(llm.lastRequest?.apiKey, "override-key")
        XCTAssertEqual(coordinator.state, .completed(.copiedFallbackSecureInput, preview: "Transformed output"))

        // 3. When default LLM URL is empty and mode has no override, raw transcript passes through cleanly.
        coordinator.settings.defaultLLMConfig.baseURL = ""
        coordinator.selectMode(VoiceMode.agentModeID)
        injector.nextResult = .copied
        await coordinator.handle(.begin(modeID: nil, kind: .ptt))
        await coordinator.handle(.end)
        XCTAssertEqual(injector.deliveredTexts.last, "你好世界")
        XCTAssertEqual(coordinator.state, .completed(.copied, preview: "你好世界"))
    }

    func testSilentCaptureFailsFastWithDeviceNameWithoutCallingASR() async throws {
        let (coordinator, audio, asr, _, injector, _, dir) = try makeCoordinator()
        defer {
            coordinator.shutdown()
            try? FileManager.default.removeItem(at: dir)
        }

        audio.nextPeakRMS = 0.0
        audio.nextDeviceName = "USB Audio Interface"
        await coordinator.handle(.begin(modeID: nil, kind: .ptt))
        await coordinator.handle(.end)

        XCTAssertNil(asr.lastRequest)
        XCTAssertTrue(injector.deliveredTexts.isEmpty)
        XCTAssertEqual(coordinator.state, .failed(message: "未检测到声音（麦克风：USB Audio Interface）"))
    }
}
