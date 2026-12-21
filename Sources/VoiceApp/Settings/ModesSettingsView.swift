import AppKit
import SwiftUI
import UniformTypeIdentifiers
import VoiceCore

struct ModesSettingsView: View {
    @Bindable var coordinator: VoiceSessionCoordinator

    @State private var selectedModeID: UUID?
    @State private var overrideKeyInput = ""
    @State private var overrideTestResult: ConnectionCheckResult?
    @State private var testingOverride = false
    @State private var ioMessage = ""

    var body: some View {
        VStack(spacing: 0) {
            HSplitView {
                sidebar
                    .frame(minWidth: 185, maxWidth: 220)

                if let index = selectedModeIndex {
                    modeEditor(for: index)
                } else {
                    Text("请选择一个模式")
                        .foregroundStyle(.secondary)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                }
            }

            Divider()

            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    Text("全局专有名词词表（逗号或换行分隔，同时注入 ASR prompt 与 LLM 上下文）")
                        .font(.caption.weight(.semibold))
                    Spacer()
                    if !ioMessage.isEmpty {
                        Text(ioMessage)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    Button("导入配置 JSON...") { importConfig() }
                        .controlSize(.small)
                    Button("导出脱敏 JSON...") { exportConfig() }
                        .controlSize(.small)
                }
                TextEditor(text: $coordinator.settings.glossaryText)
                    .font(.system(size: 12, design: .monospaced))
                    .frame(height: 56)
                    .overlay(RoundedRectangle(cornerRadius: 6).stroke(Color.secondary.opacity(0.25)))
                    .onChange(of: coordinator.settings.glossaryText) { _, _ in
                        coordinator.saveConfig()
                    }
            }
            .padding(12)
        }
        .onAppear {
            selectedModeID = coordinator.settings.selectedModeID
            reloadOverrideKey()
        }
        .onChange(of: selectedModeID) { _, _ in
            overrideTestResult = nil
            reloadOverrideKey()
        }
    }

    private var sidebar: some View {
        VStack(spacing: 0) {
            List(selection: $selectedModeID) {
                ForEach(coordinator.modes) { mode in
                    Label(mode.name, systemImage: mode.icon)
                        .tag(mode.id)
                }
            }

            Divider()

            HStack(spacing: 6) {
                Button {
                    addMode()
                } label: {
                    Image(systemName: "plus")
                }
                .help("新增模式")

                Button {
                    deleteSelectedMode()
                } label: {
                    Image(systemName: "minus")
                }
                .disabled(coordinator.modes.count <= 1 || selectedModeIndex == nil)
                .help("删除选中模式")

                Spacer()

                Button("恢复默认") {
                    coordinator.restoreDefaultModes()
                    selectedModeID = coordinator.settings.selectedModeID
                }
                .controlSize(.small)
            }
            .padding(8)
        }
    }

    private func modeEditor(for index: Int) -> some View {
        let modeBinding = $coordinator.modes[index]

        return Form {
            Section("基础信息") {
                TextField("模式名称", text: modeBinding.name)
                Picker("图标", selection: modeBinding.icon) {
                    ForEach(VoiceMode.availableIcons, id: \.self) { symbol in
                        Label(symbol, systemImage: symbol).tag(symbol)
                    }
                }
                HStack {
                    Text("直达快捷键")
                    Spacer()
                    HotKeyRecorderView(binding: modeBinding.shortcut)
                }
                TextField("ASR 语言提示（留空或 auto 自动检测，如 zh / en / ja）", text: modeBinding.asrLanguage)
                Picker("输出策略", selection: modeBinding.outputPolicy) {
                    ForEach(OutputPolicy.allCases) { policy in
                        Text(policy.displayName).tag(policy)
                    }
                }
            }

            Section("转写与改写规则") {
                Toggle("跳过 LLM（直接输出 ASR 原文）", isOn: modeBinding.skipTransform)

                if !modeBinding.wrappedValue.skipTransform {
                    TextField("目标语言（可选，如 English / 日本語）", text: modeBinding.targetLanguage)
                    VStack(alignment: .leading, spacing: 4) {
                        Text("System Prompt")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                        TextEditor(text: modeBinding.systemPrompt)
                            .font(.system(size: 12))
                            .frame(minHeight: 88)
                            .overlay(RoundedRectangle(cornerRadius: 6).stroke(Color.secondary.opacity(0.25)))
                    }
                }
            }

            if !modeBinding.wrappedValue.skipTransform {
                Section("独立 LLM 端点覆盖（可选，留空继承全局默认 LLM）") {
                    let overrideEnabledBinding = Binding<Bool>(
                        get: { coordinator.modes[index].llmOverride?.enabled ?? false },
                        set: { enabled in
                            ensureOverride(at: index)
                            coordinator.modes[index].llmOverride?.enabled = enabled
                            coordinator.saveConfig()
                        }
                    )
                    Toggle("为此模式使用独立 LLM 端点", isOn: overrideEnabledBinding)

                    if overrideEnabledBinding.wrappedValue {
                        TextField("Base URL", text: Binding(
                            get: { coordinator.modes[index].llmOverride?.baseURL ?? "" },
                            set: { value in
                                ensureOverride(at: index)
                                coordinator.modes[index].llmOverride?.baseURL = value
                            }
                        ))
                        TextField("Model", text: Binding(
                            get: { coordinator.modes[index].llmOverride?.model ?? "" },
                            set: { value in
                                ensureOverride(at: index)
                                coordinator.modes[index].llmOverride?.model = value
                            }
                        ))
                        SecureField("API Key（存于系统钥匙串，可留空）", text: $overrideKeyInput)

                        HStack {
                            Button(testingOverride ? "测试中..." : "测试覆盖端点") {
                                Task { await testOverride(at: index) }
                            }
                            .disabled(testingOverride)

                            if let result = overrideTestResult {
                                Text(result.message)
                                    .font(.caption)
                                    .foregroundStyle(result.ok ? .green : .red)
                                    .lineLimit(1)
                            }
                        }
                    }
                }
            }

            Section {
                Button("保存模式修改") {
                    saveCurrentMode(at: index)
                }
                .buttonStyle(.borderedProminent)
            }
        }
        .formStyle(.grouped)
    }

    private var selectedModeIndex: Int? {
        guard let selectedModeID else { return nil }
        return coordinator.modes.firstIndex(where: { $0.id == selectedModeID })
    }

    private func ensureOverride(at index: Int) {
        if coordinator.modes[index].llmOverride == nil {
            let modeID = coordinator.modes[index].id
            coordinator.modes[index].llmOverride = ModeLLMOverride(
                enabled: false,
                baseURL: "",
                model: "",
                keychainAccount: "mode.\(modeID.uuidString).llm"
            )
        }
    }

    private func reloadOverrideKey() {
        guard let index = selectedModeIndex,
              let account = coordinator.modes[index].llmOverride?.keychainAccount else {
            overrideKeyInput = ""
            return
        }
        overrideKeyInput = coordinator.secretStore.read(account: account) ?? ""
    }

    private func saveCurrentMode(at index: Int) {
        coordinator.modes[index].name = coordinator.modes[index].name.trimmingCharacters(in: .whitespacesAndNewlines)
        if coordinator.modes[index].name.isEmpty {
            coordinator.modes[index].name = "未命名模式"
        }
        if var override = coordinator.modes[index].llmOverride {
            override.baseURL = override.baseURL.trimmingCharacters(in: .whitespacesAndNewlines)
            override.model = override.model.trimmingCharacters(in: .whitespacesAndNewlines)
            coordinator.modes[index].llmOverride = override
            try? coordinator.secretStore.save(overrideKeyInput, account: override.keychainAccount)
        }
        coordinator.saveConfig()
        ioMessage = "模式已保存"
    }

    private func testOverride(at index: Int) async {
        testingOverride = true
        defer { testingOverride = false }
        saveCurrentMode(at: index)
        guard let config = coordinator.modes[index].llmOverride?.asEndpointConfig else {
            overrideTestResult = ConnectionCheckResult(ok: false, statusCode: nil, latencyMs: 0, message: "请先填写 Base URL")
            return
        }
        overrideTestResult = await coordinator.testLLMConnection(config: config)
    }

    private func addMode() {
        let newID = UUID()
        let newMode = VoiceMode(
            id: newID,
            name: "新模式",
            icon: "sparkles",
            systemPrompt: "请将口述整理为清晰自然的书面文字，去除口水词并补全标点。",
            llmOverride: ModeLLMOverride(
                enabled: false,
                baseURL: "",
                model: "",
                keychainAccount: "mode.\(newID.uuidString).llm"
            )
        )
        coordinator.modes.append(newMode)
        selectedModeID = newID
        coordinator.saveConfig()
    }

    private func deleteSelectedMode() {
        guard coordinator.modes.count > 1, let index = selectedModeIndex else { return }
        let removed = coordinator.modes.remove(at: index)
        if let account = removed.llmOverride?.keychainAccount {
            try? coordinator.secretStore.delete(account: account)
        }
        if coordinator.settings.selectedModeID == removed.id {
            coordinator.settings.selectedModeID = coordinator.modes[0].id
        }
        selectedModeID = coordinator.modes[0].id
        coordinator.saveConfig()
    }

    private func exportConfig() {
        let panel = NSSavePanel()
        panel.allowedContentTypes = [.json]
        panel.nameFieldStringValue = "butea-voice-config.json"
        guard panel.runModal() == .OK, let url = panel.url else { return }
        do {
            let data = try coordinator.exportSanitizedConfig()
            try data.write(to: url, options: .atomic)
            ioMessage = "已导出（不含 API Key）"
        } catch {
            ioMessage = "导出失败：\(error.localizedDescription)"
        }
    }

    private func importConfig() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.json]
        panel.allowsMultipleSelection = false
        guard panel.runModal() == .OK, let url = panel.url else { return }
        do {
            let data = try Data(contentsOf: url)
            try coordinator.importConfig(from: data)
            selectedModeID = coordinator.settings.selectedModeID
            reloadOverrideKey()
            ioMessage = "已导入配置（API Key 需在本地钥匙串重填）"
        } catch {
            ioMessage = "导入失败：\(error.localizedDescription)"
        }
    }
}
