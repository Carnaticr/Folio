import AppKit
import Observation
import OSLog
import SwiftUI

@MainActor
@Observable
final class NoteLibrary {
    // MARK: Published state

    private(set) var notes: [Note] = []
    private(set) var storage: StorageLocation?
    private(set) var lastError: String?
    private(set) var isLoading = false

    var selectedNoteID: Note.ID?
    var searchText = ""
    var activeSheet: ActiveSheet?
    /// Non-nil while the delete confirmation is on screen.
    var deletionRequest: Set<Note.ID>?

    /// Bumped by ⌘F so the sidebar search field can take focus.
    private(set) var searchFocusToken = 0

    let format = RichTextContext()

    // MARK: Private

    @ObservationIgnored private var store: NoteFileStore?
    @ObservationIgnored private var watcher: DirectoryWatcher?
    @ObservationIgnored private var ubiquityMonitor: UbiquityMonitor?
    @ObservationIgnored private var dirtyIDs: Set<UUID> = []
    /// Live editor text held until the debounced save; serialising RTFD on every
    /// keystroke is far too expensive for long notes.
    @ObservationIgnored private var pendingText: [UUID: NSAttributedString] = [:]
    @ObservationIgnored private var saveTask: Task<Void, Never>?
    @ObservationIgnored private var reloadTask: Task<Void, Never>?
    @ObservationIgnored private let log = Logger(subsystem: "app.folio", category: "library")

    /// Computed rather than `@AppStorage`: property wrappers and the
    /// `@Observable` macro don't mix well on stored properties.
    private var storageModeRaw: String {
        get { UserDefaults.standard.string(forKey: "storageMode") ?? StorageMode.local.rawValue }
        set { UserDefaults.standard.set(newValue, forKey: "storageMode") }
    }

    var storageMode: StorageMode {
        StorageMode(rawValue: storageModeRaw) ?? .local
    }

    // MARK: Lifecycle

    func bootstrap() {
        guard store == nil else { return }
        openStore(mode: storageMode)

        NotificationCenter.default.addObserver(
            forName: NSApplication.willTerminateNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated { self?.flushPendingSaves() }
        }
    }

    private func openStore(mode: StorageMode) {
        isLoading = true
        defer { isLoading = false }

        do {
            let location = try StorageResolver.resolve(mode: mode)
            let store = try NoteFileStore(directory: location.directory)
            self.store = store
            self.storage = location
            if location.didFallBack {
                storageModeRaw = StorageMode.local.rawValue
            }
            startWatching(location: location)
            reloadFromDisk()
        } catch {
            report(error)
        }
    }

    private func startWatching(location: StorageLocation) {
        watcher = DirectoryWatcher(url: location.directory) { [weak self] in
            Task { @MainActor in self?.scheduleReload() }
        }
        ubiquityMonitor?.stop()
        if location.mode == .iCloud {
            let monitor = UbiquityMonitor { [weak self] in
                Task { @MainActor in self?.scheduleReload() }
            }
            monitor.start()
            ubiquityMonitor = monitor
        } else {
            ubiquityMonitor = nil
        }
    }

    // MARK: Loading

    private func scheduleReload() {
        reloadTask?.cancel()
        reloadTask = Task { @MainActor [weak self] in
            try? await Task.sleep(for: .milliseconds(400))
            guard !Task.isCancelled else { return }
            self?.reloadFromDisk()
        }
    }

    private func reloadFromDisk() {
        guard let store else { return }
        Task { @MainActor [weak self] in
            let loaded = await Task.detached(priority: .userInitiated) { () -> [NoteFile] in
                (try? store.loadAll()) ?? []
            }.value
            self?.merge(loaded.map(\.note))
        }
    }

    /// Disk wins for everything except notes with unsaved local edits.
    private func merge(_ incoming: [Note]) {
        var merged: [UUID: Note] = [:]
        for note in incoming { merged[note.id] = note }
        for note in notes where dirtyIDs.contains(note.id) {
            merged[note.id] = note
        }
        notes = sorted(Array(merged.values))

        if let selectedNoteID, merged[selectedNoteID] == nil {
            self.selectedNoteID = notes.first?.id
        }
        if selectedNoteID == nil {
            selectedNoteID = notes.first?.id
        }
    }

    private func sorted(_ notes: [Note]) -> [Note] {
        notes.sorted { lhs, rhs in
            if lhs.isPinned != rhs.isPinned { return lhs.isPinned }
            return lhs.modified > rhs.modified
        }
    }

    // MARK: Queries

    var selectedNote: Note? {
        guard let selectedNoteID else { return nil }
        return notes.first { $0.id == selectedNoteID }
    }

    var results: [SearchResult] {
        NoteSearch.results(in: notes, query: searchText)
    }

    var isSearching: Bool {
        !searchText.trimmingCharacters(in: .whitespaces).isEmpty
    }

    func note(id: Note.ID) -> Note? {
        notes.first { $0.id == id }
    }

    // MARK: Mutations

    @discardableResult
    func createNote() -> Note {
        let note = Note.newEmpty()
        notes.insert(note, at: 0)
        notes = sorted(notes)
        selectedNoteID = note.id
        searchText = ""
        persist(note)
        return note
    }

    func updateContent(for id: Note.ID, attributed: NSAttributedString) {
        guard let index = notes.firstIndex(where: { $0.id == id }) else { return }
        let plain = attributed.string
        notes[index].plainText = plain
        notes[index].title = Note.derivedTitle(from: plain)
        notes[index].modified = Date()
        pendingText[id] = NSAttributedString(attributedString: attributed)
        dirtyIDs.insert(id)
        scheduleSave()
    }

    func togglePin(_ id: Note.ID) {
        guard let index = notes.firstIndex(where: { $0.id == id }) else { return }
        notes[index].isPinned.toggle()
        let note = notes[index]
        notes = sorted(notes)
        persist(note)
    }

    func duplicate(_ id: Note.ID) {
        guard let original = note(id: id) else { return }
        var copy = Note.newEmpty()
        copy.content = original.content
        copy.plainText = original.plainText
        copy.title = original.title.isEmpty
            ? ""
            : String(localized: "\(original.title) copy")
        notes.insert(copy, at: 0)
        notes = sorted(notes)
        selectedNoteID = copy.id
        persist(copy)
    }

    func delete(ids: Set<Note.ID>) {
        guard !ids.isEmpty, let store else { return }
        let survivingSelection = nextSelection(after: ids)
        notes.removeAll { ids.contains($0.id) }
        dirtyIDs.subtract(ids)
        for id in ids { pendingText.removeValue(forKey: id) }
        selectedNoteID = survivingSelection

        Task.detached(priority: .utility) {
            for id in ids {
                try? store.delete(id: id)
            }
        }
    }

    private func nextSelection(after removed: Set<Note.ID>) -> Note.ID? {
        guard let selectedNoteID, removed.contains(selectedNoteID) else { return selectedNoteID }
        guard let index = notes.firstIndex(where: { $0.id == selectedNoteID }) else { return nil }
        let remaining = notes.enumerated()
            .filter { !removed.contains($0.element.id) }
        let after = remaining.first { $0.offset > index }?.element.id
        return after ?? remaining.last?.element.id
    }

    // MARK: Saving

    private func scheduleSave() {
        saveTask?.cancel()
        saveTask = Task { @MainActor [weak self] in
            try? await Task.sleep(for: .milliseconds(700))
            guard !Task.isCancelled else { return }
            self?.flushPendingSaves()
        }
    }

    func flushPendingSaves() {
        guard !dirtyIDs.isEmpty else { return }
        let ids = dirtyIDs
        dirtyIDs.removeAll()
        for id in ids {
            guard let index = notes.firstIndex(where: { $0.id == id }) else { continue }
            if let attributed = pendingText.removeValue(forKey: id) {
                notes[index].content = RichText.data(from: attributed)
            }
            persist(notes[index])
        }
    }

    private func persist(_ note: Note) {
        guard let store else { return }
        let file = NoteFile(note)
        Task.detached(priority: .utility) { [weak self] in
            do {
                try store.write(file)
            } catch {
                await self?.report(error)
            }
        }
    }

    // MARK: Storage switching

    func setStorageMode(_ mode: StorageMode, migrateExisting: Bool) {
        guard mode != storage?.mode else { return }
        flushPendingSaves()

        do {
            let destination = try StorageResolver.resolve(mode: mode)
            let destinationStore = try NoteFileStore(directory: destination.directory)
            if migrateExisting, let current = store {
                try current.migrate(to: destinationStore)
            }
            storageModeRaw = destination.mode.rawValue
            store = destinationStore
            storage = destination
            startWatching(location: destination)
            reloadFromDisk()
        } catch {
            report(error)
        }
    }

    func revealStorageInFinder() {
        guard let directory = storage?.directory else { return }
        NSWorkspace.shared.activateFileViewerSelecting([directory])
    }

    // MARK: Commands support

    func requestSearchFocus() {
        searchFocusToken += 1
    }

    func requestDeleteSelected() {
        guard let selectedNoteID else { return }
        deletionRequest = [selectedNoteID]
    }

    func confirmDeletion() {
        guard let deletionRequest else { return }
        delete(ids: deletionRequest)
        self.deletionRequest = nil
    }

    func dismissError() {
        lastError = nil
    }

    private func report(_ error: Error) {
        log.error("\(error.localizedDescription, privacy: .public)")
        lastError = error.localizedDescription
    }
}

enum ActiveSheet: String, Identifiable {
    case quickOpen
    case link

    var id: String { rawValue }
}
