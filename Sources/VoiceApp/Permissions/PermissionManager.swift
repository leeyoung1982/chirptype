import AppKit
import AVFoundation
import ApplicationServices
import Foundation
import Observation

@MainActor
@Observable
final class PermissionManager {
    private(set) var microphoneGranted: Bool = false
    private(set) var microphoneDenied: Bool = false
    private(set) var accessibilityGranted: Bool = false

    var onAccessibilityGranted: (() -> Void)?

    private var pollTask: Task<Void, Never>?
    private var keepPollingWhileSettingsOpen = false

    init() {
        refresh()
    }

    func refresh() {
        let micStatus = AVCaptureDevice.authorizationStatus(for: .audio)
        microphoneGranted = (micStatus == .authorized)
        microphoneDenied = (micStatus == .denied || micStatus == .restricted)

        let wasAXGranted = accessibilityGranted
        let isAXNowGranted = AXIsProcessTrusted()
        accessibilityGranted = isAXNowGranted

        if !wasAXGranted && isAXNowGranted {
            onAccessibilityGranted?()
        }

        if isAXNowGranted && microphoneGranted && !keepPollingWhileSettingsOpen {
            stopPolling()
        }
    }

    func startPolling(settingsVisible: Bool = false) {
        if settingsVisible {
            keepPollingWhileSettingsOpen = true
        }
        guard pollTask == nil else { return }
        pollTask = Task { [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(nanoseconds: 1_500_000_000)
                guard !Task.isCancelled, let self else { break }
                self.refresh()
                if self.accessibilityGranted && !self.keepPollingWhileSettingsOpen {
                    self.pollTask = nil
                    break
                }
            }
        }
    }

    func setSettingsVisible(_ visible: Bool) {
        keepPollingWhileSettingsOpen = visible
        if visible {
            refresh()
            startPolling(settingsVisible: true)
        } else if accessibilityGranted {
            stopPolling()
        }
    }

    func stopPolling() {
        pollTask?.cancel()
        pollTask = nil
    }

    func requestMicrophone() async {
        let status = AVCaptureDevice.authorizationStatus(for: .audio)
        if status == .notDetermined {
            _ = await AVCaptureDevice.requestAccess(for: .audio)
            refresh()
        } else if status != .authorized {
            openMicrophoneSettings()
        }
    }

    func requestAccessibilityPrompt() {
        let options = ["AXTrustedCheckOptionPrompt": true] as CFDictionary
        _ = AXIsProcessTrustedWithOptions(options)
        refresh()
        startPolling(settingsVisible: keepPollingWhileSettingsOpen)
    }

    func openMicrophoneSettings() {
        guard let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Microphone") else {
            return
        }
        NSWorkspace.shared.open(url)
    }

    func openAccessibilitySettings() {
        guard let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility") else {
            return
        }
        NSWorkspace.shared.open(url)
        startPolling(settingsVisible: keepPollingWhileSettingsOpen)
    }
}
