import SwiftUI
import VoiceCore

struct HistoryView: View {
    @Bindable var coordinator: VoiceSessionCoordinator
    @State private var expandedIDs: Set<UUID> = []

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Text("最近 \(coordinator.history.count) 条转写记录（最多保留 20 条）")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                Spacer()
                Button("清空全部") {
                    coordinator.clearHistory()
                    expandedIDs.removeAll()
                }
                .disabled(coordinator.history.isEmpty)
            }
            .padding(12)

            Divider()

            if coordinator.history.isEmpty {
                ContentUnavailableView(
                    "暂无转写历史",
                    systemImage: "waveform",
                    description: Text("触发语音输入后，最近 20 条结果会保存在本地供随时回捞复制。")
                )
            } else {
                List(coordinator.history) { item in
                    VStack(alignment: .leading, spacing: 6) {
                        HStack(spacing: 8) {
                            Text(item.modeName)
                                .font(.caption.weight(.semibold))
                                .padding(.horizontal, 6)
                                .padding(.vertical, 2)
                                .background(Capsule().fill(Color.accentColor.opacity(0.14)))

                            Text(item.deliveryKind.badgeText)
                                .font(.caption)
                                .foregroundStyle(item.deliveryKind.isFallback ? .orange : .secondary)

                            Text(String(format: "%.1fs", item.durationSeconds))
                                .font(.caption.monospacedDigit())
                                .foregroundStyle(.secondary)

                            Text(item.timestamp, format: .dateTime.month().day().hour().minute().second())
                                .font(.caption)
                                .foregroundStyle(.tertiary)

                            Spacer()

                            Button("复制") {
                                coordinator.copyHistoryItem(item)
                            }
                            .controlSize(.small)

                            Button {
                                coordinator.deleteHistoryItem(id: item.id)
                            } label: {
                                Image(systemName: "trash")
                            }
                            .buttonStyle(.plain)
                            .foregroundStyle(.secondary)
                            .help("删除")
                        }

                        Text(item.finalText)
                            .font(.body)
                            .textSelection(.enabled)

                        if item.rawTranscript != item.finalText {
                            DisclosureGroup(
                                isExpanded: Binding(
                                    get: { expandedIDs.contains(item.id) },
                                    set: { expanded in
                                        if expanded {
                                            expandedIDs.insert(item.id)
                                        } else {
                                            expandedIDs.remove(item.id)
                                        }
                                    }
                                )
                            ) {
                                Text(item.rawTranscript)
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                                    .textSelection(.enabled)
                                    .padding(.top, 2)
                            } label: {
                                Text("查看原始 ASR 转写")
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }
                        }
                    }
                    .padding(.vertical, 4)
                }
            }
        }
    }
}
