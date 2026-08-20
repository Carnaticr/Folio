import AppKit

/// Conversion helpers between the on-disk document data and `NSAttributedString`.
enum RichText {
    static let defaultFontSize: CGFloat = 15

    static var defaultFont: NSFont {
        .systemFont(ofSize: defaultFontSize)
    }

    static var defaultParagraphStyle: NSParagraphStyle {
        let style = NSMutableParagraphStyle()
        style.lineSpacing = 2
        style.paragraphSpacing = 8
        return style
    }

    static var defaultTypingAttributes: [NSAttributedString.Key: Any] {
        [
            .font: defaultFont,
            .foregroundColor: NSColor.labelColor,
            .paragraphStyle: defaultParagraphStyle
        ]
    }

    static func attributedString(from data: Data) -> NSAttributedString {
        guard !data.isEmpty else {
            return NSAttributedString(string: "", attributes: defaultTypingAttributes)
        }
        for type in [NSAttributedString.DocumentType.rtfd, .rtf] {
            if let decoded = try? NSAttributedString(
                data: data,
                options: [.documentType: type],
                documentAttributes: nil
            ) {
                return decoded
            }
        }
        return NSAttributedString(
            string: String(decoding: data, as: UTF8.self),
            attributes: defaultTypingAttributes
        )
    }

    static func data(from attributed: NSAttributedString) -> Data {
        let range = NSRange(location: 0, length: attributed.length)
        if let rtfd = attributed.rtfd(
            from: range,
            documentAttributes: [.documentType: NSAttributedString.DocumentType.rtfd]
        ) {
            return rtfd
        }
        return attributed.rtf(
            from: range,
            documentAttributes: [.documentType: NSAttributedString.DocumentType.rtf]
        ) ?? Data()
    }

    static func emptyDocument() -> Data {
        data(from: NSAttributedString(string: "", attributes: defaultTypingAttributes))
    }
}
