import Carbon
import CoreGraphics
import Foundation
import os

/// Global keyboard trigger implemented with CGEventTap.
/// Handles Push-to-Talk modifier hold, double-tap toggle lock, Toggle shortcut,
/// per-mode shortcuts, and recording-only Escape cancellation.
public final class KeyboardTriggerSource: TriggerSource, @unchecked Sendable {
    private struct TapState {
        var config: KeyboardTriggerConfig
        var isRecordingActive = false
        var isPTTKeyDown = false
        var pttPressUptime: TimeInterval?
        var pttCancelledByOtherKey = false
        var pttUpgradedToToggle = false
        var pttPressedWhileRecording = false
        var lastQuickTapReleaseUptime: TimeInterval?
        var isToggleLockedFromDoubleTap = false
    }

    public let events: AsyncStream<TriggerEvent>
    private let continuation: AsyncStream<TriggerEvent>.Continuation
    private let stateLock: OSAllocatedUnfairLock<TapState>

    private var eventTap: CFMachPort?
    private var runLoopSource: CFRunLoopSource?
    private var retainedSelf: Unmanaged<KeyboardTriggerSource>?

    private let escapeKeyCode: UInt16 = 53
    private let chordCancelWindow: TimeInterval = 0.35
    private let quickTapMaxDuration: TimeInterval = 0.26
    private let doubleTapMaxInterval: TimeInterval = 0.32

    public var isRecordingActive: Bool {
        get { stateLock.withLock { $0.isRecordingActive } }
        set {
            stateLock.withLock { state in
                state.isRecordingActive = newValue
                if !newValue {
                    state.isToggleLockedFromDoubleTap = false
                    state.pttUpgradedToToggle = false
                }
            }
        }
    }

    public init(config: KeyboardTriggerConfig = KeyboardTriggerConfig()) {
        var continuation: AsyncStream<TriggerEvent>.Continuation!
        self.events = AsyncStream(bufferingPolicy: .bufferingNewest(16)) { cont in
            continuation = cont
        }
        self.continuation = continuation
        self.stateLock = OSAllocatedUnfairLock(initialState: TapState(config: config))
    }

    deinit {
        stop()
    }

    @discardableResult
    public func start() -> Bool {
        guard eventTap == nil else { return true }

        let mask: CGEventMask =
            (1 << CGEventType.flagsChanged.rawValue)
            | (1 << CGEventType.keyDown.rawValue)
            | (1 << CGEventType.keyUp.rawValue)

        let context = Unmanaged.passRetained(self)
        retainedSelf = context

        let callback: CGEventTapCallBack = { _, type, event, refcon in
            guard let refcon else {
                return Unmanaged.passUnretained(event)
            }
            let source = Unmanaged<KeyboardTriggerSource>.fromOpaque(refcon).takeUnretainedValue()
            return source.handleEvent(type: type, event: event)
        }

        guard let tap = CGEvent.tapCreate(
            tap: .cgSessionEventTap,
            place: .headInsertEventTap,
            options: .defaultTap,
            eventsOfInterest: mask,
            callback: callback,
            userInfo: context.toOpaque()
        ) else {
            context.release()
            retainedSelf = nil
            return false
        }

        guard let source = CFMachPortCreateRunLoopSource(kCFAllocatorDefault, tap, 0) else {
            CFMachPortInvalidate(tap)
            context.release()
            retainedSelf = nil
            return false
        }

        eventTap = tap
        runLoopSource = source
        CFRunLoopAddSource(CFRunLoopGetMain(), source, .commonModes)
        CGEvent.tapEnable(tap: tap, enable: true)
        return true
    }

    public func stop() {
        if let source = runLoopSource {
            CFRunLoopRemoveSource(CFRunLoopGetMain(), source, .commonModes)
            runLoopSource = nil
        }
        if let tap = eventTap {
            CGEvent.tapEnable(tap: tap, enable: false)
            CFMachPortInvalidate(tap)
            eventTap = nil
        }
        if let retainedSelf {
            retainedSelf.release()
            self.retainedSelf = nil
        }
    }

    public func updateConfiguration(_ config: KeyboardTriggerConfig) {
        stateLock.withLock { state in
            state.config = config
            state.isPTTKeyDown = false
            state.pttPressUptime = nil
            state.pttCancelledByOtherKey = false
            state.pttUpgradedToToggle = false
            state.lastQuickTapReleaseUptime = nil
        }
    }

    private func handleEvent(type: CGEventType, event: CGEvent) -> Unmanaged<CGEvent>? {
        if type == .tapDisabledByTimeout || type == .tapDisabledByUserInput {
            if let tap = eventTap {
                CGEvent.tapEnable(tap: tap, enable: true)
            }
            return Unmanaged.passUnretained(event)
        }

        let shouldSwallow: Bool
        switch type {
        case .flagsChanged:
            shouldSwallow = handleFlagsChanged(event)
        case .keyDown:
            shouldSwallow = handleKeyDown(event)
        case .keyUp:
            shouldSwallow = false
        default:
            shouldSwallow = false
        }

        return shouldSwallow ? nil : Unmanaged.passUnretained(event)
    }

    private func handleFlagsChanged(_ event: CGEvent) -> Bool {
        let keyCode = UInt16(event.getIntegerValueField(.keyboardEventKeycode))
        let flags = event.flags
        let now = ProcessInfo.processInfo.systemUptime

        let emitted: [TriggerEvent] = stateLock.withLock { state in
            guard keyCode == state.config.pttKey.keyCode else { return [] }

            var events: [TriggerEvent] = []
            let isPressed = Self.isModifierPressed(state.config.pttKey, flags: flags)
            if isPressed && !state.isPTTKeyDown {
                state.isPTTKeyDown = true
                state.pttPressUptime = now
                state.pttCancelledByOtherKey = false
                state.pttUpgradedToToggle = false

                // Single tap stops an active double-tap toggle recording.
                if state.isToggleLockedFromDoubleTap && state.isRecordingActive {
                    state.isToggleLockedFromDoubleTap = false
                    state.pttCancelledByOtherKey = true
                    events.append(.end)
                    return events
                }

                // Double-tap quick press upgrades into hands-free Toggle lock.
                if !state.isRecordingActive,
                   state.config.enableDoubleTapToggle,
                   let lastRelease = state.lastQuickTapReleaseUptime,
                   (now - lastRelease) <= doubleTapMaxInterval {
                    state.lastQuickTapReleaseUptime = nil
                    state.isToggleLockedFromDoubleTap = true
                    state.pttUpgradedToToggle = true
                    state.pttPressedWhileRecording = false
                    events.append(.begin(modeID: nil, kind: .toggle))
                    return events
                }

                state.pttPressedWhileRecording = state.isRecordingActive
                if !state.isRecordingActive {
                    events.append(.begin(modeID: nil, kind: .ptt))
                }
            } else if !isPressed && state.isPTTKeyDown {
                state.isPTTKeyDown = false
                let pressDuration = state.pttPressUptime.map { now - $0 } ?? 1.0
                state.pttPressUptime = nil
                let startedWhileRecording = state.pttPressedWhileRecording
                state.pttPressedWhileRecording = false

                if startedWhileRecording || state.pttUpgradedToToggle {
                    state.pttUpgradedToToggle = false
                    return events
                }

                if state.pttCancelledByOtherKey {
                    state.pttCancelledByOtherKey = false
                    return events
                }

                if state.config.enableDoubleTapToggle && pressDuration <= quickTapMaxDuration {
                    state.lastQuickTapReleaseUptime = now
                } else {
                    state.lastQuickTapReleaseUptime = nil
                }

                events.append(.end)
            }
            return events
        }

        for trigger in emitted {
            continuation.yield(trigger)
        }
        return false
    }

    private func handleKeyDown(_ event: CGEvent) -> Bool {
        let isAutoRepeat = event.getIntegerValueField(.keyboardEventAutorepeat) != 0
        if isAutoRepeat {
            return false
        }

        let keyCode = UInt16(event.getIntegerValueField(.keyboardEventKeycode))
        let flags = event.flags
        let now = ProcessInfo.processInfo.systemUptime

        let (emitted, swallow): ([TriggerEvent], Bool) = stateLock.withLock { state in
            var events: [TriggerEvent] = []

            // Intercept Escape only while actively recording.
            if keyCode == escapeKeyCode && state.isRecordingActive {
                state.pttCancelledByOtherKey = true
                state.isToggleLockedFromDoubleTap = false
                state.pttUpgradedToToggle = false
                events.append(.cancel)
                return (events, true)
            }

            // Global Toggle shortcut (default Option + Space).
            if let toggleShortcut = state.config.toggleShortcut,
               toggleShortcut.matches(keyCode: keyCode, flags: flags) {
                state.lastQuickTapReleaseUptime = nil
                if state.isRecordingActive {
                    state.isToggleLockedFromDoubleTap = false
                    if state.isPTTKeyDown
                        && !state.pttPressedWhileRecording
                        && !state.pttCancelledByOtherKey
                        && !state.pttUpgradedToToggle {
                        state.pttUpgradedToToggle = true
                        events.append(.upgradeToToggle)
                    } else {
                        state.pttCancelledByOtherKey = true
                        events.append(.end)
                    }
                } else {
                    events.append(.toggle(modeID: nil))
                }
                return (events, true)
            }

            // Per-mode direct toggle shortcut.
            for (modeID, binding) in state.config.modeShortcuts where binding.matches(keyCode: keyCode, flags: flags) {
                state.lastQuickTapReleaseUptime = nil
                if state.isPTTKeyDown && !state.pttCancelledByOtherKey {
                    state.pttCancelledByOtherKey = true
                }
                events.append(.toggle(modeID: modeID))
                return (events, true)
            }

            // Preserve standard macOS Option/Command/Control chords when another key is hit quickly.
            if state.isPTTKeyDown,
               !state.pttCancelledByOtherKey,
               !state.pttUpgradedToToggle,
               let pressedAt = state.pttPressUptime,
               (now - pressedAt) <= chordCancelWindow {
                state.pttCancelledByOtherKey = true
                state.lastQuickTapReleaseUptime = nil
                events.append(.cancel)
            }
            return (events, false)
        }

        for trigger in emitted {
            continuation.yield(trigger)
        }
        return swallow
    }

    private static func isModifierPressed(_ key: PTTModifierKey, flags: CGEventFlags) -> Bool {
        let raw = flags.rawValue
        switch key {
        case .rightOption:
            let rightAltMask = UInt64(NX_DEVICERALTKEYMASK)
            if (raw & rightAltMask) != 0 { return true }
            let leftAltMask = UInt64(NX_DEVICELALTKEYMASK)
            return flags.contains(.maskAlternate) && (raw & leftAltMask) == 0
        case .leftOption:
            let leftAltMask = UInt64(NX_DEVICELALTKEYMASK)
            if (raw & leftAltMask) != 0 { return true }
            let rightAltMask = UInt64(NX_DEVICERALTKEYMASK)
            return flags.contains(.maskAlternate) && (raw & rightAltMask) == 0
        case .rightCommand:
            let rightCmdMask = UInt64(NX_DEVICERCMDKEYMASK)
            if (raw & rightCmdMask) != 0 { return true }
            let leftCmdMask = UInt64(NX_DEVICELCMDKEYMASK)
            return flags.contains(.maskCommand) && (raw & leftCmdMask) == 0
        case .rightControl:
            let rightCtlMask = UInt64(NX_DEVICERCTLKEYMASK)
            if (raw & rightCtlMask) != 0 { return true }
            let leftCtlMask = UInt64(NX_DEVICELCTLKEYMASK)
            return flags.contains(.maskControl) && (raw & leftCtlMask) == 0
        case .fn:
            return flags.contains(.maskSecondaryFn)
        }
    }
}
