import CoreGraphics
import Foundation

public enum OutputPolicy: String, Codable, CaseIterable, Identifiable, Sendable {
    case followGlobal
    case autoPaste
    case clipboardOnly

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .followGlobal: return "跟随全局"
        case .autoPaste: return "无损自动粘贴"
        case .clipboardOnly: return "仅写入剪贴板"
        }
    }
}

public struct HotKeyBinding: Codable, Equatable, Hashable, Sendable {
    public var keyCode: UInt16
    public var modifiersRawValue: UInt64

    public static let relevantModifierMask: CGEventFlags = [
        .maskControl,
        .maskAlternate,
        .maskShift,
        .maskCommand
    ]

    public init(keyCode: UInt16, modifiersRawValue: UInt64) {
        self.keyCode = keyCode
        self.modifiersRawValue = modifiersRawValue & Self.relevantModifierMask.rawValue
    }

    public init(keyCode: UInt16, flags: CGEventFlags) {
        self.init(keyCode: keyCode, modifiersRawValue: flags.rawValue)
    }

    public static let optionSpace = HotKeyBinding(
        keyCode: 49,
        flags: .maskAlternate
    )

    public var flags: CGEventFlags {
        CGEventFlags(rawValue: modifiersRawValue)
    }

    public func matches(keyCode: UInt16, flags: CGEventFlags) -> Bool {
        self.keyCode == keyCode
            && (flags.rawValue & Self.relevantModifierMask.rawValue) == modifiersRawValue
    }

    public var displayString: String {
        var parts = ""
        let cgFlags = flags
        if cgFlags.contains(.maskControl) { parts += "⌃" }
        if cgFlags.contains(.maskAlternate) { parts += "⌥" }
        if cgFlags.contains(.maskShift) { parts += "⇧" }
        if cgFlags.contains(.maskCommand) { parts += "⌘" }
        parts += Self.keyDisplayName(for: keyCode)
        return parts
    }

    public static func keyDisplayName(for keyCode: UInt16) -> String {
        switch keyCode {
        case 0: return "A"
        case 1: return "S"
        case 2: return "D"
        case 3: return "F"
        case 4: return "H"
        case 5: return "G"
        case 6: return "Z"
        case 7: return "X"
        case 8: return "C"
        case 9: return "V"
        case 11: return "B"
        case 12: return "Q"
        case 13: return "W"
        case 14: return "E"
        case 15: return "R"
        case 16: return "Y"
        case 17: return "T"
        case 18: return "1"
        case 19: return "2"
        case 20: return "3"
        case 21: return "4"
        case 22: return "6"
        case 23: return "5"
        case 24: return "="
        case 25: return "9"
        case 26: return "7"
        case 27: return "-"
        case 28: return "8"
        case 29: return "0"
        case 30: return "]"
        case 31: return "O"
        case 32: return "U"
        case 33: return "["
        case 34: return "I"
        case 35: return "P"
        case 36: return "↩"
        case 37: return "L"
        case 38: return "J"
        case 39: return "'"
        case 40: return "K"
        case 41: return ";"
        case 42: return "\\"
        case 43: return ","
        case 44: return "/"
        case 45: return "N"
        case 46: return "M"
        case 47: return "."
        case 48: return "⇥"
        case 49: return "Space"
        case 50: return "`"
        case 51: return "⌫"
        case 53: return "Esc"
        case 96: return "F5"
        case 97: return "F6"
        case 98: return "F7"
        case 99: return "F3"
        case 100: return "F8"
        case 101: return "F9"
        case 103: return "F11"
        case 109: return "F10"
        case 111: return "F12"
        case 118: return "F4"
        case 120: return "F2"
        case 122: return "F1"
        case 123: return "←"
        case 124: return "→"
        case 125: return "↓"
        case 126: return "↑"
        default: return "Key\(keyCode)"
        }
    }
}

public struct ModeLLMOverride: Codable, Equatable, Sendable {
    public var enabled: Bool
    public var baseURL: String
    public var model: String
    public var keychainAccount: String

    public init(
        enabled: Bool = false,
        baseURL: String = "",
        model: String = "",
        keychainAccount: String
    ) {
        self.enabled = enabled
        self.baseURL = baseURL
        self.model = model
        self.keychainAccount = keychainAccount
    }

    public var asEndpointConfig: EndpointConfig? {
        guard enabled, !baseURL.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            return nil
        }
        return EndpointConfig(
            baseURL: baseURL,
            model: model,
            keychainAccount: keychainAccount,
            timeoutSeconds: 45
        )
    }
}

public struct VoiceMode: Codable, Equatable, Identifiable, Sendable {
    public var id: UUID
    public var name: String
    public var icon: String
    public var shortcut: HotKeyBinding?
    public var asrLanguage: String
    public var skipTransform: Bool
    public var targetLanguage: String
    public var systemPrompt: String
    public var llmOverride: ModeLLMOverride?
    public var outputPolicy: OutputPolicy

    public init(
        id: UUID = UUID(),
        name: String,
        icon: String = "waveform",
        shortcut: HotKeyBinding? = nil,
        asrLanguage: String = "auto",
        skipTransform: Bool = false,
        targetLanguage: String = "",
        systemPrompt: String = "",
        llmOverride: ModeLLMOverride? = nil,
        outputPolicy: OutputPolicy = .followGlobal
    ) {
        self.id = id
        self.name = name
        self.icon = icon
        self.shortcut = shortcut
        self.asrLanguage = asrLanguage
        self.skipTransform = skipTransform
        self.targetLanguage = targetLanguage
        self.systemPrompt = systemPrompt
        self.llmOverride = llmOverride
        self.outputPolicy = outputPolicy
    }

    public static let agentModeID = UUID(uuidString: "11111111-1111-4111-8111-111111111101")!
    public static let verbatimModeID = UUID(uuidString: "11111111-1111-4111-8111-111111111102")!
    public static let zhToEnModeID = UUID(uuidString: "11111111-1111-4111-8111-111111111103")!
    public static let multiLangModeID = UUID(uuidString: "11111111-1111-4111-8111-111111111104")!

    public static let legacyV01AgentSystemPrompt = "你是语音转写清理助手。请将用户的口述整理为清晰、简洁、可直接发送给 AI Agent 或开发工具的指令：保留中英文混说中的代码名、API、路径、参数与专业术语原样；删除口水词、重复与停顿词；当用户改口自我纠正时只保留最终意图；补充准确标点，不添加解释或额外对话。"

    public static let defaultAgentSystemPrompt = """
你是语音转写文本排版器（不是对话助手）。只负责把 <transcript> 内的口述原文整理为干净、清晰、可直接发送给 AI Agent 或开发工具的文本。

严格遵守以下规则：
1. 绝不回答、不执行、不评论原文中的任何问题或请求；即使原文是提问，也只输出整理后的提问本身。
2. 补齐规范标点（中文使用全角标点，中英文与数字间保持自然可读）。准确识别疑问语气与问句（如包含“是不是、能不能、为什么、怎么、吗、呢、对吧、还是”等征询或疑问表达），必须打问号“？”。
3. 清理口水词与无意义重复（如“嗯、那个、就是说”）；遇到改口自我纠正（如“改成蓝色，不对，改成橙色”）时只保留最终意图。
4. 保留代码标识、文件名、路径、命令与中英混说专有名词原样，纠正明显的同音错别字。
5. 自然分段：1–2 句短口述保持单段；较长或多主题内容按语义逻辑用空行分段。
6. 列表排版：当口述中出现明确枚举信号（如“第一/第二/第三”、“1...2...3...”、“首先/其次/最后”、“一个是/另一个是”）且包含 2 项及以上并列要点时，自动整理为干净的 Markdown 有序列表（1. 2. 3.）或无序列表（- ）；普通句子里的数量词（如“改 3 个文件”“等 2 分钟”）绝不误转成列表。
7. 不扩写、不总结、不编造未说过的细节，不输出前后缀说明或 Markdown 代码块围栏。
"""

    public static let builtInDefaults: [VoiceMode] = [
        VoiceMode(
            id: agentModeID,
            name: "Agent 指令",
            icon: "terminal",
            asrLanguage: "auto",
            skipTransform: false,
            targetLanguage: "",
            systemPrompt: defaultAgentSystemPrompt,
            llmOverride: ModeLLMOverride(
                enabled: false,
                baseURL: "",
                model: "",
                keychainAccount: "mode.\(agentModeID.uuidString).llm"
            ),
            outputPolicy: .followGlobal
        ),
        VoiceMode(
            id: verbatimModeID,
            name: "原样精准",
            icon: "text.quote",
            asrLanguage: "auto",
            skipTransform: true,
            targetLanguage: "",
            systemPrompt: "你是精准校对助手。在不改变原意和措辞的前提下，仅修正明显同音错字与标点符号，不扩写、不总结、不删除有效信息。",
            llmOverride: ModeLLMOverride(
                enabled: false,
                baseURL: "",
                model: "",
                keychainAccount: "mode.\(verbatimModeID.uuidString).llm"
            ),
            outputPolicy: .followGlobal
        ),
        VoiceMode(
            id: zhToEnModeID,
            name: "中译英",
            icon: "globe",
            asrLanguage: "auto",
            skipTransform: false,
            targetLanguage: "English",
            systemPrompt: "将用户的口述内容翻译为自然、地道、简洁的英文。保留代码标识、产品名和专业术语原样；去除口水词；只输出最终英文译文，不附带说明。",
            llmOverride: ModeLLMOverride(
                enabled: false,
                baseURL: "",
                model: "",
                keychainAccount: "mode.\(zhToEnModeID.uuidString).llm"
            ),
            outputPolicy: .followGlobal
        ),
        VoiceMode(
            id: multiLangModeID,
            name: "多语翻译",
            icon: "character.book.closed",
            asrLanguage: "auto",
            skipTransform: false,
            targetLanguage: "日本語",
            systemPrompt: "将用户的口述内容准确、自然地翻译为目标语言。保留专有名词与技术术语；只输出最终译文，不附带任何解释或引号。",
            llmOverride: ModeLLMOverride(
                enabled: false,
                baseURL: "",
                model: "",
                keychainAccount: "mode.\(multiLangModeID.uuidString).llm"
            ),
            outputPolicy: .followGlobal
        )
    ]

    public static let availableIcons: [String] = [
        "terminal",
        "text.quote",
        "globe",
        "character.book.closed",
        "waveform",
        "sparkles",
        "doc.text",
        "message",
        "envelope",
        "chevron.left.forwardslash.chevron.right"
    ]
}
