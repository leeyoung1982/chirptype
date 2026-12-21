import AppKit
import Observation
import VoiceCore

@MainActor
final class StatusBarController: NSObject, NSMenuDelegate {
    private let statusItem: NSStatusItem
    private let coordinator: VoiceSessionCoordinator
    private let permissionManager: PermissionManager
    private let onOpenSettings: () -> Void
    private let onOpenHistory: () -> Void

    init(
        coordinator: VoiceSessionCoordinator,
        permissionManager: PermissionManager,
        onOpenSettings: @escaping () -> Void,
        onOpenHistory: @escaping () -> Void
    ) {
        self.statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        self.coordinator = coordinator
        self.permissionManager = permissionManager
        self.onOpenSettings = onOpenSettings
        self.onOpenHistory = onOpenHistory
        super.init()

        let menu = NSMenu()
        menu.delegate = self
        statusItem.menu = menu

        updateIcon()
        observeState()
    }

    func menuNeedsUpdate(_ menu: NSMenu) {
        menu.removeAllItems()
        permissionManager.refresh()

        let statusTitle = "当前模式：\(coordinator.selectedMode.name)"
        let headerItem = NSMenuItem(title: statusTitle, action: nil, keyEquivalent: "")
        headerItem.isEnabled = false
        menu.addItem(headerItem)

        if !permissionManager.microphoneGranted || !permissionManager.accessibilityGranted {
            var missing: [String] = []
            if !permissionManager.microphoneGranted { missing.append("麦克风") }
            if !permissionManager.accessibilityGranted { missing.append("辅助功能") }
            let warnItem = NSMenuItem(
                title: "需授权：\(missing.joined(separator: "、"))（点击去设置）",
                action: #selector(openSettingsAction),
                keyEquivalent: ""
            )
            warnItem.target = self
            menu.addItem(warnItem)
        }

        if !coordinator.settings.asrConfig.isConfigured {
            let asrWarn = NSMenuItem(
                title: "未配置 ASR 端点（点击设置）",
                action: #selector(openSettingsAction),
                keyEquivalent: ""
            )
            asrWarn.target = self
            menu.addItem(asrWarn)
        }

        menu.addItem(.separator())

        let modeHeader = NSMenuItem(title: "切换模式", action: nil, keyEquivalent: "")
        modeHeader.isEnabled = false
        menu.addItem(modeHeader)

        for mode in coordinator.modes {
            let item = NSMenuItem(
                title: mode.name,
                action: #selector(selectModeAction(_:)),
                keyEquivalent: ""
            )
            item.target = self
            item.representedObject = mode.id
            item.state = mode.id == coordinator.settings.selectedModeID ? .on : .off
            menu.addItem(item)
        }

        menu.addItem(.separator())

        let outputTitle = coordinator.settings.globalOutputMode == .autoPaste
            ? "输出：无损自动粘贴（点击改为仅剪贴板）"
            : "输出：仅写入剪贴板（点击改为自动粘贴）"
        let outputItem = NSMenuItem(
            title: outputTitle,
            action: #selector(toggleOutputModeAction),
            keyEquivalent: ""
        )
        outputItem.target = self
        menu.addItem(outputItem)

        menu.addItem(.separator())

        let recentHistory = Array(coordinator.history.prefix(5))
        if !recentHistory.isEmpty {
            let histHeader = NSMenuItem(title: "最近转写（点击复制）", action: nil, keyEquivalent: "")
            histHeader.isEnabled = false
            menu.addItem(histHeader)

            for entry in recentHistory {
                let singleLine = entry.finalText
                    .replacingOccurrences(of: "\n", with: " ")
                    .trimmingCharacters(in: .whitespacesAndNewlines)
                let preview = singleLine.count > 28
                    ? String(singleLine.prefix(28)) + "..."
                    : singleLine
                let item = NSMenuItem(
                    title: preview,
                    action: #selector(copyHistoryAction(_:)),
                    keyEquivalent: ""
                )
                item.target = self
                item.representedObject = entry.id
                menu.addItem(item)
            }
            let moreHistory = NSMenuItem(
                title: "查看全部历史...",
                action: #selector(openHistoryAction),
                keyEquivalent: ""
            )
            moreHistory.target = self
            menu.addItem(moreHistory)
            menu.addItem(.separator())
        }

        let settingsItem = NSMenuItem(
            title: "打开设置与历史...",
            action: #selector(openSettingsAction),
            keyEquivalent: ","
        )
        settingsItem.target = self
        menu.addItem(settingsItem)

        let quitItem = NSMenuItem(
            title: "退出 Butea Voice",
            action: #selector(quitAction),
            keyEquivalent: "q"
        )
        quitItem.target = self
        menu.addItem(quitItem)
    }

    private func observeState() {
        withObservationTracking {
            _ = coordinator.state
        } onChange: { [weak self] in
            Task { @MainActor [weak self] in
                guard let self else { return }
                self.updateIcon()
                self.observeState()
            }
        }
    }

    private func updateIcon() {
        guard let button = statusItem.button else { return }
        let symbolName: String
        switch coordinator.state {
        case .recording:
            symbolName = "record.circle.fill"
        case .transcribing, .transforming, .delivering:
            symbolName = "ellipsis.circle"
        case .idle, .completed, .failed:
            symbolName = "waveform"
        }

        let image = NSImage(systemSymbolName: symbolName, accessibilityDescription: "Butea Voice")
        image?.isTemplate = !coordinator.state.isRecording
        button.image = image
        if coordinator.state.isRecording {
            button.contentTintColor = .systemRed
        } else {
            button.contentTintColor = nil
        }
    }

    @objc private func selectModeAction(_ sender: NSMenuItem) {
        if let modeID = sender.representedObject as? UUID {
            coordinator.selectMode(modeID)
        }
    }

    @objc private func toggleOutputModeAction() {
        coordinator.toggleGlobalOutputMode()
    }

    @objc private func copyHistoryAction(_ sender: NSMenuItem) {
        guard let id = sender.representedObject as? UUID,
              let item = coordinator.history.first(where: { $0.id == id }) else {
            return
        }
        coordinator.copyHistoryItem(item)
    }

    @objc private func openSettingsAction() {
        onOpenSettings()
    }

    @objc private func openHistoryAction() {
        onOpenHistory()
    }

    @objc private func quitAction() {
        NSApp.terminate(nil)
    }
}
