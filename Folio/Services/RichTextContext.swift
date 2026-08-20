import AppKit
import Observation

enum TextStyle: String, CaseIterable, Identifiable {
    case title
    case heading
    case subheading
    case body
    case monospaced

    var id: String { rawValue }

    var label: String {
        switch self {
        case .title: return String(localized: "Title")
        case .heading: return String(localized: "Heading")
        case .subheading: return String(localized: "Subheading")
        case .body: return String(localized: "Body")
        case .monospaced: return String(localized: "Monospaced")
        }
    }

    var font: NSFont {
        switch self {
        case .title: return .systemFont(ofSize: 26, weight: .bold)
        case .heading: return .systemFont(ofSize: 20, weight: .semibold)
        case .subheading: return .systemFont(ofSize: 17, weight: .semibold)
        case .body: return .systemFont(ofSize: RichText.defaultFontSize)
        case .monospaced: return .monospacedSystemFont(ofSize: 13.5, weight: .regular)
        }
    }

    var paragraphSpacing: CGFloat {
        switch self {
        case .title: return 12
        case .heading, .subheading: return 8
        case .body, .monospaced: return 8
        }
    }
}

enum ListKind {
    case bullet
    case numbered
}

/// Bridges SwiftUI chrome (toolbar, Format menu) to the `NSTextView` that owns
/// the text. Selection state is mirrored here so buttons can show what's active.
@MainActor
@Observable
final class RichTextContext {
    @ObservationIgnored weak var textView: NSTextView?

    var isBold = false
    var isItalic = false
    var isUnderlined = false
    var isStruck = false
    var alignment: NSTextAlignment = .natural
    var currentStyle: TextStyle = .body
    var hasSelection = false
    var isAvailable = false

    private var baseFont: NSFont { RichText.defaultFont }

    private static let anyMarker = try? NSRegularExpression(
        pattern: "^(\\x{2022}|[0-9]+\\.)\\t"
    )

    // MARK: - Selection state

    func refresh() {
        guard let textView else {
            isAvailable = false
            return
        }
        isAvailable = true
        let range = clampedSelection()
        hasSelection = range.length > 0

        isBold = hasTrait(.boldFontMask, in: range)
        isItalic = hasTrait(.italicFontMask, in: range)
        isUnderlined = hasIntAttribute(.underlineStyle, in: range)
        isStruck = hasIntAttribute(.strikethroughStyle, in: range)
        alignment = currentParagraphStyle(in: range)?.alignment ?? .natural
        currentStyle = detectStyle(in: range)
    }

    // MARK: - Inline traits

    func toggleBold() { toggleTrait(.boldFontMask) }
    func toggleItalic() { toggleTrait(.italicFontMask) }
    func toggleUnderline() { toggleIntAttribute(.underlineStyle) }
    func toggleStrikethrough() { toggleIntAttribute(.strikethroughStyle) }

    private func toggleTrait(_ trait: NSFontTraitMask) {
        guard let textView else { return }
        let range = clampedSelection()
        let manager = NSFontManager.shared
        let turningOff = hasTrait(trait, in: range)

        func converted(_ font: NSFont) -> NSFont {
            turningOff
                ? manager.convert(font, toNotHaveTrait: trait)
                : manager.convert(font, toHaveTrait: trait)
        }

        if range.length == 0 {
            var attributes = textView.typingAttributes
            attributes[.font] = converted((attributes[.font] as? NSFont) ?? baseFont)
            textView.typingAttributes = attributes
            refresh()
            return
        }

        applyUndoable(range) { storage in
            storage.enumerateAttribute(.font, in: range, options: []) { value, subrange, _ in
                let font = (value as? NSFont) ?? self.baseFont
                storage.addAttribute(.font, value: converted(font), range: subrange)
            }
        }
    }

    private func toggleIntAttribute(_ key: NSAttributedString.Key) {
        guard let textView else { return }
        let range = clampedSelection()
        let turningOff = hasIntAttribute(key, in: range)
        let value = turningOff ? 0 : NSUnderlineStyle.single.rawValue

        if range.length == 0 {
            var attributes = textView.typingAttributes
            attributes[key] = value
            textView.typingAttributes = attributes
            refresh()
            return
        }

        applyUndoable(range) { storage in
            storage.addAttribute(key, value: value, range: range)
        }
    }

    // MARK: - Paragraph styles

    func apply(style: TextStyle) {
        guard let textView, let storage = textView.textStorage else { return }
        let paragraphRange = (storage.string as NSString).paragraphRange(for: clampedSelection())
        guard paragraphRange.length > 0 else {
            var attributes = textView.typingAttributes
            attributes[.font] = style.font
            textView.typingAttributes = attributes
            refresh()
            return
        }

        applyUndoable(paragraphRange) { storage in
            storage.addAttribute(.font, value: style.font, range: paragraphRange)
            let paragraph = (self.currentParagraphStyle(in: paragraphRange)?.mutableCopy()
                as? NSMutableParagraphStyle) ?? NSMutableParagraphStyle()
            paragraph.paragraphSpacing = style.paragraphSpacing
            storage.addAttribute(.paragraphStyle, value: paragraph, range: paragraphRange)
        }
    }

    func setAlignment(_ alignment: NSTextAlignment) {
        guard let textView, let storage = textView.textStorage else { return }
        let paragraphRange = (storage.string as NSString).paragraphRange(for: clampedSelection())
        applyUndoable(paragraphRange) { storage in
            let paragraph = (self.currentParagraphStyle(in: paragraphRange)?.mutableCopy()
                as? NSMutableParagraphStyle) ?? NSMutableParagraphStyle()
            paragraph.alignment = alignment
            storage.addAttribute(.paragraphStyle, value: paragraph, range: paragraphRange)
        }
    }

    func adjustFontSize(by delta: CGFloat) {
        guard let textView else { return }
        let range = clampedSelection()
        if range.length == 0 {
            var attributes = textView.typingAttributes
            let font = (attributes[.font] as? NSFont) ?? baseFont
            attributes[.font] = NSFontManager.shared.convert(
                font,
                toSize: max(8, min(96, font.pointSize + delta))
            )
            textView.typingAttributes = attributes
            refresh()
            return
        }
        applyUndoable(range) { storage in
            storage.enumerateAttribute(.font, in: range, options: []) { value, subrange, _ in
                let font = (value as? NSFont) ?? self.baseFont
                let resized = NSFontManager.shared.convert(
                    font,
                    toSize: max(8, min(96, font.pointSize + delta))
                )
                storage.addAttribute(.font, value: resized, range: subrange)
            }
        }
    }

    // MARK: - Color

    func setTextColor(_ color: NSColor?) {
        guard let textView else { return }
        let range = clampedSelection()
        let resolved = color ?? .labelColor
        if range.length == 0 {
            var attributes = textView.typingAttributes
            attributes[.foregroundColor] = resolved
            textView.typingAttributes = attributes
            refresh()
            return
        }
        applyUndoable(range) { storage in
            storage.addAttribute(.foregroundColor, value: resolved, range: range)
        }
    }

    func setHighlight(_ color: NSColor?) {
        guard let textView else { return }
        let range = clampedSelection()
        if range.length == 0 {
            var attributes = textView.typingAttributes
            if let color {
                attributes[.backgroundColor] = color
            } else {
                attributes.removeValue(forKey: .backgroundColor)
            }
            textView.typingAttributes = attributes
            refresh()
            return
        }
        applyUndoable(range) { storage in
            if let color {
                storage.addAttribute(.backgroundColor, value: color, range: range)
            } else {
                storage.removeAttribute(.backgroundColor, range: range)
            }
        }
    }

    // MARK: - Links

    var selectedText: String {
        guard let textView, let storage = textView.textStorage else { return "" }
        let range = clampedSelection()
        guard range.length > 0 else { return "" }
        return (storage.string as NSString).substring(with: range)
    }

    func applyLink(url: URL, title: String) {
        guard let textView, let storage = textView.textStorage else { return }
        let range = clampedSelection()
        let display = title.isEmpty ? url.absoluteString : title

        if range.length == 0 {
            let insertion = NSMutableAttributedString(
                string: display,
                attributes: textView.typingAttributes
            )
            insertion.addAttributes(
                [.link: url, .underlineStyle: NSUnderlineStyle.single.rawValue],
                range: NSRange(location: 0, length: insertion.length)
            )
            guard textView.shouldChangeText(in: range, replacementString: display) else { return }
            storage.replaceCharacters(in: range, with: insertion)
            textView.didChangeText()
            textView.setSelectedRange(NSRange(location: range.location + insertion.length, length: 0))
            refresh()
            return
        }

        applyUndoable(range) { storage in
            storage.addAttributes(
                [.link: url, .underlineStyle: NSUnderlineStyle.single.rawValue],
                range: range
            )
        }
    }

    func removeLink() {
        let range = clampedSelection()
        guard range.length > 0 else { return }
        applyUndoable(range) { storage in
            storage.removeAttribute(.link, range: range)
            storage.removeAttribute(.underlineStyle, range: range)
        }
    }

    // MARK: - Lists

    /// Lists are rendered as literal markers plus a hanging indent. That keeps
    /// them stable through RTF/HTML/PDF export, where TextKit's own list
    /// attributes are only partially honoured.
    func toggleList(_ kind: ListKind) {
        guard let textView, let storage = textView.textStorage else { return }
        let text = storage.string as NSString
        let selection = clampedSelection()
        let paragraphRange = text.paragraphRange(for: selection)
        guard paragraphRange.length > 0 else { return }

        let source = storage.attributedSubstring(from: paragraphRange)
        let sourceText = source.string as NSString

        var pieces: [NSRange] = []
        sourceText.enumerateSubstrings(
            in: NSRange(location: 0, length: sourceText.length),
            options: [.byParagraphs]
        ) { _, _, enclosing, _ in
            pieces.append(enclosing)
        }
        if pieces.isEmpty {
            pieces = [NSRange(location: 0, length: sourceText.length)]
        }

        let allMarked = pieces.allSatisfy { range in
            marker(kind: kind, in: sourceText.substring(with: range)) != nil
        }
        let output = NSMutableAttributedString()
        var itemNumber = 1

        for range in pieces {
            let piece = NSMutableAttributedString(attributedString: source.attributedSubstring(from: range))
            stripMarker(from: piece)

            if !allMarked {
                let markerText = kind == .bullet ? "\u{2022}\t" : "\(itemNumber).\t"
                itemNumber += 1
                var attributes = piece.length > 0
                    ? piece.attributes(at: 0, effectiveRange: nil)
                    : textView.typingAttributes
                attributes[.link] = nil
                piece.insert(NSAttributedString(string: markerText, attributes: attributes), at: 0)
            }

            let paragraph = NSMutableParagraphStyle()
            paragraph.setParagraphStyle(RichText.defaultParagraphStyle)
            if !allMarked {
                paragraph.headIndent = 22
                paragraph.firstLineHeadIndent = 0
                paragraph.tabStops = [NSTextTab(textAlignment: .left, location: 22, options: [:])]
                paragraph.paragraphSpacing = 4
            }
            piece.addAttribute(
                .paragraphStyle,
                value: paragraph,
                range: NSRange(location: 0, length: piece.length)
            )
            output.append(piece)
        }

        guard textView.shouldChangeText(in: paragraphRange, replacementString: output.string) else { return }
        storage.replaceCharacters(in: paragraphRange, with: output)
        textView.didChangeText()
        textView.setSelectedRange(NSRange(location: paragraphRange.location, length: output.length))
        refresh()
    }

    func isList(_ kind: ListKind) -> Bool {
        guard let textView, let storage = textView.textStorage, storage.length > 0 else { return false }
        let text = storage.string as NSString
        let paragraphRange = text.paragraphRange(for: clampedSelection())
        guard paragraphRange.length > 0 else { return false }
        return marker(kind: kind, in: text.substring(with: paragraphRange)) != nil
    }

    func clearFormatting() {
        let range = clampedSelection()
        guard range.length > 0 else { return }
        applyUndoable(range) { storage in
            storage.setAttributes(RichText.defaultTypingAttributes, range: range)
        }
    }

    // MARK: - Helpers

    private func clampedSelection() -> NSRange {
        guard let textView, let storage = textView.textStorage else {
            return NSRange(location: 0, length: 0)
        }
        let range = textView.selectedRange()
        let location = min(range.location, storage.length)
        let length = min(range.length, storage.length - location)
        return NSRange(location: location, length: length)
    }

    private func applyUndoable(_ range: NSRange, _ body: (NSTextStorage) -> Void) {
        guard let textView, let storage = textView.textStorage else { return }
        guard textView.shouldChangeText(in: range, replacementString: nil) else { return }
        storage.beginEditing()
        body(storage)
        storage.endEditing()
        textView.didChangeText()
        refresh()
    }

    private func hasTrait(_ trait: NSFontTraitMask, in range: NSRange) -> Bool {
        guard let textView, let storage = textView.textStorage else { return false }
        if range.length == 0 {
            let font = (textView.typingAttributes[.font] as? NSFont) ?? baseFont
            return NSFontManager.shared.traits(of: font).contains(trait)
        }
        var active = true
        storage.enumerateAttribute(.font, in: range, options: []) { value, _, stop in
            let font = (value as? NSFont) ?? self.baseFont
            if !NSFontManager.shared.traits(of: font).contains(trait) {
                active = false
                stop.pointee = true
            }
        }
        return active
    }

    private func hasIntAttribute(_ key: NSAttributedString.Key, in range: NSRange) -> Bool {
        guard let textView, let storage = textView.textStorage else { return false }
        if range.length == 0 {
            return ((textView.typingAttributes[key] as? Int) ?? 0) != 0
        }
        var active = true
        storage.enumerateAttribute(key, in: range, options: []) { value, _, stop in
            if ((value as? Int) ?? 0) == 0 {
                active = false
                stop.pointee = true
            }
        }
        return active
    }

    private func currentParagraphStyle(in range: NSRange) -> NSParagraphStyle? {
        guard let textView, let storage = textView.textStorage else { return nil }
        if storage.length == 0 || range.location >= storage.length {
            return textView.typingAttributes[.paragraphStyle] as? NSParagraphStyle
        }
        return storage.attribute(.paragraphStyle, at: range.location, effectiveRange: nil)
            as? NSParagraphStyle
    }

    private func detectStyle(in range: NSRange) -> TextStyle {
        guard let textView else { return .body }
        let font: NSFont
        if range.length == 0 || textView.textStorage == nil || textView.textStorage!.length == 0 {
            font = (textView.typingAttributes[.font] as? NSFont) ?? baseFont
        } else {
            font = (textView.textStorage?.attribute(.font, at: range.location, effectiveRange: nil)
                as? NSFont) ?? baseFont
        }
        if font.fontDescriptor.symbolicTraits.contains(.monoSpace) { return .monospaced }
        switch font.pointSize {
        case 24...: return .title
        case 19..<24: return .heading
        case 16.5..<19: return .subheading
        default: return .body
        }
    }

    private func marker(kind: ListKind, in paragraph: String) -> NSRange? {
        let pattern: String
        switch kind {
        case .bullet: pattern = "^\\x{2022}\\t"
        case .numbered: pattern = "^[0-9]+\\.\\t"
        }
        guard let regex = try? NSRegularExpression(pattern: pattern) else { return nil }
        let range = NSRange(location: 0, length: (paragraph as NSString).length)
        return regex.firstMatch(in: paragraph, options: [], range: range)?.range
    }

    private func stripMarker(from piece: NSMutableAttributedString) {
        guard let regex = Self.anyMarker else { return }
        let range = NSRange(location: 0, length: piece.length)
        guard let match = regex.firstMatch(in: piece.string, options: [], range: range) else { return }
        piece.deleteCharacters(in: match.range)
    }
}
