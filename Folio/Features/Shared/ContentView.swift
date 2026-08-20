import SwiftUI

struct ContentView: View {
    @Environment(NoteLibrary.self) private var library
    @State private var columnVisibility = NavigationSplitViewVisibility.all

    var body: some View {
        @Bindable var library = library

        NavigationSplitView(columnVisibility: $columnVisibility) {
            SidebarView()
                .navigationSplitViewColumnWidth(min: 240, ideal: 300, max: 420)
        } detail: {
            if let note = library.selectedNote {
                EditorView(note: note)
                    .id(note.id)
            } else {
                EmptyStateView()
            }
        }
        .sheet(item: $library.activeSheet) { sheet in
            switch sheet {
            case .quickOpen:
                QuickOpenView()
            case .link:
                LinkSheet()
            }
        }
        .confirmationDialog(
            deletionPrompt,
            isPresented: Binding(
                get: { library.deletionRequest != nil },
                set: { if !$0 { library.deletionRequest = nil } }
            ),
            titleVisibility: .visible
        ) {
            Button("Delete", role: .destructive) { library.confirmDeletion() }
            Button("Cancel", role: .cancel) { library.deletionRequest = nil }
        } message: {
            Text("This can't be undone.")
        }
        .alert(
            "Something went wrong",
            isPresented: Binding(
                get: { library.lastError != nil },
                set: { if !$0 { library.dismissError() } }
            )
        ) {
            Button("OK") { library.dismissError() }
        } message: {
            Text(library.lastError ?? "")
        }
    }

    private var deletionPrompt: String {
        let count = library.deletionRequest?.count ?? 1
        return count == 1
            ? String(localized: "Delete this note?")
            : String(localized: "Delete \(count) notes?")
    }
}

struct EmptyStateView: View {
    @Environment(NoteLibrary.self) private var library

    var body: some View {
        VStack(spacing: 14) {
            Image(systemName: "doc.text")
                .font(.system(size: 44, weight: .light))
                .foregroundStyle(.tertiary)
            Text("No Note Selected")
                .font(.title3.weight(.medium))
                .foregroundStyle(.secondary)
            Button {
                library.createNote()
            } label: {
                Label("New Note", systemImage: "square.and.pencil")
            }
            .buttonStyle(.borderedProminent)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Color(nsColor: .textBackgroundColor))
    }
}
