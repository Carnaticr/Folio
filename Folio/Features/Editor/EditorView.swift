import SwiftUI

struct EditorView: View {
    @Environment(NoteLibrary.self) private var library
    let note: Note

    @AppStorage("checksSpelling") private var checksSpelling = true
    @AppStorage("smartSubstitutions") private var smartSubstitutions = true

    var body: some View {
        VStack(spacing: 0) {
            FormatBar()
            Divider()
            RichTextEditor(
                note: note,
                library: library,
                checksSpelling: checksSpelling,
                usesSmartSubstitutions: smartSubstitutions
            )
            Divider()
            footer
        }
        .background(Color(nsColor: .textBackgroundColor))
        .navigationTitle(note.displayTitle)
        .navigationSubtitle(DateDisplay.full(note.modified))
        .toolbar {
            ToolbarItemGroup(placement: .primaryAction) {
                Button {
                    library.togglePin(note.id)
                } label: {
                    Label("Pin", systemImage: note.isPinned ? "pin.fill" : "pin")
                }
                .help(note.isPinned ? "Unpin note" : "Pin note")

                Menu {
                    ForEach(ExportFormat.allCases) { format in
                        Button(format.label) { export(as: format) }
                    }
                    Divider()
                    Button("Print…") {
                        library.flushPendingSaves()
                        if let current = library.note(id: note.id) {
                            Exporter.print(note: current)
                        }
                    }
                } label: {
                    Label("Export", systemImage: "square.and.arrow.up")
                }
                .help("Export this note")
            }
        }
    }

    private var footer: some View {
        HStack(spacing: 12) {
            Text("\(note.wordCount) words")
            Text("\(note.plainText.count) characters")
            Spacer()
            Text("Edited \(DateDisplay.full(note.modified))")
        }
        .font(.system(size: 11))
        .foregroundStyle(.secondary)
        .padding(.horizontal, 14)
        .padding(.vertical, 6)
        .background(.bar)
    }

    private func export(as format: ExportFormat) {
        library.flushPendingSaves()
        guard let current = library.note(id: note.id) else { return }
        do {
            try Exporter.export(note: current, format: format)
        } catch {
            NSSound.beep()
        }
    }
}
