import AppKit

/// Fixed-bounds non-activating floating panel that never steals focus across Spaces
/// or full-screen apps. SwiftUI handles all inner pill morphing.
final class FloatingCapsulePanel: NSPanel {
    static let fixedSize = NSSize(width: 420, height: 72)

    init(contentView: NSView) {
        super.init(
            contentRect: NSRect(origin: .zero, size: Self.fixedSize),
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )
        level = .statusBar
        collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle]
        isOpaque = false
        backgroundColor = .clear
        hasShadow = false
        hidesOnDeactivate = false
        ignoresMouseEvents = true
        becomesKeyOnlyIfNeeded = true
        isMovable = false
        isReleasedWhenClosed = false
        self.contentView = contentView
    }

    override var canBecomeKey: Bool { false }
    override var canBecomeMain: Bool { false }
}
