# Folio

A native macOS rich-text notes app. SwiftUI shell, AppKit (`NSTextView`) text engine,
plain files on disk so iCloud Drive can sync them.

## Features

| Feature | Where it lives |
|---|---|
| Sidebar list with pinning, snippets, relative timestamps | `Folio/Features/Sidebar/SidebarView.swift` |
| Instant search across every note's title and body | `Folio/Services/NoteSearch.swift` |
| Quick Open palette (⇧⌘O) | `Folio/Features/Search/QuickOpenView.swift` |
| Rich text editing — styles, bold/italic/underline/strike, lists, alignment, color, highlight, links, images | `Folio/Services/RichTextContext.swift`, `Folio/Features/Editor/` |
| Export to PDF / Word / HTML / RTF, plus Print | `Folio/Services/Exporter.swift` |
| Local file storage with debounced autosave | `Folio/Services/NoteFileStore.swift` |
| iCloud Drive storage with live change detection | `Folio/Services/StorageLocation.swift`, `DirectoryWatcher.swift` |

## Keyboard shortcuts

| | |
|---|---|
| ⌘N | New note |
| ⌘F | Find in all notes (focuses sidebar search) |
| ⇧⌘O | Quick Open palette |
| ⌘⌫ | Delete note |
| ⌃⌘P | Pin / unpin |
| ⌘P | Print |
| ⌘B / ⌘I / ⌘U / ⇧⌘X | Bold / italic / underline / strikethrough |
| ⌥⌘1–4, ⌥⌘0 | Title, Heading, Subheading, Monospaced, Body |
| ⇧⌘8 / ⇧⌘7 | Bulleted / numbered list |
| ⇧⌘[ ⇧⌘\ ⇧⌘] | Align left / center / right |
| ⌘K | Add link |
| ⌥⌘\ | Remove formatting |

## Building

Requires **Xcode 16** or newer (the project uses file-system synchronized groups)
and **macOS 14** or newer to run.

```bash
open Folio.xcodeproj
```

Then set your team under *Signing & Capabilities* and press ⌘R. Or from the terminal:

```bash
xcodebuild -project Folio.xcodeproj -scheme Folio -configuration Debug build
```

## Enabling iCloud

The default entitlements (`Config/Folio.entitlements`) are sandbox-only, so the app
builds and runs with any signing identity, storing notes at:

```
~/Library/Containers/com.example.Folio/Data/Library/Application Support/Folio/Notes
```

To turn on iCloud Drive sync:

1. Change `PRODUCT_BUNDLE_IDENTIFIER` from `com.example.Folio` to your own identifier.
2. Set `CODE_SIGN_ENTITLEMENTS` to `Config/Folio-iCloud.entitlements` for both
   configurations (Build Settings ▸ Code Signing Entitlements).
3. In *Signing & Capabilities*, pick a paid Apple Developer team and add the
   **iCloud** capability with *iCloud Documents* checked, using the container
   `iCloud.<your-bundle-id>`.
4. Launch the app and choose **iCloud Drive** in Settings ▸ Storage. Existing notes
   are copied across; switching back copies them the other way.

If the ubiquity container isn't available — no team, not signed in to iCloud — the
app falls back to local storage silently and the Storage pane explains why.

## Storage format

One JSON file per note, extension `.folionote`:

```json
{ "version": 1, "id": "…", "title": "…", "plainText": "…",
  "content": "<base64 RTFD>", "created": "…", "modified": "…", "isPinned": false }
```

One file per note is deliberate: two Macs editing *different* notes never produce an
iCloud conflict, and a corrupt file costs one note rather than the library. Reads and
writes go through `NSFileCoordinator`; `content` is flattened RTFD so pasted images
survive. `plainText` is stored alongside so search never decodes rich text.

Changes arriving from another Mac are picked up by a `DispatchSource` watcher on the
folder plus an `NSMetadataQuery` that forces download of `.icloud` placeholders. Disk
wins on reload except for notes with unsaved local edits.

## Known limitations

- Lists are literal markers (`•`, `1.`) with a hanging indent rather than TextKit
  `NSTextList` attributes. This survives RTF/HTML/PDF export intact, but numbered
  lists don't auto-renumber when you insert a line in the middle — re-apply ⇧⌘7.
- Undo is per-note and resets when you switch notes (each note gets a fresh text view).
- No note-level conflict resolution UI: if the *same* note is edited on two Macs
  while offline, iCloud keeps the conflict versions and Folio shows the current one.
- This was written on Windows and has not been compiled or run on a Mac. Expect to
  fix a stray API detail on first build.
