import AppKit
import SwiftUI
import VoiceCore

struct HotKeyRecorderView: View {
    @Binding var binding: HotKeyBinding?
    var placeholder: String = "未设置"
    @State private var isRecording = false
    @State private var eventMonitor: Any?

    var body: some View {
        HStack(spacing: 6) {
            Button(action: toggleRecording) {
                Text(buttonTitle)
                    .font(.system(size: 12, weight: .medium, design: .monospaced))
                    .frame(minWidth: 96)
            }
            .buttonStyle(.bordered)
            .tint(isRecording ? .accentColor : nil)

            if binding != nil {
                Button {
                    stopRecording()
                    binding = nil
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .foregroundStyle(.secondary)
                }
                .buttonStyle(.plain)
                .help("清除快捷键")
            }
        }
        .onDisappear(perform: stopRecording)
    }

    private var buttonTitle: String {
        if isRecording {
            return "请按下组合键..."
        }
        return binding?.displayString ?? placeholder
    }

    private func toggleRecording() {
        if isRecording {
            stopRecording()
        } else {
            startRecording()
        }
    }

    private func startRecording() {
        isRecording = true
        eventMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { event in
            // Escape cancels recording without modifying current binding.
            if event.keyCode == 53 {
                stopRecording()
                return nil
            }

            let cgFlags = Self.cgEventFlags(from: event.modifierFlags)
            guard !cgFlags.isEmpty else {
                NSSound.beep()
                return nil
            }

            binding = HotKeyBinding(keyCode: event.keyCode, flags: cgFlags)
            stopRecording()
            return nil
        }
    }

    private func stopRecording() {
        isRecording = false
        if let monitor = eventMonitor {
            NSEvent.removeMonitor(monitor)
            eventMonitor = nil
        }
    }

    private static func cgEventFlags(from flags: NSEvent.ModifierFlags) -> CGEventFlags {
        var result: CGEventFlags = []
        if flags.contains(.control) { result.insert(.maskControl) }
        if flags.contains(.option) { result.insert(.maskAlternate) }
        if flags.contains(.shift) { result.insert(.maskShift) }
        if flags.contains(.command) { result.insert(.maskCommand) }
        return result
    }
}
