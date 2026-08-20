import Foundation

/// A single note. `content` holds flattened RTFD data so styling, colors and
/// pasted images survive a round trip; `plainText` is kept alongside it so
/// search never has to decode rich text.
struct Note: Identifiable, Hashable {
    let id: UUID
    var title: String
    var content: Data
    var plainText: String
    var created: Date
    var modified: Date
    var isPinned: Bool

    static func newEmpty(date: Date = Date()) -> Note {
        Note(
            id: UUID(),
            title: "",
            content: RichText.emptyDocument(),
            plainText: "",
            created: date,
            modified: date,
            isPinned: false
        )
    }

    var displayTitle: String {
        title.isEmpty ? String(localized: "New Note") : title
    }

    var snippet: String {
        let lines = plainText
            .split(separator: "\n", omittingEmptySubsequences: false)
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty }
        guard lines.count > 1 else { return "" }
        return lines.dropFirst().joined(separator: " ")
    }

    var wordCount: Int {
        plainText.split { $0.isWhitespace || $0.isNewline }.count
    }

    func hash(into hasher: inout Hasher) {
        hasher.combine(id)
    }

    static func == (lhs: Note, rhs: Note) -> Bool {
        lhs.id == rhs.id
            && lhs.modified == rhs.modified
            && lhs.isPinned == rhs.isPinned
            && lhs.title == rhs.title
            && lhs.plainText == rhs.plainText
    }

    /// Derives the title from the first non-empty line, the way Notes.app does.
    static func derivedTitle(from plainText: String) -> String {
        let firstLine = plainText
            .split(separator: "\n", omittingEmptySubsequences: false)
            .first { !$0.trimmingCharacters(in: .whitespaces).isEmpty }
        guard let firstLine else { return "" }
        let trimmed = firstLine.trimmingCharacters(in: .whitespaces)
        return String(trimmed.prefix(120))
    }
}
