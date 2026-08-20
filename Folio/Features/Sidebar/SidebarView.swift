import SwiftUI

struct SidebarView: View {
    @Environment(NoteLibrary.self) private var library
    @FocusState private var isSearchFocused: Bool

    var body: some View {
        @Bindable var library = library
        let results = library.results

        VStack(spacing: 0) {
            SearchField(text: $library.searchText, isFocused: $isSearchFocused)
                .padding(.horizontal, 10)
                .padding(.vertical, 8)

            Divider()

            if results.isEmpty {
                emptyResults
            } else {
                List(selection: $library.selectedNoteID) {
                    ForEach(results) { result in
                        NoteRow(result: result, isSearching: library.isSearching)
                            .tag(result.id)
                            .contextMenu {
                                rowMenu(for: result.note)
                            }
                    }
                }
                .listStyle(.sidebar)
                .onDeleteCommand {
                    library.requestDeleteSelected()
                }
            }

            Divider()
            StatusBar()
        }
        .onChange(of: library.searchFocusToken) {
            isSearchFocused = true
        }
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Button {
                    library.createNote()
                } label: {
                    Label("New Note", systemImage: "square.and.pencil")
                }
                .help("New note (⌘N)")
            }
        }
    }

    private var emptyResults: some View {
        VStack(spacing: 8) {
            Spacer()
            Image(systemName: library.isSearching ? "magnifyingglass" : "tray")
                .font(.system(size: 26, weight: .light))
                .foregroundStyle(.tertiary)
            Text(library.isSearching ? "No Matches" : "No Notes Yet")
                .font(.subheadline)
                .foregroundStyle(.secondary)
            Spacer()
        }
        .frame(maxWidth: .infinity)
    }

    @ViewBuilder
    private func rowMenu(for note: Note) -> some View {
        Button(note.isPinned ? "Unpin" : "Pin") { library.togglePin(note.id) }
        Button("Duplicate") { library.duplicate(note.id) }
        Divider()
        Menu("Export As") {
            ForEach(ExportFormat.allCases) { format in
                Button(format.label) { exportNote(note, as: format) }
            }
        }
        Divider()
        Button("Delete", role: .destructive) { library.deletionRequest = [note.id] }
    }

    private func exportNote(_ note: Note, as format: ExportFormat) {
        library.flushPendingSaves()
        do {
            try Exporter.export(note: note, format: format)
        } catch {
            NSSound.beep()
        }
    }
}

private struct SearchField: View {
    @Binding var text: String
    var isFocused: FocusState<Bool>.Binding

    var body: some View {
        HStack(spacing: 6) {
            Image(systemName: "magnifyingglass")
                .foregroundStyle(.secondary)
                .font(.system(size: 12))
            TextField("Search all notes", text: $text)
                .textFieldStyle(.plain)
                .focused(isFocused)
                .onExitCommand { text = "" }
            if !text.isEmpty {
                Button {
                    text = ""
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .foregroundStyle(.tertiary)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Clear search")
            }
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 5)
        .background(Color(nsColor: .controlBackgroundColor), in: RoundedRectangle(cornerRadius: 7))
        .overlay {
            RoundedRectangle(cornerRadius: 7)
                .strokeBorder(Color(nsColor: .separatorColor), lineWidth: 0.5)
        }
    }
}

private struct NoteRow: View {
    let result: SearchResult
    let isSearching: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 3) {
            HStack(spacing: 5) {
                if result.note.isPinned {
                    Image(systemName: "pin.fill")
                        .font(.system(size: 9))
                        .foregroundStyle(.orange)
                }
                Text(result.note.displayTitle)
                    .font(.system(size: 13, weight: .semibold))
                    .lineLimit(1)
            }
            HStack(spacing: 6) {
                Text(DateDisplay.compact(result.note.modified))
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)
                    .layoutPriority(1)
                Text(result.snippet)
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
        }
        .padding(.vertical, 3)
        .accessibilityElement(children: .combine)
        .accessibilityLabel(
            Text("\(result.note.displayTitle), edited \(DateDisplay.full(result.note.modified))")
        )
    }
}

private struct StatusBar: View {
    @Environment(NoteLibrary.self) private var library

    var body: some View {
        HStack(spacing: 6) {
            Image(systemName: library.storage?.mode == .iCloud ? "icloud" : "internaldrive")
                .font(.system(size: 10))
            Text(library.storage?.mode.title ?? "")
                .font(.system(size: 10))
            Spacer()
            Text("\(library.notes.count) notes")
                .font(.system(size: 10))
        }
        .foregroundStyle(.secondary)
        .padding(.horizontal, 12)
        .padding(.vertical, 5)
    }
}
