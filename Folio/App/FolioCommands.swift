import AppKit
import SwiftUI

struct FolioCommands: Commands {
    let library: NoteLibrary

    var body: some Commands {
        CommandGroup(replacing: .newItem) {
            Button("New Note") { library.createNote() }
                .keyboardShortcut("n")
        }

        CommandGroup(after: .newItem) {
            Divider()
            Menu("Export As") {
                ForEach(ExportFormat.allCases) { format in
                    Button(format.label) { export(format) }
                }
            }
            .disabled(library.selectedNote == nil)

            Button("Print…") {
                library.flushPendingSaves()
                guard let note = library.selectedNote else { return }
                Exporter.print(note: note)
            }
            .keyboardShortcut("p")
            .disabled(library.selectedNote == nil)

            Divider()

            Button("Delete Note") { library.requestDeleteSelected() }
                .keyboardShortcut(.delete, modifiers: .command)
                .disabled(library.selectedNote == nil)

            Button(library.selectedNote?.isPinned == true ? "Unpin Note" : "Pin Note") {
                if let id = library.selectedNoteID { library.togglePin(id) }
            }
            .keyboardShortcut("p", modifiers: [.command, .control])
            .disabled(library.selectedNote == nil)

            Button("Reveal Notes Folder in Finder") { library.revealStorageInFinder() }
        }

        CommandGroup(after: .textEditing) {
            Divider()
            Button("Find in All Notes") { library.requestSearchFocus() }
                .keyboardShortcut("f")
            Button("Quick Open…") { library.activeSheet = .quickOpen }
                .keyboardShortcut("o", modifiers: [.command, .shift])
        }

        CommandMenu("Format") {
            Button("Bold") { library.format.toggleBold() }
                .keyboardShortcut("b")
            Button("Italic") { library.format.toggleItalic() }
                .keyboardShortcut("i")
            Button("Underline") { library.format.toggleUnderline() }
                .keyboardShortcut("u")
            Button("Strikethrough") { library.format.toggleStrikethrough() }
                .keyboardShortcut("x", modifiers: [.command, .shift])

            Divider()

            Menu("Style") {
                Button("Title") { library.format.apply(style: .title) }
                    .keyboardShortcut("1", modifiers: [.command, .option])
                Button("Heading") { library.format.apply(style: .heading) }
                    .keyboardShortcut("2", modifiers: [.command, .option])
                Button("Subheading") { library.format.apply(style: .subheading) }
                    .keyboardShortcut("3", modifiers: [.command, .option])
                Button("Body") { library.format.apply(style: .body) }
                    .keyboardShortcut("0", modifiers: [.command, .option])
                Button("Monospaced") { library.format.apply(style: .monospaced) }
                    .keyboardShortcut("4", modifiers: [.command, .option])
            }

            Menu("Lists") {
                Button("Bulleted List") { library.format.toggleList(.bullet) }
                    .keyboardShortcut("8", modifiers: [.command, .shift])
                Button("Numbered List") { library.format.toggleList(.numbered) }
                    .keyboardShortcut("7", modifiers: [.command, .shift])
            }

            Menu("Alignment") {
                Button("Align Left") { library.format.setAlignment(.left) }
                    .keyboardShortcut("[", modifiers: [.command, .shift])
                Button("Center") { library.format.setAlignment(.center) }
                    .keyboardShortcut("\\", modifiers: [.command, .shift])
                Button("Align Right") { library.format.setAlignment(.right) }
                    .keyboardShortcut("]", modifiers: [.command, .shift])
                Button("Justify") { library.format.setAlignment(.justified) }
            }

            Divider()

            Button("Bigger") { library.format.adjustFontSize(by: 1) }
                .keyboardShortcut("+", modifiers: .command)
            Button("Smaller") { library.format.adjustFontSize(by: -1) }
                .keyboardShortcut("-", modifiers: .command)

            Divider()

            Button("Add Link…") { library.activeSheet = .link }
                .keyboardShortcut("k")
            Button("Remove Formatting") { library.format.clearFormatting() }
                .keyboardShortcut("\\", modifiers: [.command, .option])
        }
    }

    private func export(_ format: ExportFormat) {
        library.flushPendingSaves()
        guard let note = library.selectedNote else { return }
        do {
            try Exporter.export(note: note, format: format)
        } catch {
            NSSound.beep()
        }
    }
}
