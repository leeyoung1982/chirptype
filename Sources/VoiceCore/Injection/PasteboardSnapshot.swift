import AppKit
import Foundation

@MainActor
public struct PasteboardSnapshot {
    private struct ItemPayload {
        let entries: [(type: NSPasteboard.PasteboardType, data: Data)]
    }

    private let items: [ItemPayload]

    private init(items: [ItemPayload]) {
        self.items = items
    }

    public static func capture(from pasteboard: NSPasteboard = .general) -> PasteboardSnapshot {
        let rawItems = pasteboard.pasteboardItems ?? []
        var captured: [ItemPayload] = []
        captured.reserveCapacity(rawItems.count)

        for item in rawItems {
            var entries: [(NSPasteboard.PasteboardType, Data)] = []
            for type in item.types {
                if let data = item.data(forType: type) {
                    entries.append((type, data))
                }
            }
            if !entries.isEmpty {
                captured.append(ItemPayload(entries: entries))
            }
        }
        return PasteboardSnapshot(items: captured)
    }

    public func restore(to pasteboard: NSPasteboard = .general) {
        pasteboard.clearContents()
        guard !items.isEmpty else { return }

        var restoredItems: [NSPasteboardItem] = []
        restoredItems.reserveCapacity(items.count)

        for payload in items {
            let newItem = NSPasteboardItem()
            for entry in payload.entries {
                newItem.setData(entry.data, forType: entry.type)
            }
            restoredItems.append(newItem)
        }
        pasteboard.writeObjects(restoredItems)
    }
}
