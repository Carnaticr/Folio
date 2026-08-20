import SwiftUI

@main
struct FolioApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate
    @State private var library = NoteLibrary()

    var body: some Scene {
        Window("Folio", id: WindowID.main) {
            ContentView()
                .environment(library)
                .frame(minWidth: 760, minHeight: 460)
                .task { library.bootstrap() }
        }
        .defaultSize(width: 1120, height: 720)
        .commands { FolioCommands(library: library) }

        Settings {
            SettingsView()
                .environment(library)
        }
    }
}

enum WindowID {
    static let main = "folio.main"
}

final class AppDelegate: NSObject, NSApplicationDelegate {
    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        true
    }
}
