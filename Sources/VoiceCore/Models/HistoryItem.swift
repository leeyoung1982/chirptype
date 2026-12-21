import Foundation

public enum DeliveryKind: String, Codable, Equatable, Sendable {
    case pasted
    case copied
    case copiedFallbackSecureInput
    case copiedFallbackNoAccessibility

    public var badgeText: String {
        switch self {
        case .pasted:
            return "已上屏"
        case .copied:
            return "已复制"
        case .copiedFallbackSecureInput:
            return "安全输入，已写入剪贴板"
        case .copiedFallbackNoAccessibility:
            return "未授辅助功能，已写入剪贴板"
        }
    }

    public var isFallback: Bool {
        switch self {
        case .copiedFallbackSecureInput, .copiedFallbackNoAccessibility:
            return true
        case .pasted, .copied:
            return false
        }
    }
}

public struct HistoryItem: Codable, Equatable, Identifiable, Sendable {
    public var id: UUID
    public var timestamp: Date
    public var modeName: String
    public var rawTranscript: String
    public var finalText: String
    public var durationSeconds: Double
    public var deliveryKind: DeliveryKind

    public init(
        id: UUID = UUID(),
        timestamp: Date = Date(),
        modeName: String,
        rawTranscript: String,
        finalText: String,
        durationSeconds: Double,
        deliveryKind: DeliveryKind
    ) {
        self.id = id
        self.timestamp = timestamp
        self.modeName = modeName
        self.rawTranscript = rawTranscript
        self.finalText = finalText
        self.durationSeconds = durationSeconds
        self.deliveryKind = deliveryKind
    }
}
