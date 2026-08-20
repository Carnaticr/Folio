import SwiftUI

struct LinkSheet: View {
    @Environment(NoteLibrary.self) private var library
    @Environment(\.dismiss) private var dismiss

    @State private var address = ""
    @State private var title = ""

    private var resolvedURL: URL? {
        let trimmed = address.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }
        let candidate = trimmed.contains("://") ? trimmed : "https://\(trimmed)"
        guard let url = URL(string: candidate), url.host != nil else { return nil }
        return url
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("Add Link")
                .font(.headline)

            Form {
                TextField("Address", text: $address, prompt: Text("example.com"))
                TextField("Text", text: $title, prompt: Text("Optional"))
            }
            .formStyle(.grouped)
            .frame(height: 88)

            HStack {
                Button("Remove Link") {
                    library.format.removeLink()
                    dismiss()
                }
                .disabled(!library.format.hasSelection)
                Spacer()
                Button("Cancel", role: .cancel) { dismiss() }
                    .keyboardShortcut(.cancelAction)
                Button("Add") { apply() }
                    .keyboardShortcut(.defaultAction)
                    .disabled(resolvedURL == nil)
            }
        }
        .padding(18)
        .frame(width: 420)
        .onAppear { title = library.format.selectedText }
    }

    private func apply() {
        guard let url = resolvedURL else { return }
        library.format.applyLink(url: url, title: title)
        dismiss()
    }
}
