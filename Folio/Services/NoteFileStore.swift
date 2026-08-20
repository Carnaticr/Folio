import Foundation

/// On-disk representation of a note. One JSON file per note keeps writes atomic
/// and makes each note an independent unit for iCloud sync, so two Macs editing
/// different notes never collide.
struct NoteFile: Codable, Sendable {
    var version: Int = 1
    var id: UUID
    var title: String
    var plainText: String
    var content: Data
    var created: Date
    var modified: Date
    var isPinned: Bool

    init(_ note: Note) {
        self.id = note.id
        self.title = note.title
        self.plainText = note.plainText
        self.content = note.content
        self.created = note.created
        self.modified = note.modified
        self.isPinned = note.isPinned
    }

    var note: Note {
        Note(
            id: id,
            title: title,
            content: content,
            plainText: plainText,
            created: created,
            modified: modified,
            isPinned: isPinned
        )
    }
}

enum NoteStoreError: LocalizedError {
    case unreadableDirectory(URL)

    var errorDescription: String? {
        switch self {
        case .unreadableDirectory(let url):
            return String(localized: "Folio couldn't read the notes folder at \(url.path).")
        }
    }
}

/// File-system persistence. All methods are safe to call off the main thread and
/// use `NSFileCoordinator` so iCloud sees consistent reads and writes.
final class NoteFileStore: @unchecked Sendable {
    static let fileExtension = "folionote"

    let directory: URL

    init(directory: URL) throws {
        self.directory = directory
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
    }

    func url(for id: UUID) -> URL {
        directory
            .appendingPathComponent(id.uuidString)
            .appendingPathExtension(Self.fileExtension)
    }

    func loadAll() throws -> [NoteFile] {
        let contents = try FileManager.default.contentsOfDirectory(
            at: directory,
            includingPropertiesForKeys: [.isRegularFileKey],
            options: [.skipsHiddenFiles]
        )
        let decoder = Self.makeDecoder()
        return contents
            .filter { $0.pathExtension == Self.fileExtension }
            .compactMap { url in
                guard let data = coordinatedRead(url) else { return nil }
                return try? decoder.decode(NoteFile.self, from: data)
            }
    }

    func write(_ file: NoteFile) throws {
        let data = try Self.makeEncoder().encode(file)
        let target = url(for: file.id)
        var coordinationError: NSError?
        var writeError: Error?
        NSFileCoordinator().coordinate(
            writingItemAt: target,
            options: .forReplacing,
            error: &coordinationError
        ) { url in
            do {
                try data.write(to: url, options: .atomic)
            } catch {
                writeError = error
            }
        }
        if let coordinationError { throw coordinationError }
        if let writeError { throw writeError }
    }

    func delete(id: UUID) throws {
        let target = url(for: id)
        guard FileManager.default.fileExists(atPath: target.path) else { return }
        var coordinationError: NSError?
        var removeError: Error?
        NSFileCoordinator().coordinate(
            writingItemAt: target,
            options: .forDeleting,
            error: &coordinationError
        ) { url in
            do {
                try FileManager.default.removeItem(at: url)
            } catch {
                removeError = error
            }
        }
        if let coordinationError { throw coordinationError }
        if let removeError { throw removeError }
    }

    /// Copies every note file that the destination doesn't already have.
    /// Used when the user switches between local and iCloud storage.
    func migrate(to destination: NoteFileStore) throws {
        for file in try loadAll() {
            let target = destination.url(for: file.id)
            if FileManager.default.fileExists(atPath: target.path) { continue }
            try destination.write(file)
        }
    }

    private func coordinatedRead(_ url: URL) -> Data? {
        var result: Data?
        var coordinationError: NSError?
        NSFileCoordinator().coordinate(
            readingItemAt: url,
            options: .withoutChanges,
            error: &coordinationError
        ) { url in
            result = try? Data(contentsOf: url)
        }
        return result
    }

    private static func makeEncoder() -> JSONEncoder {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        return encoder
    }

    private static func makeDecoder() -> JSONDecoder {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return decoder
    }
}
