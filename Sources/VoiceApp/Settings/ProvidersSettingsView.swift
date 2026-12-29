import SwiftUI
import VoiceCore

struct ProvidersSettingsView: View {
    @Bindable var coordinator: VoiceSessionCoordinator

    @State private var asrAPIKey = ""
    @State private var llmAPIKey = ""
    @State private var asrStatus: ConnectionCheckResult?
    @State private var llmStatus: ConnectionCheckResult?
    @State private var testingASR = false
    @State private var testingLLM = false
    @State private var saveNotice = ""

    var body: some View {
        Form {
            Section {
                TextField("Base URL", text: $coordinator.settings.asrConfig.baseURL, prompt: Text("https://api.openai.com/v1"))
                TextField("Model", text: $coordinator.settings.asrConfig.model, prompt: Text("whisper-1"))
                SecureField("API Key（存于系统钥匙串，本地无鉴权端点可留空）", text: $asrAPIKey)
                HStack {
                    Button(testingASR ? "测试中..." : "测试 ASR 连接") {
                        Task { await runASRTest() }
                    }
                    .disabled(testingASR || !coordinator.settings.asrConfig.isConfigured)

                    if let status = asrStatus {
                        Label(status.message, systemImage: status.ok ? "checkmark.circle.fill" : "xmark.circle.fill")
                            .font(.caption)
                            .foregroundStyle(status.ok ? .green : .red)
                            .lineLimit(2)
                    }
                }
            } header: {
                Text("全局 ASR 语音转写端点（OpenAI /audio/transcriptions 兼容）")
            }

            Section {
                TextField("Base URL", text: $coordinator.settings.defaultLLMConfig.baseURL, prompt: Text("https://api.openai.com/v1（留空则直出 ASR 原文）"))
                TextField("Model", text: $coordinator.settings.defaultLLMConfig.model, prompt: Text("gpt-4o-mini"))
                SecureField("API Key（存于系统钥匙串，本地无鉴权端点可留空）", text: $llmAPIKey)
                Toggle("关闭推理思考（低延迟，适用于 Qwen / llama.cpp / vLLM）", isOn: $coordinator.settings.defaultLLMConfig.disableThinking)
                    .onChange(of: coordinator.settings.defaultLLMConfig.disableThinking) { _, _ in
                        coordinator.saveConfig()
                    }
                HStack {
                    Button(testingLLM ? "测试中..." : "测试 LLM 连接") {
                        Task { await runLLMTest() }
                    }
                    .disabled(testingLLM || !coordinator.settings.defaultLLMConfig.isConfigured)

                    if let status = llmStatus {
                        Label(status.message, systemImage: status.ok ? "checkmark.circle.fill" : "xmark.circle.fill")
                            .font(.caption)
                            .foregroundStyle(status.ok ? .green : .red)
                            .lineLimit(2)
                    }
                }
            } header: {
                Text("全局默认 LLM 改写 / 翻译端点（OpenAI /chat/completions 兼容）")
            } footer: {
                Text("出厂不内置任何云端地址或密钥。填写后，所有未勾选「跳过 LLM」且未设置独立覆盖的模式都会默认使用这套端点。")
            }

            Section {
                HStack {
                    Button("保存端点与密钥") {
                        saveAll()
                    }
                    .buttonStyle(.borderedProminent)

                    if !saveNotice.isEmpty {
                        Text(saveNotice)
                            .font(.caption)
                            .foregroundStyle(.green)
                    }
                }
            }
        }
        .formStyle(.grouped)
        .onAppear {
            asrAPIKey = coordinator.secretStore.read(account: coordinator.settings.asrConfig.keychainAccount) ?? ""
            llmAPIKey = coordinator.secretStore.read(account: coordinator.settings.defaultLLMConfig.keychainAccount) ?? ""
        }
    }

    private func saveAll() {
        coordinator.settings.asrConfig.baseURL = coordinator.settings.asrConfig.baseURL.trimmingCharacters(in: .whitespacesAndNewlines)
        coordinator.settings.asrConfig.model = coordinator.settings.asrConfig.model.trimmingCharacters(in: .whitespacesAndNewlines)
        coordinator.settings.defaultLLMConfig.baseURL = coordinator.settings.defaultLLMConfig.baseURL.trimmingCharacters(in: .whitespacesAndNewlines)
        coordinator.settings.defaultLLMConfig.model = coordinator.settings.defaultLLMConfig.model.trimmingCharacters(in: .whitespacesAndNewlines)

        try? coordinator.secretStore.save(asrAPIKey, account: coordinator.settings.asrConfig.keychainAccount)
        try? coordinator.secretStore.save(llmAPIKey, account: coordinator.settings.defaultLLMConfig.keychainAccount)
        coordinator.saveConfig()
        saveNotice = "已保存"
        DispatchQueue.main.asyncAfter(deadline: .now() + 2.0) {
            saveNotice = ""
        }
    }

    private func runASRTest() async {
        testingASR = true
        defer { testingASR = false }
        saveAll()
        asrStatus = await coordinator.testASRConnection()
    }

    private func runLLMTest() async {
        testingLLM = true
        defer { testingLLM = false }
        saveAll()
        llmStatus = await coordinator.testLLMConnection(config: coordinator.settings.defaultLLMConfig)
    }
}
