import Foundation

public enum TriggerEvent: Equatable, Sendable {
    case begin(modeID: UUID?, kind: TriggerKind)
    case upgradeToToggle
    case end
    case cancel
    case toggle(modeID: UUID?)
}

public struct KeyboardTriggerConfig: Equatable, Sendable {
    public var pttKey: PTTModifierKey
    public var enableDoubleTapToggle: Bool
    public var toggleShortcut: HotKeyBinding?
    public var modeShortcuts: [UUID: HotKeyBinding]

    public init(
        pttKey: PTTModifierKey = .rightOption,
        enableDoubleTapToggle: Bool = true,
        toggleShortcut: HotKeyBinding? = .optionSpace,
        modeShortcuts: [UUID: HotKeyBinding] = [:]
    ) {
        self.pttKey = pttKey
        self.enableDoubleTapToggle = enableDoubleTapToggle
        self.toggleShortcut = toggleShortcut
        self.modeShortcuts = modeShortcuts
    }
}

public protocol TriggerSource: AnyObject {
    var events: AsyncStream<TriggerEvent> { get }
    var isRecordingActive: Bool { get set }
    func start() -> Bool
    func stop()
    func updateConfiguration(_ config: KeyboardTriggerConfig)
}
