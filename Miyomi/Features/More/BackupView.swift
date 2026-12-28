import SwiftUI
import UniformTypeIdentifiers

struct BackupDocument: FileDocument {
    static var readableContentTypes: [UTType] { [.json] }
    var data: Data

    init(data: Data) {
        self.data = data
    }

    init(configuration: ReadConfiguration) throws {
        self.data = configuration.file.regularFileContents ?? Data()
    }

    func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper {
        FileWrapper(regularFileWithContents: data)
    }
}

struct BackupView: View {
    @Environment(AppStore.self) private var store
    @State private var exportDocument: BackupDocument?
    @State private var showExporter = false
    @State private var showImporter = false
    @State private var statusMessage: String?

    var body: some View {
        List {
            Section("Export") {
                Button {
                    do {
                        let data = try BackupManager.exportBackup(from: store.database)
                        exportDocument = BackupDocument(data: data)
                        showExporter = true
                    } catch {
                        statusMessage = "Export failed: \(error.localizedDescription)"
                    }
                } label: {
                    Label("Create Backup (.json)", systemImage: "square.and.arrow.up")
                }
            }

            Section {
                Button {
                    showImporter = true
                } label: {
                    Label("Restore Backup", systemImage: "square.and.arrow.down")
                }
            } header: {
                Text("Restore")
            } footer: {
                Text("Supports Miyomi iOS backups and Miyomi Android's versioned video JSON backup payload. Pinned signing keys are never overwritten silently.")
            }

            if let statusMessage {
                Section("Status") {
                    Text(statusMessage)
                        .font(.footnote)
                }
            }

            Section("Summary") {
                LabeledContent("Saved Videos", value: "\(store.videoLibrary.count)")
                LabeledContent("Saved Comics", value: "\(store.comicLibrary.count)")
                LabeledContent("Repositories", value: "\(store.repos.count)")
                LabeledContent("History Entries", value: "\(store.history.count)")
            }
        }
        .navigationTitle("Backup & Restore")
        .navigationBarTitleDisplayMode(.inline)
        .fileExporter(
            isPresented: $showExporter,
            document: exportDocument,
            contentType: .json,
            defaultFilename: "miyomi-ios-backup.json"
        ) { result in
            switch result {
            case .success:
                statusMessage = "Backup exported successfully."
            case .failure(let error):
                statusMessage = "Export cancelled or failed: \(error.localizedDescription)"
            }
        }
        .fileImporter(
            isPresented: $showImporter,
            allowedContentTypes: [.json],
            allowsMultipleSelection: false
        ) { result in
            guard case .success(let urls) = result, let url = urls.first else { return }
            let scoped = url.startAccessingSecurityScopedResource()
            defer { if scoped { url.stopAccessingSecurityScopedResource() } }
            do {
                let data = try Data(contentsOf: url)
                let summary = try BackupManager.importBackup(data: data, into: store.database)
                store.reloadAll()
                statusMessage = "Restored \(summary.mediaCount) titles, \(summary.episodeCount) episodes, \(summary.chapterCount) chapters, \(summary.repoCount) repos. Skipped \(summary.skippedKeyConflicts) key conflict(s)."
            } catch {
                statusMessage = "Restore failed: \(error.localizedDescription)"
            }
        }
    }
}
