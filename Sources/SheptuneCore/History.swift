import Foundation

/// The most recent dictations, kept in a local JSON file so a failed paste can be recovered.
public struct History: Sendable {
    public struct Entry: Codable, Sendable, Equatable, Identifiable {
        public var id: UUID
        public var date: Date
        public var text: String
    }

    public static let limit = 10

    public let fileURL: URL

    public init(fileURL: URL) {
        self.fileURL = fileURL
    }

    public func load() -> [Entry] {
        guard let data = try? Data(contentsOf: fileURL) else { return [] }
        return (try? JSONDecoder().decode([Entry].self, from: data)) ?? []
    }

    /// Adds the text as the newest entry and returns the updated list.
    @discardableResult
    public func add(_ text: String, date: Date = Date()) -> [Entry] {
        var entries = load()
        entries.insert(Entry(id: UUID(), date: date, text: text), at: 0)
        entries = Array(entries.prefix(Self.limit))
        save(entries)
        return entries
    }

    public func clear() {
        try? FileManager.default.removeItem(at: fileURL)
    }

    private func save(_ entries: [Entry]) {
        try? FileManager.default.createDirectory(
            at: fileURL.deletingLastPathComponent(), withIntermediateDirectories: true)
        guard let data = try? JSONEncoder().encode(entries) else { return }
        try? data.write(to: fileURL, options: [.atomic, .completeFileProtection])
    }
}
