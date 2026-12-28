import SwiftUI
import UIKit

struct ExtensionDetailsView: View {
    let ext: ExtensionEntry

    @Environment(AppStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    @State private var message: String?

    private var current: ExtensionEntry {
        store.extensionByPkg(ext.pkg) ?? ext
    }

    var body: some View {
        Form {
            Section("Info") {
                LabeledContent("Name", value: current.name)
                LabeledContent("Package", value: current.pkg)
                LabeledContent("Version", value: current.version)
                LabeledContent("Language", value: current.language.uppercased())
                LabeledContent("Type", value: current.kind.displayName)
                if let repo = current.repoUrl {
                    LabeledContent("Repository", value: repo)
                }
            }

            if let error = current.loadError, !error.isEmpty {
                Section("Load Error") {
                    Text(error)
                        .font(.footnote.monospaced())
                        .foregroundStyle(.red)
                    Button("Copy Error") {
                        UIPasteboard.general.string = error
                        message = "Error copied to clipboard."
                    }
                }
            }

            Section("Controls") {
                Toggle("Enabled", isOn: Binding(
                    get: { current.enabled },
                    set: { store.toggleExtensionFlag(current, enabled: $0) }
                ))
                Toggle("Pinned", isOn: Binding(
                    get: { current.pinned },
                    set: { store.toggleExtensionFlag(current, pinned: $0) }
                ))
                Toggle("Hidden", isOn: Binding(
                    get: { current.hidden },
                    set: { store.toggleExtensionFlag(current, hidden: $0) }
                ))
            }

            if current.hasCompatibleUpdate || current.scriptUrl != nil {
                Section("Maintenance") {
                    Button(current.hasCompatibleUpdate ? "Update to v\(current.updateVersion ?? "")" : "Reinstall") {
                        Task {
                            do {
                                try await store.installOrUpdateExtension(current)
                                message = "Updated successfully."
                            } catch {
                                message = error.localizedDescription
                            }
                        }
                    }
                }
            }

            if let message {
                Section {
                    Text(message)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }

            Section {
                Button("Uninstall", role: .destructive) {
                    store.uninstallExtension(current)
                    dismiss()
                }
            }
        }
        .navigationTitle(current.name)
        .navigationBarTitleDisplayMode(.inline)
    }
}
