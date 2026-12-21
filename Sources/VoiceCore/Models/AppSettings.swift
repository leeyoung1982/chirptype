import Foundation

public enum PTTModifierKey: String, Codable, CaseIterable, Identifiable, Sendable {
    case rightOption
    case leftOption
    case rightCommand
    case rightControl
    case fn

    public var id: String { rawValue }

    public var keyCode: UInt16 {
        switch self {
        case .rightOption: return 61
        case .leftOption: return 58
        case .rightCommand: return 54
        case .rightControl: return 62
        case .fn: return 63
        }
    }

    public var displayName: String {
        switch self {
        case .rightOption: return "右 Option (⌥)"
        case .leftOption: return "左 Option (⌥)"
        case .rightCommand: return "右 Command (⌘)"
        case .rightControl: return "右 Control (⌃)"
        case .fn: return "Fn / 地球键"
        }
    }
}

public enum HUDPosition: String, Codable, CaseIterable, Identifiable, Sendable {
    case topCenter
    case bottomCenter

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .topCenter: return "屏幕顶部居中"
        case .bottomCenter: return "屏幕底部居中"
        }
    }
}

public enum GlobalOutputMode: String, Codable, CaseIterable, Identifiable, Sendable {
    case autoPaste
    case clipboardOnly

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .autoPaste: return "无损自动粘贴"
        case .clipboardOnly: return "仅写入剪贴板"
        }
    }
}

public struct AppSettings: Codable, Equatable, Sendable {
    public var selectedModeID: UUID
    public var selectedMicrophoneUID: String?
    public var pttKey: PTTModifierKey
    public var enableDoubleTapToggle: Bool
    public var toggleShortcut: HotKeyBinding?
    public var globalOutputMode: GlobalOutputMode
    public var clipboardRestoreDelayMs: Int
    public var hudPosition: HUDPosition
    public var soundFeedbackEnabled: Bool
    public var maxToggleDurationSeconds: Int
    public var minRecordingDurationSeconds: Double
    public var asrConfig: EndpointConfig
    public var defaultLLMConfig: EndpointConfig
    public var glossaryText: String
    public var hasCompletedOnboarding: Bool

    public init(
        selectedModeID: UUID = VoiceMode.agentModeID,
        selectedMicrophoneUID: String? = nil,
        pttKey: PTTModifierKey = .rightOption,
        enableDoubleTapToggle: Bool = true,
        toggleShortcut: HotKeyBinding? = .optionSpace,
        globalOutputMode: GlobalOutputMode = .autoPaste,
        clipboardRestoreDelayMs: Int = 120,
        hudPosition: HUDPosition = .topCenter,
        soundFeedbackEnabled: Bool = true,
        maxToggleDurationSeconds: Int = 120,
        minRecordingDurationSeconds: Double = 0.35,
        asrConfig: EndpointConfig = EndpointConfig(
            baseURL: "",
            model: "",
            keychainAccount: "asr.default",
            timeoutSeconds: 30
        ),
        defaultLLMConfig: EndpointConfig = EndpointConfig(
            baseURL: "",
            model: "",
            keychainAccount: "llm.default",
            timeoutSeconds: 45
        ),
        glossaryText: String = "",
        hasCompletedOnboarding: Bool = false
    ) {
        self.selectedModeID = selectedModeID
        self.selectedMicrophoneUID = selectedMicrophoneUID
        self.pttKey = pttKey
        self.enableDoubleTapToggle = enableDoubleTapToggle
        self.toggleShortcut = toggleShortcut
        self.globalOutputMode = globalOutputMode
        self.clipboardRestoreDelayMs = clipboardRestoreDelayMs
        self.hudPosition = hudPosition
        self.soundFeedbackEnabled = soundFeedbackEnabled
        self.maxToggleDurationSeconds = maxToggleDurationSeconds
        self.minRecordingDurationSeconds = minRecordingDurationSeconds
        self.asrConfig = asrConfig
        self.defaultLLMConfig = defaultLLMConfig
        self.glossaryText = glossaryText
        self.hasCompletedOnboarding = hasCompletedOnboarding
    }
}
