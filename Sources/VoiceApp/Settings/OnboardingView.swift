import AppKit
import SwiftUI
import VoiceCore

struct OnboardingView: View {
    let coordinator: VoiceSessionCoordinator
    let permissionManager: PermissionManager
    let onFinish: () -> Void

    @State private var asrBaseURL: String = ""
    @State private var asrModel: String = ""
    @State private var asrAPIKey: String = ""
    @State private var checkMessage: String = ""
    @State private var checkOK: Bool = false
    @State private var isChecking = false

    var body: some View {
        VStack(spacing: 0) {
            VStack(alignment: .leading, spacing: 20) {
                VStack(alignment: .leading, spacing: 6) {
                    HStack(spacing: 8) {
                        Image(nsImage: NSApp.applicationIconImage)
                            .resizable()
                            .interpolation(.high)
                            .frame(width: 38, height: 38)
                        Text("欢迎使用 ChirpType")
                            .font(.title2.bold())
                    }
                Text("极轻原生 macOS 语音输入层：先完成两项权限授权，再接入任意 OpenAI 兼容 ASR 端点即可开始。")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }

            GroupBox("第一步：系统权限") {
                VStack(alignment: .leading, spacing: 12) {
                    permissionRow(
                        title: "麦克风权限",
                        subtitle: "仅在触发录音时采集语音。",
                        granted: permissionManager.microphoneGranted,
                        actionTitle: permissionManager.microphoneDenied ? "打开系统设置" : "授权麦克风"
                    ) {
                        Task { await permissionManager.requestMicrophone() }
                    }

                    Divider()

                    permissionRow(
                        title: "辅助功能权限",
                        subtitle: "用于全局右 Option 按住说话（PTT）以及无损自动粘贴（未授时会自动降级为仅写入剪贴板）。",
                        granted: permissionManager.accessibilityGranted,
                        actionTitle: "去授权"
                    ) {
                        permissionManager.requestAccessibilityPrompt()
                    }
                }
                .padding(8)
            }

            GroupBox("第二步：接入 ASR 转写端点（OpenAI 兼容，可稍后配置）") {
                VStack(alignment: .leading, spacing: 10) {
                    TextField("Base URL（如 https://api.openai.com/v1 或本地端点）", text: $asrBaseURL)
                        .textFieldStyle(.roundedBorder)
                    HStack(spacing: 10) {
                        TextField("模型名称（如 whisper-1）", text: $asrModel)
                            .textFieldStyle(.roundedBorder)
                        SecureField("API Key（本地端点可留空）", text: $asrAPIKey)
                            .textFieldStyle(.roundedBorder)
                    }
                    HStack(spacing: 10) {
                        Button(isChecking ? "测试中..." : "测试连接") {
                            Task { await testASR() }
                        }
                        .disabled(isChecking || asrBaseURL.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)

                        if !checkMessage.isEmpty {
                            Text(checkMessage)
                                .font(.caption)
                                .foregroundStyle(checkOK ? .green : .red)
                                .lineLimit(1)
                        }
                    }
                }
                .padding(8)
            }

            Spacer()

            HStack {
                Text("默认热键：按住 右 Option 说话 · Option+Space 锁录 · Esc 取消")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                Spacer()
                Button("跳过，稍后设置") {
                    coordinator.settings.hasCompletedOnboarding = true
                    coordinator.saveConfig()
                    onFinish()
                }
                Button("保存并开始使用") {
                    saveAndFinish()
                }
                .buttonStyle(.borderedProminent)
            }
            }
            .padding(24)

            Divider()
            BrandFooterView()
        }
        .frame(minWidth: 680, minHeight: 540)
        .onAppear {
            permissionManager.refresh()
            asrBaseURL = coordinator.settings.asrConfig.baseURL
            asrModel = coordinator.settings.asrConfig.model
            asrAPIKey = coordinator.secretStore.read(account: coordinator.settings.asrConfig.keychainAccount) ?? ""
        }
    }

    private func permissionRow(
        title: String,
        subtitle: String,
        granted: Bool,
        actionTitle: String,
        action: @escaping () -> Void
    ) -> some View {
        HStack(spacing: 12) {
            Image(systemName: granted ? "checkmark.circle.fill" : "circle.dashed")
                .font(.system(size: 18))
                .foregroundStyle(granted ? .green : .orange)
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.headline)
                Text(subtitle)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            Spacer()
            if granted {
                Text("已授权")
                    .font(.caption.weight(.medium))
                    .foregroundStyle(.green)
            } else {
                Button(actionTitle, action: action)
            }
        }
    }

    private func testASR() async {
        isChecking = true
        defer { isChecking = false }
        applyASRFields()
        let result = await coordinator.testASRConnection()
        checkOK = result.ok
        checkMessage = result.message
    }

    private func saveAndFinish() {
        applyASRFields()
        coordinator.settings.hasCompletedOnboarding = true
        coordinator.saveConfig()
        onFinish()
    }

    private func applyASRFields() {
        coordinator.settings.asrConfig.baseURL = asrBaseURL.trimmingCharacters(in: .whitespacesAndNewlines)
        coordinator.settings.asrConfig.model = asrModel.trimmingCharacters(in: .whitespacesAndNewlines)
        try? coordinator.secretStore.save(asrAPIKey, account: coordinator.settings.asrConfig.keychainAccount)
    }
}
