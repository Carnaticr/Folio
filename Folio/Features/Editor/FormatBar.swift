import AppKit
import SwiftUI

struct FormatBar: View {
    @Environment(NoteLibrary.self) private var library

    private var format: RichTextContext { library.format }

    var body: some View {
        HStack(spacing: 10) {
            stylePicker

            Divider().frame(height: 16)

            HStack(spacing: 2) {
                toggle("bold", "Bold", isOn: format.isBold) { format.toggleBold() }
                toggle("italic", "Italic", isOn: format.isItalic) { format.toggleItalic() }
                toggle("underline", "Underline", isOn: format.isUnderlined) { format.toggleUnderline() }
                toggle("strikethrough", "Strikethrough", isOn: format.isStruck) { format.toggleStrikethrough() }
            }

            Divider().frame(height: 16)

            HStack(spacing: 2) {
                toggle("list.bullet", "Bulleted List", isOn: format.isList(.bullet)) {
                    format.toggleList(.bullet)
                }
                toggle("list.number", "Numbered List", isOn: format.isList(.numbered)) {
                    format.toggleList(.numbered)
                }
            }

            Divider().frame(height: 16)

            HStack(spacing: 2) {
                toggle("text.alignleft", "Align Left", isOn: format.alignment == .left) {
                    format.setAlignment(.left)
                }
                toggle("text.aligncenter", "Center", isOn: format.alignment == .center) {
                    format.setAlignment(.center)
                }
                toggle("text.alignright", "Align Right", isOn: format.alignment == .right) {
                    format.setAlignment(.right)
                }
                toggle("text.justify", "Justify", isOn: format.alignment == .justified) {
                    format.setAlignment(.justified)
                }
            }

            Divider().frame(height: 16)

            colorMenu
            linkButton

            Spacer()

            Button {
                format.clearFormatting()
            } label: {
                Image(systemName: "eraser")
            }
            .buttonStyle(.borderless)
            .help("Remove formatting from the selection")
            .disabled(!format.hasSelection)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 6)
        .background(.bar)
        .disabled(!format.isAvailable)
    }

    private var stylePicker: some View {
        Menu {
            ForEach(TextStyle.allCases) { style in
                Button {
                    format.apply(style: style)
                } label: {
                    if format.currentStyle == style {
                        Label(style.label, systemImage: "checkmark")
                    } else {
                        Text(style.label)
                    }
                }
            }
            Divider()
            Button("Bigger") { format.adjustFontSize(by: 1) }
            Button("Smaller") { format.adjustFontSize(by: -1) }
        } label: {
            Text(format.currentStyle.label)
                .frame(minWidth: 78, alignment: .leading)
        }
        .menuStyle(.borderlessButton)
        .fixedSize()
        .help("Paragraph style")
    }

    private var colorMenu: some View {
        Menu {
            Button("Automatic") { format.setTextColor(nil) }
            Divider()
            ForEach(TextPalette.colors, id: \.name) { entry in
                Button(entry.name) { format.setTextColor(entry.color) }
            }
            Divider()
            Button("Highlight") { format.setHighlight(.systemYellow.withAlphaComponent(0.45)) }
            Button("Remove Highlight") { format.setHighlight(nil) }
        } label: {
            Image(systemName: "paintpalette")
        }
        .menuStyle(.borderlessButton)
        .menuIndicator(.hidden)
        .fixedSize()
        .help("Text color and highlight")
    }

    private var linkButton: some View {
        Button {
            library.activeSheet = .link
        } label: {
            Image(systemName: "link")
        }
        .buttonStyle(.borderless)
        .help("Add link (⌘K)")
    }

    private func toggle(
        _ symbol: String,
        _ label: LocalizedStringKey,
        isOn: Bool,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            Image(systemName: symbol)
                .frame(width: 24, height: 20)
                .background(
                    RoundedRectangle(cornerRadius: 5)
                        .fill(isOn ? Color.accentColor.opacity(0.22) : .clear)
                )
                .foregroundStyle(isOn ? Color.accentColor : Color.primary)
        }
        .buttonStyle(.borderless)
        .help(label)
        .accessibilityLabel(label)
        .accessibilityAddTraits(isOn ? [.isSelected] : [])
    }
}

enum TextPalette {
    struct Entry {
        let name: String
        let color: NSColor
    }

    /// System colors so they stay legible when the appearance flips.
    static let colors: [Entry] = [
        Entry(name: String(localized: "Red"), color: .systemRed),
        Entry(name: String(localized: "Orange"), color: .systemOrange),
        Entry(name: String(localized: "Green"), color: .systemGreen),
        Entry(name: String(localized: "Blue"), color: .systemBlue),
        Entry(name: String(localized: "Purple"), color: .systemPurple),
        Entry(name: String(localized: "Gray"), color: .systemGray)
    ]
}
