import ServiceManagement
import SwiftUI
import VoiceCore

struct GeneralSettingsView: View {
    @Bindable var coordinator: VoiceSessionCoordinator
    let permissionManager: PermissionManager

    @State private var devices: [AudioDeviceDescriptor] = []
    @State private var launchAtLogin = SMAppService.mainApp.status == .enabled
    @State private var launchError: String?

    var body: some View {
        Form {
            Section("系统权限") {
                HStack {
                    Label(
                        permissionManager.microphoneGranted ? "麦克风：已授权" : "麦克风：未授权",
                        systemImage: permissionManager.microphoneGranted ? "checkmark.circle.fill" : "exclamationmark.triangle.fill"
                    )
                    .foregroundStyle(permissionManager.microphoneGranted ? .green : .orange)
                    Spacer()
                    if !permissionManager.microphoneGranted {
                        Button("去授权") {
                            Task { await permissionManager.requestMicrophone() }
                        }
                    }
                }

                HStack {
                    Label(
                        permissionManager.accessibilityGranted ? "辅助功能：已授权" : "辅助功能：未授权",
                        systemImage: permissionManager.accessibilityGranted ? "checkmark.circle.fill" : "exclamationmark.triangle.fill"
                    )
                    .foregroundStyle(permissionManager.accessibilityGranted ? .green : .orange)
                    Spacer()
                    if !permissionManager.accessibilityGranted {
                        Button("打开系统设置") {
                            permissionManager.openAccessibilitySettings()
                        }
                    }
                }
            }

            Section("触发热键") {
                Picker("按住说话（PTT）修饰键", selection: $coordinator.settings.pttKey) {
                    ForEach(PTTModifierKey.allCases) { key in
                        Text(key.displayName).tag(key)
                    }
                }
                .onChange(of: coordinator.settings.pttKey) { _, _ in
                    coordinator.saveConfig()
                }

                Toggle("启用双击 PTT 键锁录", isOn: $coordinator.settings.enableDoubleTapToggle)
                    .onChange(of: coordinator.settings.enableDoubleTapToggle) { _, _ in
                        coordinator.saveConfig()
                    }

                HStack {
                    Text("锁录（Toggle）快捷键")
                    Spacer()
                    HotKeyRecorderView(binding: Binding(
                        get: { coordinator.settings.toggleShortcut },
                        set: { newValue in
                            coordinator.settings.toggleShortcut = newValue
                            coordinator.saveConfig()
                        }
                    ))
                }

                Stepper(
                    "锁录最长时长：\(coordinator.settings.maxToggleDurationSeconds) 秒",
                    value: $coordinator.settings.maxToggleDurationSeconds,
                    in: 15...600,
                    step: 15
                )
                .onChange(of: coordinator.settings.maxToggleDurationSeconds) { _, _ in
                    coordinator.saveConfig()
                }
            }

            Section("音频输入") {
                HStack {
                    Picker("麦克风设备", selection: Binding<String>(
                        get: { coordinator.settings.selectedMicrophoneUID ?? "" },
                        set: { newValue in
                            coordinator.settings.selectedMicrophoneUID = newValue.isEmpty ? nil : newValue
                            coordinator.saveConfig()
                        }
                    )) {
                        Text("跟随系统默认输入").tag("")
                        ForEach(devices) { device in
                            Text(device.isDefault ? "\(device.name)（系统默认）" : device.name)
                                .tag(device.uid)
                        }
                    }
                    Button {
                        devices = coordinator.availableMicrophones()
                    } label: {
                        Image(systemName: "arrow.clockwise")
                    }
                    .help("刷新设备列表")
                }
            }

            Section("输出与界面") {
                Picker("默认输出方式", selection: $coordinator.settings.globalOutputMode) {
                    ForEach(GlobalOutputMode.allCases) { mode in
                        Text(mode.displayName).tag(mode)
                    }
                }
                .onChange(of: coordinator.settings.globalOutputMode) { _, _ in
                    coordinator.saveConfig()
                }

                VStack(alignment: .leading, spacing: 4) {
                    Text("剪贴板还原延迟：\(coordinator.settings.clipboardRestoreDelayMs) ms")
                    Slider(
                        value: Binding(
                            get: { Double(coordinator.settings.clipboardRestoreDelayMs) },
                            set: { coordinator.settings.clipboardRestoreDelayMs = Int($0.rounded()) }
                        ),
                        in: 60...400,
                        step: 20
                    ) { _ in
                        coordinator.saveConfig()
                    }
                }

                Picker("悬浮胶囊位置", selection: $coordinator.settings.hudPosition) {
                    ForEach(HUDPosition.allCases) { position in
                        Text(position.displayName).tag(position)
                    }
                }
                .onChange(of: coordinator.settings.hudPosition) { _, _ in
                    coordinator.saveConfig()
                }

                Toggle("启用轻提示音", isOn: $coordinator.settings.soundFeedbackEnabled)
                    .onChange(of: coordinator.settings.soundFeedbackEnabled) { _, _ in
                        coordinator.saveConfig()
                    }

                Toggle("登录时自动启动", isOn: Binding(
                    get: { launchAtLogin },
                    set: { enabled in updateLaunchAtLogin(enabled) }
                ))
                if let launchError {
                    Text(launchError)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
        }
        .formStyle(.grouped)
        .onAppear {
            permissionManager.refresh()
            devices = coordinator.availableMicrophones()
            launchAtLogin = (SMAppService.mainApp.status == .enabled)
        }
    }

    private func updateLaunchAtLogin(_ enabled: Bool) {
        launchError = nil
        do {
            if enabled {
                try SMAppService.mainApp.register()
            } else {
                try SMAppService.mainApp.unregister()
            }
            launchAtLogin = enabled
        } catch {
            launchAtLogin = (SMAppService.mainApp.status == .enabled)
            launchError = "需将 .app 放入「应用程序」目录后再开启自启（\(error.localizedDescription)）"
        }
    }
}
