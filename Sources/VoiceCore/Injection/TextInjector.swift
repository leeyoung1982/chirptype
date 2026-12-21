import AppKit
import ApplicationServices
import Carbon
import Foundation

@MainActor
public protocol TextInjector: AnyObject {
    func deliver(text: String, preferredMode: GlobalOutputMode, restoreDelayMs: Int) async -> DeliveryKind
}

public enum SecureInputDetector {
    public static func isSecureInputActive() -> Bool {
        if IsSecureEventInputEnabled() {
            return true
        }
        return isFocusedElementSecureTextField()
    }

    private static func isFocusedElementSecureTextField() -> Bool {
        guard AXIsProcessTrusted() else { return false }

        let systemWide = AXUIElementCreateSystemWide()
        var focusedRef: CFTypeRef?
        let copyStatus = AXUIElementCopyAttributeValue(
            systemWide,
            kAXFocusedUIElementAttribute as CFString,
            &focusedRef
        )
        guard copyStatus == .success, let focusedRef else {
            return false
        }
        let focusedElement = focusedRef as! AXUIElement

        if let subrole = stringAttribute(kAXSubroleAttribute as CFString, on: focusedElement),
           subrole == "AXSecureTextField" {
            return true
        }
        if let role = stringAttribute(kAXRoleAttribute as CFString, on: focusedElement),
           role == "AXSecureTextField" {
            return true
        }
        return false
    }

    private static func stringAttribute(_ attribute: CFString, on element: AXUIElement) -> String? {
        var valueRef: CFTypeRef?
        guard AXUIElementCopyAttributeValue(element, attribute, &valueRef) == .success,
              let value = valueRef as? String else {
            return nil
        }
        return value
    }
}

@MainActor
public final class ClipboardOnlyInjector: TextInjector {
    private let pasteboard: NSPasteboard

    public init(pasteboard: NSPasteboard = .general) {
        self.pasteboard = pasteboard
    }

    public func deliver(text: String, preferredMode: GlobalOutputMode, restoreDelayMs: Int) async -> DeliveryKind {
        Self.writePlainText(text, to: pasteboard, markTransient: false)
        return .copied
    }

    static func writePlainText(_ text: String, to pasteboard: NSPasteboard, markTransient: Bool) {
        pasteboard.clearContents()
        let item = NSPasteboardItem()
        item.setString(text, forType: .string)
        if markTransient {
            let transientType = NSPasteboard.PasteboardType("org.nspasteboard.TransientType")
            item.setData(Data(), forType: transientType)
        }
        pasteboard.writeObjects([item])
    }
}

@MainActor
public final class AccessibilityInjector: TextInjector {
    private let pasteboard: NSPasteboard

    public init(pasteboard: NSPasteboard = .general) {
        self.pasteboard = pasteboard
    }

    public func deliver(text: String, preferredMode: GlobalOutputMode, restoreDelayMs: Int) async -> DeliveryKind {
        if preferredMode == .clipboardOnly {
            ClipboardOnlyInjector.writePlainText(text, to: pasteboard, markTransient: false)
            return .copied
        }

        if SecureInputDetector.isSecureInputActive() {
            ClipboardOnlyInjector.writePlainText(text, to: pasteboard, markTransient: false)
            return .copiedFallbackSecureInput
        }

        guard AXIsProcessTrusted() else {
            ClipboardOnlyInjector.writePlainText(text, to: pasteboard, markTransient: false)
            return .copiedFallbackNoAccessibility
        }

        let snapshot = PasteboardSnapshot.capture(from: pasteboard)
        ClipboardOnlyInjector.writePlainText(text, to: pasteboard, markTransient: true)
        let writtenChangeCount = pasteboard.changeCount

        guard postCommandV() else {
            ClipboardOnlyInjector.writePlainText(text, to: pasteboard, markTransient: false)
            return .copiedFallbackNoAccessibility
        }

        let delayNs = UInt64(max(60, min(1000, restoreDelayMs))) * 1_000_000
        try? await Task.sleep(nanoseconds: delayNs)

        // Restore only when no external app has modified the clipboard in the meantime.
        if pasteboard.changeCount == writtenChangeCount {
            snapshot.restore(to: pasteboard)
        }
        return .pasted
    }

    private func postCommandV() -> Bool {
        guard let source = CGEventSource(stateID: .hidSystemState),
              let keyDown = CGEvent(keyboardEventSource: source, virtualKey: 0x09, keyDown: true),
              let keyUp = CGEvent(keyboardEventSource: source, virtualKey: 0x09, keyDown: false) else {
            return false
        }
        keyDown.flags = .maskCommand
        keyUp.flags = .maskCommand
        keyDown.post(tap: .cghidEventTap)
        keyUp.post(tap: .cghidEventTap)
        return true
    }
}
