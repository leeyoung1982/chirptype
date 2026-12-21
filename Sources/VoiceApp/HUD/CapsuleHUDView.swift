import SwiftUI
import VoiceCore

struct CapsuleHUDView: View {
    let coordinator: VoiceSessionCoordinator

    var body: some View {
        ZStack {
            if coordinator.state != .idle {
                capsuleContent
                    .padding(.horizontal, 16)
                    .padding(.vertical, 10)
                    .background(
                        Capsule(style: .continuous)
                            .fill(.ultraThinMaterial)
                            .overlay(
                                Capsule(style: .continuous)
                                    .strokeBorder(borderColor, lineWidth: 1)
                            )
                            .shadow(color: .black.opacity(0.22), radius: 12, y: 4)
                    )
                    .transition(.scale(scale: 0.88).combined(with: .opacity))
            }
        }
        .frame(
            width: FloatingCapsulePanel.fixedSize.width,
            height: FloatingCapsulePanel.fixedSize.height
        )
        .animation(.spring(response: 0.28, dampingFraction: 0.82), value: coordinator.state)
    }

    private var borderColor: Color {
        switch coordinator.state {
        case .recording:
            return Color.red.opacity(0.45)
        case .completed(let kind, _) where kind.isFallback:
            return Color.orange.opacity(0.6)
        case .completed:
            return Color.green.opacity(0.45)
        case .failed:
            return Color.red.opacity(0.6)
        default:
            return Color.white.opacity(0.2)
        }
    }

    @ViewBuilder
    private var capsuleContent: some View {
        switch coordinator.state {
        case .idle:
            EmptyView()

        case .recording(let modeName, let modeIcon, let triggerKind, let startedAt):
            HStack(spacing: 10) {
                Circle()
                    .fill(Color.red)
                    .frame(width: 8, height: 8)

                HStack(spacing: 4) {
                    Image(systemName: modeIcon)
                        .font(.system(size: 11, weight: .semibold))
                    Text(modeName)
                        .font(.system(size: 12, weight: .semibold))
                        .lineLimit(1)
                }
                .foregroundStyle(.primary)

                WaveformBarsView(levels: coordinator.rmsHistory)

                TimelineView(.periodic(from: .now, by: 0.2)) { context in
                    let elapsed = max(0, Int(context.date.timeIntervalSince(startedAt)))
                    Text(String(format: "%d:%02d", elapsed / 60, elapsed % 60))
                        .font(.system(size: 11, weight: .medium, design: .monospaced))
                        .foregroundStyle(.secondary)
                        .frame(minWidth: 30, alignment: .trailing)
                }

                Text(triggerKind.badgeText)
                    .font(.system(size: 9, weight: .bold, design: .rounded))
                    .padding(.horizontal, 5)
                    .padding(.vertical, 2)
                    .background(Capsule().fill(Color.primary.opacity(0.12)))
                    .foregroundStyle(.secondary)
            }

        case .transcribing(let modeName):
            HStack(spacing: 8) {
                ProgressView()
                    .controlSize(.small)
                Text("转写中 · \(modeName)")
                    .font(.system(size: 12, weight: .medium))
                    .lineLimit(1)
            }

        case .transforming(let modeName):
            HStack(spacing: 8) {
                ProgressView()
                    .controlSize(.small)
                Text("处理中 · \(modeName)")
                    .font(.system(size: 12, weight: .medium))
                    .lineLimit(1)
            }

        case .delivering:
            HStack(spacing: 8) {
                ProgressView()
                    .controlSize(.small)
                Text("正在写入...")
                    .font(.system(size: 12, weight: .medium))
            }

        case .completed(let kind, _):
            HStack(spacing: 7) {
                Image(systemName: kind.isFallback ? "lock.shield" : "checkmark.circle.fill")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(kind.isFallback ? Color.orange : Color.green)
                Text(kind.badgeText)
                    .font(.system(size: 12, weight: .medium))
                    .lineLimit(1)
            }

        case .failed(let message):
            HStack(spacing: 7) {
                Image(systemName: "exclamationmark.triangle.fill")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(Color.red)
                Text(message)
                    .font(.system(size: 12, weight: .medium))
                    .lineLimit(1)
                    .truncationMode(.tail)
            }
            .frame(maxWidth: 350)
        }
    }
}

private struct WaveformBarsView: View {
    let levels: [Float]

    var body: some View {
        HStack(spacing: 2) {
            ForEach(Array(levels.enumerated()), id: \.offset) { _, level in
                Capsule()
                    .fill(Color.primary.opacity(0.85))
                    .frame(width: 2.5, height: max(3, CGFloat(level) * 20))
            }
        }
        .frame(height: 22)
        .animation(.linear(duration: 0.06), value: levels)
    }
}
