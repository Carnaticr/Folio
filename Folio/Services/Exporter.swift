import AppKit
import UniformTypeIdentifiers

enum ExportFormat: String, CaseIterable, Identifiable {
    case pdf
    case docx
    case html
    case rtf

    var id: String { rawValue }

    var label: String {
        switch self {
        case .pdf: return String(localized: "PDF")
        case .docx: return String(localized: "Word Document (.docx)")
        case .html: return String(localized: "Web Page (.html)")
        case .rtf: return String(localized: "Rich Text (.rtf)")
        }
    }

    var fileExtension: String {
        switch self {
        case .pdf: return "pdf"
        case .docx: return "docx"
        case .html: return "html"
        case .rtf: return "rtf"
        }
    }

    var contentType: UTType {
        switch self {
        case .pdf: return .pdf
        case .docx: return UTType(filenameExtension: "docx") ?? .data
        case .html: return .html
        case .rtf: return .rtf
        }
    }

    var documentType: NSAttributedString.DocumentType? {
        switch self {
        case .pdf: return nil
        case .docx: return .officeOpenXML
        case .html: return .html
        case .rtf: return .rtf
        }
    }
}

enum ExportError: LocalizedError {
    case conversionFailed(ExportFormat)
    case pdfRenderFailed

    var errorDescription: String? {
        switch self {
        case .conversionFailed(let format):
            return String(localized: "Folio couldn't convert this note to \(format.label).")
        case .pdfRenderFailed:
            return String(localized: "Folio couldn't render this note as a PDF.")
        }
    }
}

@MainActor
enum Exporter {
    static func export(note: Note, format: ExportFormat) throws {
        let attributed = RichText.attributedString(from: note.content)
        guard let url = savePanelURL(suggestedName: note.displayTitle, format: format) else { return }
        try write(attributed, to: url, format: format)
    }

    static func write(_ attributed: NSAttributedString, to url: URL, format: ExportFormat) throws {
        switch format {
        case .pdf:
            try writePDF(attributed, to: url)
        default:
            guard let documentType = format.documentType else { throw ExportError.conversionFailed(format) }
            let range = NSRange(location: 0, length: attributed.length)
            let attributes: [NSAttributedString.DocumentAttributeKey: Any] = [
                .documentType: documentType,
                .characterEncoding: String.Encoding.utf8.rawValue
            ]
            guard let data = try? attributed.data(from: range, documentAttributes: attributes) else {
                throw ExportError.conversionFailed(format)
            }
            try data.write(to: url, options: .atomic)
        }
    }

    /// Renders through `NSPrintOperation` rather than `dataWithPDF(inside:)` so
    /// long notes paginate into real pages instead of one endless sheet.
    static func writePDF(_ attributed: NSAttributedString, to url: URL) throws {
        let printInfo = pageSetup()
        printInfo.jobDisposition = .save
        printInfo.dictionary()[NSPrintInfo.AttributeKey.jobSavingURL] = url as NSURL

        let operation = NSPrintOperation(view: makePrintView(attributed, printInfo: printInfo), printInfo: printInfo)
        operation.showsPrintPanel = false
        operation.showsProgressPanel = false
        guard operation.run() else { throw ExportError.pdfRenderFailed }
    }

    static func print(note: Note) {
        let attributed = RichText.attributedString(from: note.content)
        let printInfo = pageSetup()
        let operation = NSPrintOperation(view: makePrintView(attributed, printInfo: printInfo), printInfo: printInfo)
        operation.jobTitle = note.displayTitle
        operation.run()
    }

    private static func pageSetup() -> NSPrintInfo {
        let printInfo = NSPrintInfo()
        printInfo.topMargin = 56
        printInfo.bottomMargin = 56
        printInfo.leftMargin = 56
        printInfo.rightMargin = 56
        printInfo.horizontalPagination = .fit
        printInfo.verticalPagination = .automatic
        printInfo.isHorizontallyCentered = false
        printInfo.isVerticallyCentered = false
        return printInfo
    }

    private static func makePrintView(_ attributed: NSAttributedString, printInfo: NSPrintInfo) -> NSTextView {
        let width = printInfo.paperSize.width - printInfo.leftMargin - printInfo.rightMargin
        let textView = NSTextView(frame: NSRect(x: 0, y: 0, width: width, height: 100))
        textView.isVerticallyResizable = true
        textView.isHorizontallyResizable = false
        textView.textContainerInset = .zero
        textView.textContainer?.containerSize = NSSize(width: width, height: .greatestFiniteMagnitude)
        textView.textContainer?.widthTracksTextView = true
        textView.textStorage?.setAttributedString(attributed)
        textView.sizeToFit()
        return textView
    }

    private static func savePanelURL(suggestedName: String, format: ExportFormat) -> URL? {
        let panel = NSSavePanel()
        panel.allowedContentTypes = [format.contentType]
        panel.nameFieldStringValue = sanitize(suggestedName)
        panel.canCreateDirectories = true
        panel.isExtensionHidden = false
        panel.title = String(localized: "Export Note")
        guard panel.runModal() == .OK else { return nil }
        return panel.url
    }

    private static func sanitize(_ name: String) -> String {
        let invalid = CharacterSet(charactersIn: "/:\\?%*|\"<>")
        let cleaned = name.components(separatedBy: invalid).joined(separator: "-")
        let trimmed = cleaned.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? String(localized: "Note") : String(trimmed.prefix(80))
    }
}
