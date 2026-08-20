import AppKit
import SwiftUI

/// `NSTextView` is the only serious rich-text editor on the platform — SwiftUI's
/// `TextEditor` has no attributed-string story on macOS 14.
struct RichTextEditor: NSViewRepresentable {
    let note: Note
    let library: NoteLibrary
    let checksSpelling: Bool
    let usesSmartSubstitutions: Bool

    func makeCoordinator() -> Coordinator {
        Coordinator(library: library)
    }

    func makeNSView(context: Context) -> NSScrollView {
        let scrollView = NSTextView.scrollableTextView()
        scrollView.hasVerticalScroller = true
        scrollView.autohidesScrollers = true
        scrollView.drawsBackground = false

        guard let textView = scrollView.documentView as? NSTextView else { return scrollView }
        configure(textView)
        textView.delegate = context.coordinator
        context.coordinator.textView = textView
        library.format.textView = textView
        context.coordinator.load(note: note)
        return scrollView
    }

    func updateNSView(_ scrollView: NSScrollView, context: Context) {
        guard let textView = scrollView.documentView as? NSTextView else { return }
        library.format.textView = textView
        textView.isContinuousSpellCheckingEnabled = checksSpelling
        textView.isGrammarCheckingEnabled = checksSpelling
        textView.isAutomaticQuoteSubstitutionEnabled = usesSmartSubstitutions
        textView.isAutomaticDashSubstitutionEnabled = usesSmartSubstitutions

        if context.coordinator.loadedNoteID != note.id {
            context.coordinator.load(note: note)
        }
    }

    private func configure(_ textView: NSTextView) {
        textView.isRichText = true
        textView.allowsImageEditing = true
        textView.importsGraphics = true
        textView.allowsUndo = true
        textView.usesFindBar = true
        textView.isAutomaticLinkDetectionEnabled = true
        textView.displaysLinkToolTips = true
        textView.isContinuousSpellCheckingEnabled = checksSpelling
        textView.isGrammarCheckingEnabled = checksSpelling
        textView.isAutomaticQuoteSubstitutionEnabled = usesSmartSubstitutions
        textView.isAutomaticDashSubstitutionEnabled = usesSmartSubstitutions
        textView.drawsBackground = false
        textView.textContainerInset = NSSize(width: 28, height: 24)
        textView.typingAttributes = RichText.defaultTypingAttributes
        textView.linkTextAttributes = [
            .foregroundColor: NSColor.linkColor,
            .underlineStyle: NSUnderlineStyle.single.rawValue,
            .cursor: NSCursor.pointingHand
        ]
    }

    @MainActor
    final class Coordinator: NSObject, NSTextViewDelegate {
        weak var textView: NSTextView?
        private(set) var loadedNoteID: UUID?
        private let library: NoteLibrary
        private var isLoading = false

        init(library: NoteLibrary) {
            self.library = library
        }

        func load(note: Note) {
            guard let textView, let storage = textView.textStorage else { return }
            isLoading = true
            storage.setAttributedString(RichText.attributedString(from: note.content))
            textView.setSelectedRange(NSRange(location: 0, length: 0))
            textView.typingAttributes = RichText.defaultTypingAttributes
            textView.undoManager?.removeAllActions()
            textView.scroll(NSPoint.zero)
            loadedNoteID = note.id
            isLoading = false
            library.format.refresh()
        }

        func textDidChange(_ notification: Notification) {
            guard !isLoading, let loadedNoteID, let storage = textView?.textStorage else { return }
            library.updateContent(
                for: loadedNoteID,
                attributed: NSAttributedString(attributedString: storage)
            )
            library.format.refresh()
        }

        func textViewDidChangeSelection(_ notification: Notification) {
            guard !isLoading else { return }
            library.format.refresh()
        }

        func textView(_ textView: NSTextView, clickedOnLink link: Any, at charIndex: Int) -> Bool {
            let url: URL? = (link as? URL) ?? (link as? String).flatMap(URL.init(string:))
            guard let url, url.scheme?.hasPrefix("http") == true || url.isFileURL else { return false }
            NSWorkspace.shared.open(url)
            return true
        }
    }
}
