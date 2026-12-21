import Foundation

public enum TriggerKind: String, Equatable, Sendable {
    case ptt
    case toggle

    public var badgeText: String {
        switch self {
        case .ptt: return "PTT"
        case .toggle: return "LOCK"
        }
    }
}

public enum SessionState: Equatable, Sendable {
    case idle
    case recording(modeName: String, modeIcon: String, triggerKind: TriggerKind, startedAt: Date)
    case transcribing(modeName: String)
    case transforming(modeName: String)
    case delivering
    case completed(DeliveryKind, preview: String)
    case failed(message: String)

    public var isRecording: Bool {
        if case .recording = self { return true }
        return false
    }

    public var isBusy: Bool {
        switch self {
        case .recording, .transcribing, .transforming, .delivering:
            return true
        case .idle, .completed, .failed:
            return false
        }
    }
}
