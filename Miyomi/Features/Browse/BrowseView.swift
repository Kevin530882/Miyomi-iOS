import SwiftUI
import UniformTypeIdentifiers

struct BrowseView: View {
    @Environment(AppStore.self) private var store
    @Environment(\.colorScheme) private var colorScheme

    @State private var selectedKind: MediaKind = .video
    @State private var selectedSection = 0
    @State private var showJSImporter = false
    @State private var showRepos = false
    @State private var statusMessage: String?

    private var sources: [ExtensionEntry] {
        store.installedSources(kind: selectedKind)
    }

    private var installedExtensions: [ExtensionEntry] {
        store.extensions.filter { $0.kind == selectedKind && $0.installed }
    }

    private var availableExtensions: [ExtensionEntry] {
        store.extensions.filter { $0.kind == selectedKind && !$0.installed }
    }

    private var pendingUpdates: [ExtensionEntry] {
        store.extensions.filter { $0.kind == selectedKind && $0.hasCompatibleUpdate }
    }

    var body: some View {
        NavigationStack {
            VStack(spacing: 10) {
                Picker("Media Type", selection: $selectedKind) {
                    ForEach(MediaKind.allCases) { kind in
                        let count = store.eligibleExtensionUpdatesCount(kind: kind)
                        Text(count > 0 ? "\(kind.displayName) (\(count))" : kind.displayName).tag(kind)
                    }
                }
                .pickerStyle(.segmented)
                .padding(.horizontal)

                Picker("Section", selection: $selectedSection) {
                    Text("Sources").tag(0)
                    let extUpdates = store.eligibleExtensionUpdatesCount(kind: selectedKind)
                    Text(extUpdates > 0 ? "Extensions (\(extUpdates))" : "Extensions").tag(1)
                    if selectedKind == .comic {
                        Text("Migrate").tag(2)
                    }
                }
                .pickerStyle(.segmented)
                .padding(.horizontal)

                if let statusMessage {
                    Text(statusMessage)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .padding(.horizontal)
                }

                if selectedSection == 0 {
                    sourcesList
                } else if selectedSection == 1 {
                    extensionsList
                } else {
                    MigrationView(kind: .comic)
                }
            }
            .padding(.top, 6)
            .navigationTitle("Browse")
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    HStack(spacing: 12) {
                        Button {
                            showRepos = true
                        } label: {
                            Image(systemName: "externaldrive.badge.plus")
                        }
                        .accessibilityLabel("Repositories")

                        NavigationLink {
                            GlobalSearchView(kind: selectedKind)
                        } label: {
                            Image(systemName: "magnifyingglass")
                        }
                    }
                }
            }
            .sheet(isPresented: $showRepos) {
                RepositoriesView(kind: selectedKind)
            }
            .fileImporter(
                isPresented: $showJSImporter,
                allowedContentTypes: [.javaScript, .sourceCode, .plainText],
                allowsMultipleSelection: false
            ) { result in
                guard case .success(let urls) = result, let url = urls.first else { return }
                do {
                    try store.importLocalJSExtension(from: url, kind: selectedKind)
                    statusMessage = "Imported \(url.lastPathComponent)."
                } catch {
                    statusMessage = error.localizedDescription
                }
            }
        }
    }

    private var sourcesList: some View {
        Group {
            if sources.isEmpty {
                ContentUnavailableView(
                    "No \(selectedKind.displayName) Sources",
                    systemImage: "square.stack.3d.up",
                    description: Text("Add a JS extension repository or import a local .js source in Extensions.")
                )
            } else {
                List {
                    ForEach(sources) { source in
                        NavigationLink {
                            SourceCatalogView(source: source)
                        } label: {
                            HStack(spacing: 12) {
                                CoverImageView(
                                    customCoverPath: nil,
                                    remoteURL: source.iconUrl.flatMap(URL.init(string:)),
                                    placeholderIcon: "puzzlepiece.extension"
                                )
                                .frame(width: 36, height: 36)
                                .clipShape(RoundedRectangle(cornerRadius: 8))
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(source.name).font(.subheadline.weight(.semibold))
                                    Text("\(source.language.uppercased()) • v\(source.version)")
                                        .font(.caption)
                                        .foregroundStyle(.secondary)
                                }
                                Spacer()
                                Button {
                                    store.toggleExtensionFlag(source, pinned: !source.pinned)
                                } label: {
                                    Image(systemName: source.pinned ? "pin.fill" : "pin")
                                        .foregroundStyle(source.pinned ? MiyomiTheme.adaptiveAccent(for: colorScheme) : .secondary)
                                }
                                .buttonStyle(.borderless)
                            }
                        }
                    }
                }
                .listStyle(.insetGrouped)
                .contentMargins(.bottom, MiyomiTheme.floatingTabBarClearance, for: .scrollContent)
            }
        }
    }

    private var extensionsList: some View {
        List {
            Section {
                Button {
                    showRepos = true
                } label: {
                    Label("Manage \(selectedKind.displayName) Repositories", systemImage: "server.rack")
                }
                Button {
                    showJSImporter = true
                } label: {
                    Label("Import Local .js Extension", systemImage: "doc.badge.plus")
                }
            }

            if !pendingUpdates.isEmpty {
                Section("Updates Pending (\(pendingUpdates.count))") {
                    ForEach(pendingUpdates) { ext in
                        extensionRow(ext, actionTitle: "Update")
                    }
                }
            }

            if !installedExtensions.isEmpty {
                Section("Installed") {
                    ForEach(installedExtensions) { ext in
                        NavigationLink {
                            ExtensionDetailsView(ext: ext)
                        } label: {
                            HStack {
                                VStack(alignment: .leading, spacing: 2) {
                                    HStack(spacing: 6) {
                                        Text(ext.name).font(.subheadline.weight(.semibold))
                                        if ext.isNSFW { StatusTag(text: "18+", tint: .red) }
                                        if ext.loadError != nil { StatusTag(text: "Error", tint: .orange) }
                                    }
                                    Text("\(ext.language.uppercased()) • v\(ext.version)")
                                        .font(.caption)
                                        .foregroundStyle(.secondary)
                                }
                                Spacer()
                                if ext.hasCompatibleUpdate {
                                    StatusTag(text: "Update", tint: MiyomiTheme.adaptiveAccent(for: colorScheme))
                                }
                            }
                        }
                    }
                }
            }

            if !availableExtensions.isEmpty {
                Section("Available") {
                    ForEach(availableExtensions) { ext in
                        extensionRow(ext, actionTitle: "Install")
                    }
                }
            }
        }
        .listStyle(.insetGrouped)
        .refreshable {
            await store.refreshRepositories(kind: selectedKind)
        }
        .contentMargins(.bottom, MiyomiTheme.floatingTabBarClearance, for: .scrollContent)
    }

    private func extensionRow(_ ext: ExtensionEntry, actionTitle: String) -> some View {
        HStack {
            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 6) {
                    Text(ext.name).font(.subheadline.weight(.semibold))
                    if ext.isNSFW { StatusTag(text: "18+", tint: .red) }
                }
                Text("\(ext.language.uppercased()) • v\(ext.updateVersion ?? ext.version)")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            Spacer()
            Button(actionTitle) {
                Task {
                    do {
                        try await store.installOrUpdateExtension(ext)
                        statusMessage = "\(actionTitle)ed \(ext.name)."
                    } catch {
                        statusMessage = error.localizedDescription
                    }
                }
            }
            .buttonStyle(.borderedProminent)
            .tint(MiyomiTheme.adaptiveAccent(for: colorScheme))
            .controlSize(.small)
        }
    }
}
