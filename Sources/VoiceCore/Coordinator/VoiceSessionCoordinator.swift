import AppKit
import Foundation
import Observation

public enum SoundCue: Sendable {
    case start
    case stop
    case done
    case error
}

@MainActor
@Observable
public final class VoiceSessionCoordinator {
    public private(set) var state: SessionState = .idle
    public private(set) var rmsHistory: [Float] = Array(repeating: 0, count: 16)
    public var settings: AppSettings
    public var modes: [VoiceMode]
    public private(set) var history: [HistoryItem]

    public var onRecordingActiveChanged: ((Bool) -> Void)?
    public var onConfigurationChanged: (() -> Void)?
    public var onSoundCue: ((SoundCue) -> Void)?

    private let audioProvider: AudioInputProvider
    private let asrEngine: ASREngine
    private let transformEngine: TransformEngine
    private let textInjector: TextInjector
    public let secretStore: SecretStore
    private let configStore: ConfigStore
    private let historyStore: HistoryStore

    private var activeMode: VoiceMode?
    private var activeTriggerKind: TriggerKind = .ptt
    private var activeStartedAt: Date?
    private var rmsConsumerTask: Task<Void, Never>?
    private var watchdogTask: Task<Void, Never>?
    private var dismissTask: Task<Void, Never>?

    public init(
        audioProvider: AudioInputProvider,
        asrEngine: ASREngine,
        transformEngine: TransformEngine,
        textInjector: TextInjector,
        secretStore: SecretStore,
        configStore: ConfigStore,
        historyStore: HistoryStore
    ) {
        self.audioProvider = audioProvider
        self.asrEngine = asrEngine
        self.transformEngine = transformEngine
        self.textInjector = textInjector
        self.secretStore = secretStore
        self.configStore = configStore
        self.historyStore = historyStore

        let loadedConfig = configStore.load()
        self.settings = loadedConfig.settings
        self.modes = loadedConfig.modes
        self.history = historyStore.load()

        startRMSConsumer()
    }

    public func shutdown() {
        rmsConsumerTask?.cancel()
        watchdogTask?.cancel()
        dismissTask?.cancel()
        audioProvider.cancelCapture()
    }

    public var selectedMode: VoiceMode {
        modes.first(where: { $0.id == settings.selectedModeID }) ?? modes[0]
    }

    public var currentConfigBundle: AppBundleConfig {
        AppBundleConfig(settings: settings, modes: modes)
    }

    public func availableMicrophones() -> [AudioDeviceDescriptor] {
        audioProvider.availableDevices()
    }

    public func handle(_ event: TriggerEvent) async {
        switch event {
        case .begin(let modeID, let kind):
            beginRecording(modeID: modeID, kind: kind)
        case .upgradeToToggle:
            upgradeToToggle()
        case .toggle(let modeID):
            if state.isRecording {
                await finishRecording()
            } else {
                beginRecording(modeID: modeID, kind: .toggle)
            }
        case .end:
            if state.isRecording {
                await finishRecording()
            }
        case .cancel:
            if state.isRecording {
                cancelRecording()
            }
        }
    }

    public func selectMode(_ id: UUID) {
        guard modes.contains(where: { $0.id == id }) else { return }
        settings.selectedModeID = id
        saveConfig()
    }

    public func toggleGlobalOutputMode() {
        settings.globalOutputMode = settings.globalOutputMode == .autoPaste ? .clipboardOnly : .autoPaste
        saveConfig()
    }

    public func saveConfig() {
        try? configStore.save(currentConfigBundle)
        onConfigurationChanged?()
    }

    public func restoreDefaultModes() {
        modes = VoiceMode.builtInDefaults
        settings.selectedModeID = VoiceMode.agentModeID
        saveConfig()
    }

    public func exportSanitizedConfig() throws -> Data {
        try configStore.exportSanitizedJSON(from: currentConfigBundle)
    }

    public func importConfig(from data: Data) throws {
        let imported = try configStore.importJSON(data)
        settings = imported.settings
        modes = imported.modes
        saveConfig()
    }

    public func copyHistoryItem(_ item: HistoryItem) {
        ClipboardOnlyInjector.writePlainText(item.finalText, to: .general, markTransient: false)
    }

    public func deleteHistoryItem(id: UUID) {
        if let updated = try? historyStore.delete(id: id, from: history) {
            history = updated
        }
    }

    public func clearHistory() {
        try? historyStore.clear()
        history = []
    }

    public func testASRConnection() async -> ConnectionCheckResult {
        let apiKey = secretStore.read(account: settings.asrConfig.keychainAccount)
        return await asrEngine.testConnection(config: settings.asrConfig, apiKey: apiKey)
    }

    public func testLLMConnection(config: EndpointConfig) async -> ConnectionCheckResult {
        let apiKey = secretStore.read(account: config.keychainAccount)
        return await transformEngine.testConnection(config: config, apiKey: apiKey)
    }

    public func buildKeyboardTriggerConfig() -> KeyboardTriggerConfig {
        var modeShortcuts: [UUID: HotKeyBinding] = [:]
        for mode in modes {
            if let shortcut = mode.shortcut {
                modeShortcuts[mode.id] = shortcut
            }
        }
        return KeyboardTriggerConfig(
            pttKey: settings.pttKey,
            enableDoubleTapToggle: settings.enableDoubleTapToggle,
            toggleShortcut: settings.toggleShortcut,
            modeShortcuts: modeShortcuts
        )
    }

    private func beginRecording(modeID: UUID?, kind: TriggerKind) {
        guard !state.isBusy else { return }
        dismissTask?.cancel()

        guard settings.asrConfig.isConfigured else {
            presentFailure("请先在设置中配置 ASR 服务地址")
            return
        }

        let targetMode: VoiceMode
        if let modeID, let matched = modes.first(where: { $0.id == modeID }) {
            targetMode = matched
            settings.selectedModeID = matched.id
            saveConfig()
        } else {
            targetMode = selectedMode
        }

        do {
            try audioProvider.startCapture(preferredDeviceUID: settings.selectedMicrophoneUID)
        } catch {
            presentFailure(error.localizedDescription)
            return
        }

        let startedAt = Date()
        activeMode = targetMode
        activeTriggerKind = kind
        activeStartedAt = startedAt
        rmsHistory = Array(repeating: 0, count: 16)
        state = .recording(
            modeName: targetMode.name,
            modeIcon: targetMode.icon,
            triggerKind: kind,
            startedAt: startedAt
        )
        onRecordingActiveChanged?(true)
        emitSound(.start)

        if kind == .toggle {
            scheduleWatchdog()
        }
    }

    private func upgradeToToggle() {
        guard state.isRecording,
              activeTriggerKind == .ptt,
              let mode = activeMode,
              let startedAt = activeStartedAt else {
            return
        }
        activeTriggerKind = .toggle
        state = .recording(
            modeName: mode.name,
            modeIcon: mode.icon,
            triggerKind: .toggle,
            startedAt: startedAt
        )
        scheduleWatchdog()
    }

    private func cancelRecording() {
        watchdogTask?.cancel()
        audioProvider.cancelCapture()
        activeMode = nil
        activeStartedAt = nil
        rmsHistory = Array(repeating: 0, count: 16)
        state = .idle
        onRecordingActiveChanged?(false)
    }

    private func finishRecording() async {
        watchdogTask?.cancel()
        guard let mode = activeMode else { return }

        let captured: CapturedAudio
        do {
            captured = try audioProvider.stopCapture()
        } catch {
            activeMode = nil
            activeStartedAt = nil
            onRecordingActiveChanged?(false)
            presentFailure(error.localizedDescription)
            return
        }

        activeMode = nil
        activeStartedAt = nil
        onRecordingActiveChanged?(false)
        rmsHistory = Array(repeating: 0, count: 16)

        if captured.durationSeconds < settings.minRecordingDurationSeconds {
            state = .idle
            return
        }

        let deviceLabel = captured.deviceName.isEmpty ? "当前麦克风" : captured.deviceName
        if captured.peakRMS < 0.015 {
            presentFailure("未检测到声音（麦克风：\(deviceLabel)）")
            return
        }

        emitSound(.stop)
        state = .transcribing(modeName: mode.name)

        let rawTranscript: String
        do {
            let asrKey = secretStore.read(account: settings.asrConfig.keychainAccount)
            let asrPrompt = normalizedGlossaryPrompt(settings.glossaryText, language: mode.asrLanguage)
            let language = mode.asrLanguage.trimmingCharacters(in: .whitespacesAndNewlines)
            let request = ASRRequest(
                audioWAV: captured.wavData,
                language: (language.isEmpty || language.lowercased() == "auto") ? nil : language,
                prompt: asrPrompt,
                config: settings.asrConfig,
                apiKey: asrKey
            )
            rawTranscript = try await asrEngine.transcribe(request)
        } catch {
            if let pipelineError = error as? PipelineError, case .emptyOutput = pipelineError {
                presentFailure("未识别到语音（麦克风：\(deviceLabel)）")
            } else {
                presentFailure(error.localizedDescription)
            }
            return
        }

        var finalText = rawTranscript
        if !mode.skipTransform, let resolvedLLM = resolveLLMConfig(for: mode) {
            state = .transforming(modeName: mode.name)
            do {
                let llmKey = secretStore.read(account: resolvedLLM.keychainAccount)
                let request = TransformRequest(
                    rawTranscript: rawTranscript,
                    mode: mode,
                    glossaryText: settings.glossaryText,
                    config: resolvedLLM,
                    apiKey: llmKey
                )
                finalText = try await transformEngine.transform(request)
            } catch {
                presentFailure(error.localizedDescription)
                return
            }
        }

        state = .delivering
        let outputMode = resolveOutputMode(for: mode)
        let deliveryKind = await textInjector.deliver(
            text: finalText,
            preferredMode: outputMode,
            restoreDelayMs: settings.clipboardRestoreDelayMs
        )

        let entry = HistoryItem(
            modeName: mode.name,
            rawTranscript: rawTranscript,
            finalText: finalText,
            durationSeconds: captured.durationSeconds,
            deliveryKind: deliveryKind
        )
        if let updated = try? historyStore.append(entry, to: history) {
            history = updated
        }

        let preview = String(finalText.prefix(28))
        state = .completed(deliveryKind, preview: preview)
        emitSound(.done)

        let dismissDelay: TimeInterval = deliveryKind.isFallback ? 2.3 : 1.1
        scheduleDismiss(after: dismissDelay)
    }

    private func resolveLLMConfig(for mode: VoiceMode) -> EndpointConfig? {
        if let overrideConfig = mode.llmOverride?.asEndpointConfig {
            return overrideConfig
        }
        return settings.defaultLLMConfig.isConfigured ? settings.defaultLLMConfig : nil
    }

    private func resolveOutputMode(for mode: VoiceMode) -> GlobalOutputMode {
        switch mode.outputPolicy {
        case .followGlobal:
            return settings.globalOutputMode
        case .autoPaste:
            return .autoPaste
        case .clipboardOnly:
            return .clipboardOnly
        }
    }

    private func normalizedGlossaryPrompt(_ glossary: String, language: String) -> String? {
        let terms = glossary
            .components(separatedBy: CharacterSet.newlines.union(CharacterSet(charactersIn: ",，;；")))
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
        let normalizedLanguage = language.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        let shouldHintChinesePunctuation =
            normalizedLanguage.isEmpty || normalizedLanguage == "auto" || normalizedLanguage.hasPrefix("zh")

        if shouldHintChinesePunctuation {
            let baseHint = "以下是中文与英文混说的口语转写，请使用规范标点。"
            guard !terms.isEmpty else { return baseHint }
            return "\(baseHint) 常用词表：\(terms.joined(separator: "、"))。"
        }

        guard !terms.isEmpty else { return nil }
        return terms.joined(separator: ", ")
    }

    private func presentFailure(_ message: String) {
        state = .failed(message: message)
        emitSound(.error)
        scheduleDismiss(after: 2.8)
    }

    private func emitSound(_ cue: SoundCue) {
        guard settings.soundFeedbackEnabled else { return }
        onSoundCue?(cue)
    }

    private func scheduleWatchdog() {
        watchdogTask?.cancel()
        let timeoutSeconds = max(15, settings.maxToggleDurationSeconds)
        watchdogTask = Task { [weak self] in
            try? await Task.sleep(nanoseconds: UInt64(timeoutSeconds) * 1_000_000_000)
            guard !Task.isCancelled else { return }
            guard let self, self.state.isRecording, self.activeTriggerKind == .toggle else { return }
            await self.finishRecording()
        }
    }

    private func scheduleDismiss(after seconds: TimeInterval) {
        dismissTask?.cancel()
        dismissTask = Task { [weak self] in
            try? await Task.sleep(nanoseconds: UInt64(seconds * 1_000_000_000))
            guard !Task.isCancelled else { return }
            guard let self, !self.state.isBusy else { return }
            self.state = .idle
        }
    }

    private func startRMSConsumer() {
        let stream = audioProvider.rmsLevelStream
        rmsConsumerTask = Task { [weak self] in
            for await level in stream {
                guard !Task.isCancelled else { break }
                guard let self, self.state.isRecording else { continue }
                self.rmsHistory.removeFirst()
                self.rmsHistory.append(level)
            }
        }
    }
}
