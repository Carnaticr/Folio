import Foundation

struct SearchResult: Identifiable, Hashable {
    let note: Note
    /// Snippet with the matched term emphasised, ready to render in a `Text`.
    let snippet: AttributedString

    var id: Note.ID { note.id }
}

/// Instant, in-memory search across every note. `plainText` is kept on each note
/// precisely so this stays a linear scan over strings with no rich-text decoding.
enum NoteSearch {
    private static let options: String.CompareOptions = [.caseInsensitive, .diacriticInsensitive]

    static func results(in notes: [Note], query rawQuery: String) -> [SearchResult] {
        let query = rawQuery.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !query.isEmpty else {
            return notes.map { SearchResult(note: $0, snippet: AttributedString($0.snippet)) }
        }

        var scored: [(result: SearchResult, score: Int)] = []
        for note in notes {
            let titleRange = note.title.range(of: query, options: options)
            let bodyRange = note.plainText.range(of: query, options: options)
            guard titleRange != nil || bodyRange != nil else { continue }

            let score = (titleRange != nil ? 0 : 1)
                + (note.title.range(of: query, options: options.union(.anchored)) != nil ? -1 : 0)
            scored.append((SearchResult(note: note, snippet: snippet(for: note, query: query)), score))
        }

        return scored
            .sorted { lhs, rhs in
                if lhs.score != rhs.score { return lhs.score < rhs.score }
                if lhs.result.note.isPinned != rhs.result.note.isPinned { return lhs.result.note.isPinned }
                return lhs.result.note.modified > rhs.result.note.modified
            }
            .map(\.result)
    }

    /// Windows the body text around the first match so long notes still show
    /// useful context, with the match itself emphasised.
    private static func snippet(for note: Note, query: String) -> AttributedString {
        let flattened = note.plainText
            .replacingOccurrences(of: "\n", with: " ")
            .replacingOccurrences(of: "\t", with: " ")
        let condensed = flattened.split(separator: " ").joined(separator: " ")

        guard let match = condensed.range(of: query, options: options) else {
            return AttributedString(note.snippet)
        }

        let lead = 32
        let start = condensed.index(match.lowerBound, offsetBy: -lead, limitedBy: condensed.startIndex)
            ?? condensed.startIndex
        let end = condensed.index(match.upperBound, offsetBy: 120, limitedBy: condensed.endIndex)
            ?? condensed.endIndex

        var text = String(condensed[start..<end])
        if start != condensed.startIndex { text = "…" + text }
        if end != condensed.endIndex { text += "…" }

        var attributed = AttributedString(text)
        if let highlight = attributed.range(of: query, options: options) {
            attributed[highlight].inlinePresentationIntent = .stronglyEmphasized
        }
        return attributed
    }
}
