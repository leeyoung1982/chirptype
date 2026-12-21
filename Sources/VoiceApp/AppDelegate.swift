import AppKit
import Foundation
import VoiceCore

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    private var coordinator: VoiceSessionCoordinator!
    private var triggerSource: KeyboardTriggerSource!
    private var permissionManager: PermissionManager!
    private var soundFeedback: SoundFeedback!
    private var hudController: HUDController!
    private var statusBarController: StatusBarController!
    private var settingsWindowController: SettingsWindowController!
    private var triggerTask: Task<Void, Never>?

    func applicationDidFinishLaunching(_ notification: Notification) {
        let secretStore = KeychainStore()
        let configStore = ConfigStore()
        let historyStore = HistoryStore()
        let audioProvider = AVAudioEngineProvider()
        let asrEngine = OpenAIASREngine()
        let transformEngine = OpenAITransformEngine()
        let textInjector = AccessibilityInjector()

        coordinator = VoiceSessionCoordinator(
            audioProvider: audioProvider,
            asrEngine: asrEngine,
            transformEngine: transformEngine,
            textInjector: textInjector,
            secretStore: secretStore,
            configStore: configStore,
            historyStore: historyStore
        )

        permissionManager = PermissionManager()
        soundFeedback = SoundFeedback()
        triggerSource = KeyboardTriggerSource(config: coordinator.buildKeyboardTriggerConfig())

        coordinator.onRecordingActiveChanged = { [weak self] active in
            self?.triggerSource.isRecordingActive = active
        }
        coordinator.onConfigurationChanged = { [weak self] in
            guard let self else { return }
            self.triggerSource.updateConfiguration(self.coordinator.buildKeyboardTriggerConfig())
        }
        coordinator.onSoundCue = { [weak self] cue in
            self?.soundFeedback.play(cue)
        }

        hudController = HUDController(coordinator: coordinator)
        settingsWindowController = SettingsWindowController(
            coordinator: coordinator,
            permissionManager: permissionManager
        )
        statusBarController = StatusBarController(
            coordinator: coordinator,
            permissionManager: permissionManager,
            onOpenSettings: { [weak self] in
                self?.settingsWindowController.showSettings(tab: .general)
            },
            onOpenHistory: { [weak self] in
                self?.settingsWindowController.showSettings(tab: .history)
            }
        )

        startTriggerConsumer()

        permissionManager.onAccessibilityGranted = { [weak self] in
            guard let self else { return }
            _ = self.triggerSource.start()
        }

        if permissionManager.accessibilityGranted {
            _ = triggerSource.start()
        } else {
            // Gently monitor until user enables Accessibility so global hotkeys activate without restart.
            permissionManager.startPolling()
        }

        if !coordinator.settings.hasCompletedOnboarding || !coordinator.settings.asrConfig.isConfigured {
            settingsWindowController.showOnboarding()
        }
    }

    func applicationWillTerminate(_ notification: Notification) {
        triggerTask?.cancel()
        triggerSource?.stop()
        permissionManager?.stopPolling()
        coordinator?.shutdown()
    }

    private func startTriggerConsumer() {
        let stream = triggerSource.events
        triggerTask = Task { [weak self] in
            for await event in stream {
                guard !Task.isCancelled, let self else { break }
                await self.coordinator.handle(event)
            }
        }
    }
}
