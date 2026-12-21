import AppKit
import Observation
import SwiftUI
import VoiceCore

@MainActor
final class HUDController {
    private let coordinator: VoiceSessionCoordinator
    private let panel: FloatingCapsulePanel
    private var hideWorkItem: DispatchWorkItem?

    init(coordinator: VoiceSessionCoordinator) {
        self.coordinator = coordinator
        let hostingView = NSHostingView(rootView: CapsuleHUDView(coordinator: coordinator))
        hostingView.frame = NSRect(origin: .zero, size: FloatingCapsulePanel.fixedSize)
        self.panel = FloatingCapsulePanel(contentView: hostingView)
        observeState()
    }

    private func observeState() {
        withObservationTracking {
            _ = coordinator.state
        } onChange: { [weak self] in
            Task { @MainActor [weak self] in
                guard let self else { return }
                self.syncVisibility()
                self.observeState()
            }
        }
    }

    private func syncVisibility() {
        hideWorkItem?.cancel()
        if coordinator.state == .idle {
            let item = DispatchWorkItem { [weak self] in
                guard let self, self.coordinator.state == .idle else { return }
                self.panel.orderOut(nil)
            }
            hideWorkItem = item
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.3, execute: item)
        } else {
            positionOnActiveScreen()
            panel.orderFrontRegardless()
        }
    }

    private func positionOnActiveScreen() {
        let mouseLocation = NSEvent.mouseLocation
        let screen = NSScreen.screens.first(where: { NSMouseInRect(mouseLocation, $0.frame, false) })
            ?? NSScreen.main
        guard let screen else { return }

        let visible = screen.visibleFrame
        let size = FloatingCapsulePanel.fixedSize
        let x = visible.midX - size.width / 2
        let y: CGFloat
        switch coordinator.settings.hudPosition {
        case .topCenter:
            y = visible.maxY - size.height - 14
        case .bottomCenter:
            y = visible.minY + 34
        }
        panel.setFrameOrigin(NSPoint(x: x, y: y))
    }
}
