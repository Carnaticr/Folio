import SwiftUI

/// Spotlight-style jump-to-note. Searches titles and full body text of every
/// note, no matter which one is currently open.
struct QuickOpenView: View {
    @Environment(NoteLibrary.self) private var library
    @Environment(\.dismiss) private var dismiss

    @State private var query = ""
    @State private var highlighted = 0
    @FocusState private var isFocused: Bool

    private var results: [SearchResult] {
        Array(NoteSearch.results(in: library.notes, query: query).prefix(30))
    }

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 8) {
                Image(systemName: "magnifyingglass")
                    .foregroundStyle(.secondary)
                TextField("Jump to a note…", text: $query)
                    .textFieldStyle(.plain)
                    .font(.system(size: 17))
                    .focused($isFocused)
                    .onSubmit(openHighlighted)
                    .onChange(of: query) { highlighted = 0 }
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 13)

            Divider()

            if results.isEmpty {
                Text(query.isEmpty ? "Start typing to search" : "No matches")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 26)
            } else {
                ScrollViewReader { proxy in
                    ScrollView {
                        LazyVStack(spacing: 0) {
                            ForEach(Array(results.enumerated()), id: \.element.id) { index, result in
                                row(result, isHighlighted: index == highlighted)
                                    .id(index)
                                    .contentShape(Rectangle())
                                    .onTapGesture { open(result.note.id) }
                            }
                        }
                    }
                    .frame(maxHeight: 320)
                    .onChange(of: highlighted) { proxy.scrollTo(highlighted) }
                }
            }
        }
        .frame(width: 560)
        .background(Color(nsColor: .windowBackgroundColor))
        .onAppear { isFocused = true }
        .onExitCommand { dismiss() }
        .onKeyPress(.downArrow) {
            highlighted = min(highlighted + 1, max(results.count - 1, 0))
            return .handled
        }
        .onKeyPress(.upArrow) {
            highlighted = max(highlighted - 1, 0)
            return .handled
        }
    }

    private func row(_ result: SearchResult, isHighlighted: Bool) -> some View {
        HStack(spacing: 10) {
            Image(systemName: result.note.isPinned ? "pin.fill" : "doc.text")
                .foregroundStyle(isHighlighted ? .white : .secondary)
                .frame(width: 16)
            VStack(alignment: .leading, spacing: 1) {
                Text(result.note.displayTitle)
                    .font(.system(size: 13, weight: .medium))
                    .lineLimit(1)
                Text(result.snippet)
                    .font(.system(size: 11))
                    .foregroundStyle(isHighlighted ? .white.opacity(0.8) : .secondary)
                    .lineLimit(1)
            }
            Spacer()
            Text(DateDisplay.compact(result.note.modified))
                .font(.system(size: 11))
                .foregroundStyle(isHighlighted ? .white.opacity(0.8) : .secondary)
        }
        .foregroundStyle(isHighlighted ? Color.white : Color.primary)
        .padding(.horizontal, 16)
        .padding(.vertical, 7)
        .background(isHighlighted ? Color.accentColor : .clear)
    }

    private func openHighlighted() {
        guard results.indices.contains(highlighted) else { return }
        open(results[highlighted].note.id)
    }

    private func open(_ id: Note.ID) {
        library.selectedNoteID = id
        dismiss()
    }
}
