import SwiftUI

struct SettingsView: View {
    var body: some View {
        TabView {
            GeneralPane()
                .tabItem { Label("General", systemImage: "gearshape") }
            StoragePane()
                .tabItem { Label("Storage", systemImage: "icloud") }
        }
        .frame(width: 480)
    }
}

private struct GeneralPane: View {
    @AppStorage("checksSpelling") private var checksSpelling = true
    @AppStorage("smartSubstitutions") private var smartSubstitutions = true

    var body: some View {
        Form {
            Section {
                Toggle("Check spelling while typing", isOn: $checksSpelling)
                Toggle("Smart quotes and dashes", isOn: $smartSubstitutions)
            } footer: {
                Text("Formatting is applied per note and saved with it.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .formStyle(.grouped)
        .padding(.vertical, 6)
    }
}

private struct StoragePane: View {
    @Environment(NoteLibrary.self) private var library

    private var isICloudAvailable: Bool { StorageResolver.isICloudAvailable }

    var body: some View {
        Form {
            Section("Where notes are kept") {
                Picker("Location", selection: locationBinding) {
                    ForEach(StorageMode.allCases) { mode in
                        Text(mode.title).tag(mode)
                    }
                }
                .pickerStyle(.radioGroup)
                .disabled(!isICloudAvailable && library.storage?.mode != .iCloud)

                LabeledContent("Folder") {
                    HStack(spacing: 6) {
                        Text(library.storage?.directory.path ?? "—")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .lineLimit(2)
                            .truncationMode(.middle)
                        Button("Reveal") { library.revealStorageInFinder() }
                            .controlSize(.small)
                    }
                }
            }

            if !isICloudAvailable {
                Section {
                    Label("iCloud isn't available", systemImage: "exclamationmark.triangle")
                        .font(.callout)
                    Text(
                        """
                        Sign in to iCloud in System Settings, and make sure this build is \
                        signed with a Developer ID team that has the iCloud Documents \
                        capability enabled. Folio keeps notes on this Mac until then.
                        """
                    )
                    .font(.caption)
                    .foregroundStyle(.secondary)
                }
            }

            Section {
                Text(
                    """
                    Each note is a separate file, so two Macs editing different notes \
                    never conflict. Changes made elsewhere appear here as soon as \
                    iCloud delivers them.
                    """
                )
                .font(.caption)
                .foregroundStyle(.secondary)
            }
        }
        .formStyle(.grouped)
        .padding(.vertical, 6)
    }

    private var locationBinding: Binding<StorageMode> {
        Binding(
            get: { library.storage?.mode ?? .local },
            set: { library.setStorageMode($0, migrateExisting: true) }
        )
    }
}
