import SwiftUI
import UniformTypeIdentifiers

struct BrowseView: View {
    @Environment(AppStore.self) private var store
    @Environment(\.miyomiPalette) private var palette

    @State private var selectedKindIndex = 0 // 0 = Videos, 1 = Comics
    @State private var videoSection = 0
    @State private var comicSection = 0
    @State private var extSearchQuery = ""
    @State private var isSearchingExts = false
    @State private var showJSImporter = false
    @State private var showRepos = false
    @State private var statusMessage: String?
    @State private var sourceRoute: SourceRoute?

    private struct SourceRoute: Hashable {
        let source: ExtensionEntry
        let tab: SourceCatalogTab
    }

    private var selectedKind: MediaKind { selectedKindIndex == 0 ? .video : .comic }

    private var activeSection: Binding<Int> {
        selectedKindIndex == 0 ? $videoSection : $comicSection
    }

    private var currentSectionIndex: Int {
        selectedKindIndex == 0 ? videoSection : comicSection
    }

    private var sources: [ExtensionEntry] {
        store.installedSources(kind: selectedKind)
    }

    private var lastUsedSource: ExtensionEntry? {
        let id = selectedKind == .video
            ? store.preferences.lastUsedVideoSourceId
            : store.preferences.lastUsedComicSourceId
        guard let id else { return nil }
        return sources.first { $0.pkg == id }
    }

    private var pinnedSources: [ExtensionEntry] {
        sources.filter(\.pinned)
    }

    private var languageGroups: [(lang: String, items: [ExtensionEntry])] {
        let unpinned = sources.filter { !$0.pinned }
        let grouped = Dictionary(grouping: unpinned) { $0.language.uppercased() }
        return grouped.keys.sorted().map { ($0, grouped[$0] ?? []) }
    }

    private func matchesExtQuery(_ ext: ExtensionEntry) -> Bool {
        let q = extSearchQuery.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !q.isEmpty else { return true }
        return ext.name.localizedCaseInsensitiveContains(q) ||
            ext.language.localizedCaseInsensitiveContains(q) ||
            ext.pkg.localizedCaseInsensitiveContains(q)
    }

    private var extensionPackages: [[ExtensionEntry]] {
        ExtensionPackageGrouping.groups(store.extensions.filter { $0.kind == selectedKind })
            .filter { $0.contains(where: matchesExtQuery) }
    }

    private var pendingUpdates: [ExtensionEntry] {
        extensionPackages.filter(ExtensionPackageGrouping.needsUpdate).map { group in
            group.first(where: \.hasCompatibleUpdate) ?? group[0]
        }
    }

    private var failedExtensions: [ExtensionEntry] {
        extensionPackages.filter { group in !ExtensionPackageGrouping.needsUpdate(group) && group.contains { $0.installed && $0.loadError != nil } }
            .compactMap { $0.first { $0.installed && $0.loadError != nil } }
    }

    private var installedExtensions: [ExtensionEntry] {
        extensionPackages.filter { group in
            group.contains(where: \.installed) && !ExtensionPackageGrouping.needsUpdate(group) &&
            !group.contains { $0.installed && $0.loadError != nil }
        }.compactMap { $0.first(where: \.installed) }
    }

    private var availableByLanguage: [(lang: String, items: [ExtensionEntry])] {
        let available = extensionPackages.filter { !$0.contains(where: \.installed) }
        let grouped = Dictionary(grouping: available) { $0.count > 1 ? "MULTI" : $0[0].language.uppercased() }
        return grouped.keys.sorted().map { ($0, (grouped[$0] ?? []).map { $0[0] }) }
    }

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                M3PillTabRow(
                    items: [
                        M3TabItem(
                            id: 0,
                            title: "Videos",
                            badgeCount: store.eligibleExtensionUpdatesCount(kind: .video)
                        ),
                        M3TabItem(
                            id: 1,
                            title: "Comics",
                            badgeCount: store.eligibleExtensionUpdatesCount(kind: .comic)
                        )
                    ],
                    selectedIndex: $selectedKindIndex
                )

                M3PrimaryTabBar(
                    items: [
                        M3TabItem(id: 0, title: "Sources"),
                        M3TabItem(
                            id: 1,
                            title: "Extensions",
                            badgeCount: store.eligibleExtensionUpdatesCount(kind: selectedKind)
                        ),
                        M3TabItem(id: 2, title: "Migrate")
                    ],
                    selectedIndex: activeSection
                )

                if currentSectionIndex == 1 && isSearchingExts {
                    HStack(spacing: 8) {
                        Image(systemName: "magnifyingglass")
                            .foregroundStyle(palette.onSurfaceVariant)
                        TextField("Search extensions", text: $extSearchQuery)
                            .textFieldStyle(.plain)
                        if !extSearchQuery.isEmpty {
                            Button { extSearchQuery = "" } label: {
                                Image(systemName: "xmark.circle.fill")
                                    .foregroundStyle(palette.onSurfaceVariant)
                            }
                        }
                    }
                    .padding(.horizontal, 14)
                    .padding(.vertical, 10)
                    .background(palette.surfaceContainerHigh, in: Capsule())
                    .padding(.horizontal, 16)
                    .padding(.vertical, 8)
                }

                if let statusMessage {
                    Text(statusMessage)
                        .font(.caption)
                        .foregroundStyle(palette.onSurfaceVariant)
                        .padding(.horizontal, 16)
                        .padding(.vertical, 6)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }

                Group {
                    if currentSectionIndex == 0 {
                        sourcesList
                    } else if currentSectionIndex == 1 {
                        extensionsList
                    } else {
                        MigrationView(kind: selectedKind)
                    }
                }
                .screenTabSwipe(selection: activeSection, values: [0, 1, 2])
            }
            .background(palette.background.ignoresSafeArea())
            .navigationTitle("")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Text("Browse")
                        .font(.title2.weight(.semibold))
                        .foregroundStyle(palette.onSurface)
                }
                ToolbarItem(placement: .topBarTrailing) {
                    HStack(spacing: 14) {
                        if currentSectionIndex == 1 {
                            Button {
                                withAnimation { isSearchingExts.toggle() }
                            } label: {
                                Image(systemName: "magnifyingglass")
                            }
                        } else {
                            NavigationLink {
                                GlobalSearchView(kind: selectedKind)
                            } label: {
                                Image(systemName: "globe")
                            }
                        }
                        Button {
                            showRepos = true
                        } label: {
                            Image(systemName: "server.rack")
                        }
                        .accessibilityLabel("Repositories")
                    }
                }
            }
            .onAppear { applyPendingRoute() }
            .onChange(of: store.requestedBrowseSection) { _, _ in applyPendingRoute() }
            .navigationDestination(item: $sourceRoute) { route in
                SourceCatalogView(source: route.source, initialTab: route.tab)
            }
            .sheet(isPresented: $showRepos) {
                RepositoriesView(kind: selectedKind)
            }
            .fileImporter(
                isPresented: $showJSImporter,
                allowedContentTypes: [.javaScript, .sourceCode, .plainText, .json],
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

    private func applyPendingRoute() {
        if let kind = store.requestedBrowseKind {
            selectedKindIndex = kind == .video ? 0 : 1
            store.requestedBrowseKind = nil
        }
        if let section = store.requestedBrowseSection {
            if selectedKindIndex == 0 {
                videoSection = section
            } else {
                comicSection = section
            }
            store.requestedBrowseSection = nil
        }
    }

    // MARK: - Sources Screen (matching SourcesScreen.kt + BaseSourceItem.kt)

    private var sourcesList: some View {
        Group {
            if sources.isEmpty {
                VStack(spacing: 14) {
                    ContentUnavailableView(
                        "No \(selectedKind.displayName.lowercased()) sources",
                        systemImage: "square.stack.3d.up",
                        description: Text("Add a JS extension repository or import a local .js file in Extensions.")
                    )
                    Button("Manage extensions") {
                        activeSection.wrappedValue = 1
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(palette.primary)
                    .foregroundStyle(palette.onPrimary)
                }
                .frame(maxHeight: .infinity)
            } else {
                List {
                    if let last = lastUsedSource {
                        Section {
                            M3ListGroupHeader(text: "Last used")
                                .listRowInsets(EdgeInsets())
                                .listRowSeparator(.hidden)
                                .listRowBackground(palette.background)
                            sourceRow(last)
                                .listRowInsets(EdgeInsets())
                                .listRowSeparator(.hidden)
                                .listRowBackground(palette.background)
                        }
                    }

                    if !pinnedSources.isEmpty {
                        Section {
                            M3ListGroupHeader(text: "Pinned")
                                .listRowInsets(EdgeInsets())
                                .listRowSeparator(.hidden)
                                .listRowBackground(palette.background)
                            ForEach(pinnedSources) { src in
                                sourceRow(src)
                                    .listRowInsets(EdgeInsets())
                                    .listRowSeparator(.hidden)
                                    .listRowBackground(palette.background)
                            }
                        }
                    }

                    ForEach(languageGroups, id: \.lang) { group in
                        Section {
                            M3ListGroupHeader(text: group.lang.isEmpty ? "OTHER" : group.lang)
                                .listRowInsets(EdgeInsets())
                                .listRowSeparator(.hidden)
                                .listRowBackground(palette.background)
                            ForEach(group.items) { src in
                                sourceRow(src)
                                    .listRowInsets(EdgeInsets())
                                    .listRowSeparator(.hidden)
                                    .listRowBackground(palette.background)
                            }
                        }
                    }
                }
                .listStyle(.plain)
                .scrollContentBackground(.hidden)
                .padding(.bottom, MiyomiTheme.floatingTabBarClearance)
            }
        }
    }

    private func sourceRow(_ source: ExtensionEntry) -> some View {
        HStack(spacing: 14) {
            Button {
                sourceRoute = SourceRoute(source: source, tab: .popular)
            } label: {
                HStack(spacing: 14) {
                    CoverImageView(
                        customCoverPath: nil,
                        remoteURL: source.iconUrl.flatMap(URL.init(string:)),
                        placeholderIcon: "puzzlepiece.extension"
                    )
                    .frame(width: 44, height: 44)
                    .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))

                    VStack(alignment: .leading, spacing: 2) {
                        Text(source.name)
                            .font(.subheadline.weight(.medium))
                            .foregroundStyle(palette.onSurface)
                            .lineLimit(1)
                        Text(source.language.uppercased())
                            .font(.caption)
                            .foregroundStyle(palette.onSurfaceVariant)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Browse \(source.name)")

            Spacer(minLength: 4)

            Button {
                sourceRoute = SourceRoute(source: source, tab: .latest)
            } label: {
                Text("Latest")
                    .font(.subheadline.weight(.medium))
                    .foregroundStyle(palette.primary)
            }
            .buttonStyle(.borderless)

            Button {
                store.toggleExtensionFlag(source, pinned: !source.pinned)
            } label: {
                Image(systemName: source.pinned ? "pin.fill" : "pin")
                    .font(.system(size: 16))
                    .foregroundStyle(source.pinned ? palette.primary : palette.onSurfaceVariant)
                    .frame(width: 34, height: 34)
            }
            .buttonStyle(.borderless)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 8)
    }

    // MARK: - Extensions Screen (matching ExtensionsScreen.kt)

    private var extensionsList: some View {
        List {
            Section {
                Button {
                    showRepos = true
                } label: {
                    HStack(spacing: 14) {
                        Image(systemName: "server.rack")
                            .foregroundStyle(palette.primary)
                            .frame(width: 28)
                        Text("Extension repositories")
                            .foregroundStyle(palette.onSurface)
                    }
                    .padding(.vertical, 4)
                }
                .listRowBackground(palette.surfaceContainerLow)

                Button {
                    showJSImporter = true
                } label: {
                    HStack(spacing: 14) {
                        Image(systemName: "doc.badge.plus")
                            .foregroundStyle(palette.primary)
                            .frame(width: 28)
                        Text("Import local .js extension")
                            .foregroundStyle(palette.onSurface)
                    }
                    .padding(.vertical, 4)
                }
                .listRowBackground(palette.surfaceContainerLow)
            }

            if !pendingUpdates.isEmpty {
                Section {
                    HStack {
                        Text("Updates pending (\(pendingUpdates.count))")
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(palette.onSurfaceVariant)
                        Spacer()
                        Button("Update all") {
                            Task {
                                for ext in pendingUpdates {
                                    try? await store.installOrUpdateExtensionPackage(ext)
                                }
                            }
                        }
                        .font(.caption.weight(.bold))
                        .padding(.horizontal, 12)
                        .padding(.vertical, 6)
                        .background(palette.primary, in: Capsule())
                        .foregroundStyle(palette.onPrimary)
                        .buttonStyle(.borderless)
                    }
                    .padding(.horizontal, 16)
                    .padding(.vertical, 6)
                    .listRowInsets(EdgeInsets())
                    .listRowSeparator(.hidden)
                    .listRowBackground(palette.background)

                    ForEach(pendingUpdates) { ext in
                        extensionRow(ext, actionTitle: "Update")
                            .listRowInsets(EdgeInsets())
                            .listRowSeparator(.hidden)
                            .listRowBackground(palette.background)
                    }
                }
            }

            if !failedExtensions.isEmpty {
                Section {
                    M3ListGroupHeader(text: "Not loaded")
                        .listRowInsets(EdgeInsets())
                        .listRowSeparator(.hidden)
                        .listRowBackground(palette.background)
                    ForEach(failedExtensions) { ext in
                        installedExtensionRow(ext)
                            .listRowInsets(EdgeInsets())
                            .listRowSeparator(.hidden)
                            .listRowBackground(palette.background)
                    }
                }
            }

            if !installedExtensions.isEmpty {
                Section {
                    M3ListGroupHeader(text: "Installed")
                        .listRowInsets(EdgeInsets())
                        .listRowSeparator(.hidden)
                        .listRowBackground(palette.background)
                    ForEach(installedExtensions) { ext in
                        installedExtensionRow(ext)
                            .listRowInsets(EdgeInsets())
                            .listRowSeparator(.hidden)
                            .listRowBackground(palette.background)
                    }
                }
            }

            ForEach(availableByLanguage, id: \.lang) { group in
                Section {
                    M3ListGroupHeader(text: group.lang.isEmpty ? "OTHER" : group.lang)
                        .listRowInsets(EdgeInsets())
                        .listRowSeparator(.hidden)
                        .listRowBackground(palette.background)
                    ForEach(group.items) { ext in
                        extensionRow(ext, actionTitle: "Install")
                            .listRowInsets(EdgeInsets())
                            .listRowSeparator(.hidden)
                            .listRowBackground(palette.background)
                    }
                }
            }
        }
        .listStyle(.plain)
        .scrollContentBackground(.hidden)
        .refreshable {
            await store.refreshRepositories(kind: selectedKind)
        }
        .padding(.bottom, MiyomiTheme.floatingTabBarClearance)
    }

    private func installedExtensionRow(_ ext: ExtensionEntry) -> some View {
        NavigationLink {
            ExtensionDetailsView(ext: ext)
        } label: {
            HStack(spacing: 14) {
                CoverImageView(
                    customCoverPath: nil,
                    remoteURL: ext.iconUrl.flatMap(URL.init(string:)),
                    placeholderIcon: "puzzlepiece.extension"
                )
                .frame(width: 44, height: 44)
                .clipShape(RoundedRectangle(cornerRadius: 8))

                VStack(alignment: .leading, spacing: 2) {
                    HStack(spacing: 6) {
                        Text(ext.name)
                            .font(.subheadline.weight(.medium))
                            .foregroundStyle(palette.onSurface)
                        if ext.isNSFW {
                            StatusTag(text: "18+", tint: palette.error)
                        }
                        if ext.loadError != nil {
                            StatusTag(text: "Error", tint: .orange)
                        }
                    }
                    Text("\(store.extensionPackageLanguage(ext)) • v\(ext.version)")
                        .font(.caption)
                        .foregroundStyle(palette.onSurfaceVariant)
                }
                Spacer()
                Image(systemName: "gearshape")
                    .font(.system(size: 16))
                    .foregroundStyle(palette.onSurfaceVariant)
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 8)
        }
        .buttonStyle(.plain)
    }

    private func extensionRow(_ ext: ExtensionEntry, actionTitle: String) -> some View {
        HStack(spacing: 14) {
            CoverImageView(
                customCoverPath: nil,
                remoteURL: ext.iconUrl.flatMap(URL.init(string:)),
                placeholderIcon: "puzzlepiece.extension"
            )
            .frame(width: 44, height: 44)
            .clipShape(RoundedRectangle(cornerRadius: 8))

            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 6) {
                    Text(ext.name)
                        .font(.subheadline.weight(.medium))
                        .foregroundStyle(palette.onSurface)
                    if ext.isNSFW {
                        StatusTag(text: "18+", tint: palette.error)
                    }
                }
                Text("\(store.extensionPackageLanguage(ext)) • v\(ext.updateVersion ?? ext.version)")
                    .font(.caption)
                    .foregroundStyle(palette.onSurfaceVariant)
            }
            Spacer()
            Button(actionTitle) {
                Task {
                    do {
                        try await store.installOrUpdateExtensionPackage(ext)
                        statusMessage = "\(actionTitle)ed \(ext.name)."
                    } catch {
                        statusMessage = error.localizedDescription
                    }
                }
            }
            .buttonStyle(.borderedProminent)
            .tint(palette.primary)
            .foregroundStyle(palette.onPrimary)
            .controlSize(.small)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 8)
    }
}
