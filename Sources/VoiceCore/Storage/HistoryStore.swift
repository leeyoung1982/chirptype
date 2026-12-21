import Foundation

public final class HistoryStore: Sendable {
    public let directoryURL: URL
    public let maxItems: Int
    public var fileURL: URL { directoryURL.appendingPathComponent("history.json") }

    public init(
        directoryURL: URL = ConfigStore.defaultDirectoryURL(),
        maxItems: Int = 20
    ) {
        self.directoryURL = directoryURL
        self.maxItems = max(1, maxItems)
    }

    public func load() -> [HistoryItem] {
        guard let data = try? Data(contentsOf: fileURL),
              let decoded = try? makeDecoder().decode([HistoryItem].self, from: data) else {
            return []
        }
        return Array(decoded.prefix(maxItems))
    }

    @discardableResult
    public func append(_ item: HistoryItem, to current: [HistoryItem]) throws -> [HistoryItem] {
        var updated = current
        updated.insert(item, at: 0)
        if updated.count > maxItems {
            updated = Array(updated.prefix(maxItems))
        }
        try persist(updated)
        return updated
    }

    @discardableResult
    public func delete(id: UUID, from current: [HistoryItem]) throws -> [HistoryItem] {
        let updated = current.filter { $0.id != id }
        try persist(updated)
        return updated
    }

    public func clear() throws {
        try persist([])
    }

    private func persist(_ items: [HistoryItem]) throws {
        try FileManager.default.createDirectory(at: directoryURL, withIntermediateDirectories: true)
        let data = try makeEncoder().encode(items)
        try data.write(to: fileURL, options: .atomic)
    }

    private func makeEncoder() -> JSONEncoder {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        encoder.dateEncodingStrategy = .iso8601
        return encoder
    }

    private func makeDecoder() -> JSONDecoder {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return decoder
    }
}
