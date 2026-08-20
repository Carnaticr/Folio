import Foundation

enum StorageMode: String, CaseIterable, Identifiable {
    case local
    case iCloud

    var id: String { rawValue }

    var title: String {
        switch self {
        case .local: return String(localized: "On This Mac")
        case .iCloud: return String(localized: "iCloud Drive")
        }
    }
}

struct StorageLocation {
    let mode: StorageMode
    let directory: URL
    /// True when iCloud was requested but the ubiquity container was unavailable.
    let didFallBack: Bool
}

enum StorageResolver {
    static let notesFolderName = "Notes"

    static func localDirectory() throws -> URL {
        let support = try FileManager.default.url(
            for: .applicationSupportDirectory,
            in: .userDomainMask,
            appropriateFor: nil,
            create: true
        )
        return support
            .appendingPathComponent("Folio", isDirectory: true)
            .appendingPathComponent(notesFolderName, isDirectory: true)
    }

    /// `nil` when the app is not signed with an iCloud container or the user is
    /// not signed in to iCloud. Callers fall back to local storage.
    static func iCloudDirectory() -> URL? {
        guard let container = FileManager.default.url(forUbiquityContainerIdentifier: nil) else {
            return nil
        }
        return container
            .appendingPathComponent("Documents", isDirectory: true)
            .appendingPathComponent(notesFolderName, isDirectory: true)
    }

    static func resolve(mode: StorageMode) throws -> StorageLocation {
        if mode == .iCloud, let cloud = iCloudDirectory() {
            return StorageLocation(mode: .iCloud, directory: cloud, didFallBack: false)
        }
        return StorageLocation(
            mode: .local,
            directory: try localDirectory(),
            didFallBack: mode == .iCloud
        )
    }

    static var isICloudAvailable: Bool {
        iCloudDirectory() != nil
    }
}
