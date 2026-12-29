import SwiftUI

// MARK: - Material 3 Badges (matching LibraryBadges.kt & BrowseBadges.kt)

struct M3Badge: View {
    var text: String? = nil
    var systemImage: String? = nil
    var background: Color
    var foreground: Color

    var body: some View {
        Group {
            if let systemImage {
                Image(systemName: systemImage)
                    .font(.system(size: 9, weight: .bold))
            } else if let text {
                Text(text)
                    .font(.system(size: 10, weight: .semibold))
            }
        }
        .foregroundStyle(foreground)
        .padding(.horizontal, 4.5)
        .padding(.vertical, 2.5)
        .background(background)
    }
}

struct M3BadgeGroup: View {
    var downloads: Int = 0
    var unfinished: Int = 0
    var language: String? = nil
    var inLibrary: Bool = false

    @Environment(\.miyomiPalette) private var palette

    var body: some View {
        HStack(spacing: 1) {
            if inLibrary {
                M3Badge(
                    systemImage: "books.vertical.fill",
                    background: palette.primary,
                    foreground: palette.onPrimary
                )
            }
            if downloads > 0 {
                M3Badge(
                    text: "\(downloads)",
                    background: palette.tertiary,
                    foreground: palette.onTertiary
                )
            }
            if unfinished > 0 {
                M3Badge(
                    text: "\(unfinished)",
                    background: palette.secondary,
                    foreground: palette.onSecondary
                )
            }
            if let language, !language.isEmpty {
                M3Badge(
                    text: language.uppercased(),
                    background: palette.tertiary,
                    foreground: palette.onTertiary
                )
            }
        }
        .clipShape(RoundedRectangle(cornerRadius: 4, style: .continuous))
    }
}

// MARK: - Material 3 Primary Tab Row (with underline indicator)

struct M3TabItem: Identifiable {
    let id: Int
    let title: String
    var badgeCount: Int? = nil
    var badgeCap: Int = 99
}

struct M3PrimaryTabBar: View {
    let items: [M3TabItem]
    @Binding var selectedIndex: Int
    var scrollable: Bool = false

    @Environment(\.miyomiPalette) private var palette
    @Namespace private var underlineNamespace

    var body: some View {
        Group {
            if scrollable {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 0) {
                        ForEach(items) { item in
                            tabCell(item, expand: false)
                        }
                    }
                    .padding(.horizontal, 8)
                }
            } else {
                HStack(spacing: 0) {
                    ForEach(items) { item in
                        tabCell(item, expand: true)
                    }
                }
            }
        }
        .background(palette.surface)
        .screenTabSwipe(selection: $selectedIndex, values: items.map(\.id), enabled: !scrollable)
        .overlay(alignment: .bottom) {
            Rectangle()
                .fill(palette.outlineVariant.opacity(0.6))
                .frame(height: 0.7)
        }
    }

    private func tabCell(_ item: M3TabItem, expand: Bool) -> some View {
        let selected = selectedIndex == item.id
        return Button {
            withAnimation(.easeInOut(duration: 0.2)) {
                selectedIndex = item.id
            }
        } label: {
            VStack(spacing: 0) {
                HStack(spacing: 5) {
                    Text(item.title)
                        .font(.subheadline.weight(selected ? .semibold : .medium))
                        .foregroundStyle(selected ? palette.primary : palette.onSurface.opacity(0.78))
                        .lineLimit(1)
                    if let count = item.badgeCount, count > 0 {
                        let label = count > item.badgeCap ? "\(item.badgeCap)+" : "\(count)"
                        Text(label)
                            .font(.system(size: 10, weight: .bold))
                            .foregroundStyle(selected ? palette.onPrimary : palette.onSurfaceVariant)
                            .padding(.horizontal, 5)
                            .padding(.vertical, 1.5)
                            .background(
                                Capsule().fill(selected ? palette.primary : palette.surfaceContainerHighest)
                            )
                    }
                }
                .padding(.horizontal, expand ? 6 : 14)
                .frame(height: 44)
                .frame(maxWidth: expand ? .infinity : nil)

                ZStack {
                    Color.clear.frame(height: 3)
                    if selected {
                        RoundedRectangle(cornerRadius: 2)
                            .fill(palette.primary)
                            .frame(height: 3)
                            .padding(.horizontal, expand ? 20 : 12)
                            .matchedGeometryEffect(id: "m3-tab-underline", in: underlineNamespace)
                    }
                }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}

// MARK: - Material 3 Pill Tabs (matching TabbedScreen.kt pillTabs = true)

struct M3PillTabRow: View {
    let items: [M3TabItem]
    @Binding var selectedIndex: Int

    @Environment(\.miyomiPalette) private var palette

    var body: some View {
        HStack(spacing: 10) {
            ForEach(items) { item in
                let selected = selectedIndex == item.id
                Button {
                    withAnimation(.easeInOut(duration: 0.18)) {
                        selectedIndex = item.id
                    }
                } label: {
                    HStack(spacing: 6) {
                        Text(item.title.uppercased())
                            .font(.system(size: 12, weight: .semibold))
                            .tracking(1.3)
                            .foregroundStyle(selected ? palette.onSurface : palette.onSurfaceVariant)
                        if let count = item.badgeCount, count > 0 {
                            Text(count > 99 ? "99+" : "\(count)")
                                .font(.system(size: 10, weight: .bold))
                                .foregroundStyle(palette.onPrimary)
                                .padding(.horizontal, 5)
                                .padding(.vertical, 1.5)
                                .background(Capsule().fill(palette.primary))
                        }
                    }
                    .frame(minHeight: 38)
                    .padding(.horizontal, 20)
                    .background(
                        Capsule()
                            .fill(selected ? palette.surfaceContainerHigh : Color.clear)
                    )
                    .overlay(
                        Capsule()
                            .strokeBorder(selected ? palette.primary : palette.outlineVariant, lineWidth: 1)
                    )
                }
                .buttonStyle(.plain)
            }
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 10)
        .background(palette.surface)
        .screenTabSwipe(selection: $selectedIndex, values: items.map(\.id))
    }
}

// MARK: - Material 3 Section Header (ListGroupHeader & SourceHeader)

struct M3ListGroupHeader: View {
    let text: String
    @Environment(\.miyomiPalette) private var palette

    var body: some View {
        Text(text)
            .font(.subheadline.weight(.semibold))
            .foregroundStyle(palette.onSurfaceVariant)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 16)
            .padding(.vertical, 8)
    }
}

// MARK: - Material 3 Animated Shimmer Block (matching VideoShimmer)

struct M3ShimmerBlock: View {
    @Environment(\.miyomiPalette) private var palette
    @State private var phase: CGFloat = -1

    var body: some View {
        GeometryReader { geo in
            let width = geo.size.width
            Rectangle()
                .fill(
                    LinearGradient(
                        colors: [
                            palette.surfaceContainerHigh,
                            palette.surfaceContainerHighest,
                            palette.surfaceContainerHigh
                        ],
                        startPoint: UnitPoint(x: phase, y: 0),
                        endPoint: UnitPoint(x: phase + 1, y: 1)
                    )
                )
                .onAppear {
                    withAnimation(.linear(duration: 1.2).repeatForever(autoreverses: false)) {
                        phase = width > 0 ? 1.5 : 1.5
                    }
                }
        }
    }
}

// MARK: - Material 3 Library Items (matching CommonMangaItem.kt)

struct M3ContinueButton: View {
    var compact: Bool = false
    let action: () -> Void
    @Environment(\.miyomiPalette) private var palette

    var body: some View {
        Button(action: action) {
            Image(systemName: "play.fill")
                .font(.system(size: compact ? 11 : 13, weight: .bold))
                .foregroundStyle(palette.onPrimaryContainer)
                .frame(width: compact ? 28 : 32, height: compact ? 28 : 32)
                .background(
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .fill(palette.primaryContainer.opacity(0.92))
                )
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Resume")
    }
}

struct M3LibraryGridItem: View {
    let title: String
    let customCoverPath: String?
    let remoteURL: URL?
    let displayMode: MediaDisplayMode
    var downloadsCount: Int = 0
    var unfinishedCount: Int = 0
    var languageCode: String? = nil
    var isSelected: Bool = false
    var showInLibraryBadge: Bool = false
    var dimInLibrary: Bool = false
    var onContinue: (() -> Void)? = nil

    @Environment(\.miyomiPalette) private var palette

    private var coverAlpha: Double {
        if isSelected { return 0.76 }
        if dimInLibrary && showInLibraryBadge { return MiyomiTheme.libraryCoverDimAlpha }
        return 1.0
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            ZStack {
                CoverImageView(
                    customCoverPath: customCoverPath,
                    remoteURL: remoteURL,
                    placeholderIcon: "photo"
                )
                .opacity(coverAlpha)
                .frame(maxWidth: .infinity, maxHeight: .infinity)

                if displayMode == .compactGrid {
                    VStack {
                        Spacer()
                        LinearGradient(
                            colors: [.clear, Color.black.opacity(0.72)],
                            startPoint: .top,
                            endPoint: .bottom
                        )
                        .frame(height: 68)
                    }

                    VStack {
                        Spacer()
                        HStack(alignment: .bottom, spacing: 4) {
                            Text(title)
                                .font(.system(size: 12, weight: .semibold))
                                .foregroundStyle(.white)
                                .lineLimit(2)
                                .shadow(color: .black.opacity(0.85), radius: 2, y: 1)
                                .padding(7)
                            Spacer(minLength: 0)
                            if let onContinue {
                                M3ContinueButton(compact: true, action: onContinue)
                                    .padding([.trailing, .bottom], 6)
                            }
                        }
                    }
                } else if let onContinue {
                    VStack {
                        Spacer()
                        HStack {
                            Spacer()
                            M3ContinueButton(compact: false, action: onContinue)
                                .padding(6)
                        }
                    }
                }

                // Top-start badges (Downloads, Unread/Unwatched, In Library)
                VStack {
                    HStack(alignment: .top) {
                        if showInLibraryBadge || downloadsCount > 0 || unfinishedCount > 0 {
                            M3BadgeGroup(
                                downloads: downloadsCount,
                                unfinished: unfinishedCount,
                                inLibrary: showInLibraryBadge
                            )
                        }
                        Spacer(minLength: 2)
                        if let languageCode, !languageCode.isEmpty {
                            M3BadgeGroup(language: languageCode)
                        }
                    }
                    .padding(4)
                    Spacer()
                }
            }
            .aspectRatio(2.0 / 3.0, contentMode: .fit)
            .clipShape(RoundedRectangle(cornerRadius: 4, style: .continuous))

            if displayMode == .comfortableGrid {
                Text(title)
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(isSelected ? palette.onSecondary : palette.onSurface)
                    .lineLimit(2)
                    .frame(maxWidth: .infinity, minHeight: 32, alignment: .topLeading)
                    .padding(4)
            }
        }
        .padding(4)
        .background(isSelected ? palette.secondary : Color.clear)
        .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
    }
}

struct M3MediaListRow: View {
    let title: String
    let customCoverPath: String?
    let remoteURL: URL?
    var downloadsCount: Int = 0
    var unfinishedCount: Int = 0
    var languageCode: String? = nil
    var isSelected: Bool = false
    var onContinue: (() -> Void)? = nil

    @Environment(\.miyomiPalette) private var palette

    var body: some View {
        HStack(spacing: 16) {
            CoverImageView(
                customCoverPath: customCoverPath,
                remoteURL: remoteURL,
                placeholderIcon: "photo"
            )
            .frame(width: 40, height: 40)
            .clipShape(RoundedRectangle(cornerRadius: 4, style: .continuous))

            Text(title)
                .font(.subheadline)
                .foregroundStyle(isSelected ? palette.onSecondaryContainer : palette.onSurface)
                .lineLimit(2)

            Spacer(minLength: 4)

            if downloadsCount > 0 || unfinishedCount > 0 || (languageCode != nil && !(languageCode?.isEmpty ?? true)) {
                M3BadgeGroup(
                    downloads: downloadsCount,
                    unfinished: unfinishedCount,
                    language: languageCode
                )
            }

            if let onContinue {
                M3ContinueButton(compact: true, action: onContinue)
            }
        }
        .frame(height: 56)
        .padding(.horizontal, 16)
        .background(isSelected ? palette.secondaryContainer.opacity(0.65) : Color.clear)
        .contentShape(Rectangle())
    }
}

// MARK: - Material 3 Bottom Action Menu (matching LibraryBottomActionMenu)

struct M3BottomActionItem: Identifiable {
    let id = UUID()
    let title: String
    let systemImage: String
    var destructive: Bool = false
    let action: () -> Void
}

struct M3BottomActionMenu: View {
    let items: [M3BottomActionItem]
    @Environment(\.miyomiPalette) private var palette

    var body: some View {
        HStack(spacing: 0) {
            ForEach(items) { item in
                Button(action: item.action) {
                    VStack(spacing: 4) {
                        Image(systemName: item.systemImage)
                            .font(.system(size: 19, weight: .medium))
                        Text(item.title)
                            .font(.system(size: 10.5, weight: .medium))
                            .lineLimit(1)
                    }
                    .foregroundStyle(item.destructive ? palette.error : palette.onSurface)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 10)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
        }
        .padding(.horizontal, 8)
        .padding(.bottom, 6)
        .background(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .fill(palette.surfaceContainerHigh)
                .shadow(color: .black.opacity(0.25), radius: 10, y: -2)
                .ignoresSafeArea(edges: .bottom)
        )
    }
}

// MARK: - Material 3 Section Card (matching StatsScreenContent SectionCard)

struct M3SectionCard<Content: View>: View {
    let title: String
    @ViewBuilder let content: Content
    @Environment(\.miyomiPalette) private var palette

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(title)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(palette.onSurfaceVariant)
            content
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(16)
        .background(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .fill(palette.surfaceContainer)
        )
        .padding(.horizontal, 16)
    }
}

// MARK: - Material 3 Preference Widgets (matching TriStateItem, SortItem, CheckboxItem, RadioItem)

struct M3TriStateRow: View {
    let title: String
    @Binding var state: TriStateFilter
    @Environment(\.miyomiPalette) private var palette

    var body: some View {
        Button {
            state = state.next()
        } label: {
            HStack(spacing: 16) {
                Image(systemName: iconName)
                    .font(.system(size: 20))
                    .foregroundStyle(iconColor)
                    .frame(width: 24)
                Text(title)
                    .font(.body)
                    .foregroundStyle(palette.onSurface)
                Spacer()
            }
            .padding(.horizontal, 20)
            .padding(.vertical, 12)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    private var iconName: String {
        switch state {
        case .disabled: return "square"
        case .included: return "checkmark.square.fill"
        case .excluded: return "minus.square.fill"
        }
    }

    private var iconColor: Color {
        switch state {
        case .disabled: return palette.onSurfaceVariant
        case .included: return palette.primary
        case .excluded: return palette.error
        }
    }
}

struct M3SortRow: View {
    let title: String
    let isSelected: Bool
    let descending: Bool
    var showRefreshIcon: Bool = false
    let action: () -> Void
    @Environment(\.miyomiPalette) private var palette

    var body: some View {
        Button(action: action) {
            HStack(spacing: 16) {
                Group {
                    if isSelected {
                        if showRefreshIcon {
                            Image(systemName: "arrow.clockwise")
                        } else {
                            Image(systemName: descending ? "arrow.down" : "arrow.up")
                        }
                    } else {
                        Color.clear
                    }
                }
                .font(.system(size: 15, weight: .bold))
                .foregroundStyle(palette.primary)
                .frame(width: 24)

                Text(title)
                    .font(.body)
                    .foregroundStyle(palette.onSurface)
                Spacer()
            }
            .padding(.horizontal, 20)
            .padding(.vertical, 12)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}

struct M3CheckboxRow: View {
    let title: String
    @Binding var checked: Bool
    @Environment(\.miyomiPalette) private var palette

    var body: some View {
        Button {
            checked.toggle()
        } label: {
            HStack(spacing: 16) {
                Image(systemName: checked ? "checkmark.square.fill" : "square")
                    .font(.system(size: 20))
                    .foregroundStyle(checked ? palette.primary : palette.onSurfaceVariant)
                    .frame(width: 24)
                Text(title)
                    .font(.body)
                    .foregroundStyle(palette.onSurface)
                Spacer()
            }
            .padding(.horizontal, 20)
            .padding(.vertical, 12)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}

struct M3RadioRow: View {
    let title: String
    let selected: Bool
    let action: () -> Void
    @Environment(\.miyomiPalette) private var palette

    var body: some View {
        Button(action: action) {
            HStack(spacing: 16) {
                Image(systemName: selected ? "largecircle.fill.circle" : "circle")
                    .font(.system(size: 20))
                    .foregroundStyle(selected ? palette.primary : palette.onSurfaceVariant)
                    .frame(width: 24)
                Text(title)
                    .font(.body)
                    .foregroundStyle(palette.onSurface)
                Spacer()
            }
            .padding(.horizontal, 20)
            .padding(.vertical, 12)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}

// MARK: - Tabbed Library Settings Sheet (matching VideoLibrarySettingsDialog & LibrarySettingsDialog)

struct LibrarySettingsSheet: View {
    let kind: MediaKind
    @Binding var settings: MediaLibraryDisplaySettings
    @Environment(\.dismiss) private var dismiss
    @Environment(\.miyomiPalette) private var palette
    @State private var tab = 0

    var body: some View {
        VStack(spacing: 0) {
            M3PrimaryTabBar(
                items: [
                    M3TabItem(id: 0, title: "Filter"),
                    M3TabItem(id: 1, title: "Sort"),
                    M3TabItem(id: 2, title: "Display")
                ],
                selectedIndex: $tab
            )

            ScrollView {
                VStack(alignment: .leading, spacing: 2) {
                    if tab == 0 {
                        M3TriStateRow(title: "Downloaded", state: $settings.downloaded)
                        M3TriStateRow(title: kind == .video ? "Unwatched" : "Unread", state: $settings.unfinished)
                        M3TriStateRow(title: "Started", state: $settings.started)
                        M3TriStateRow(title: "Completed", state: $settings.completed)
                        M3TriStateRow(title: "Tracked", state: $settings.tracked)
                    } else if tab == 1 {
                        ForEach(MediaSortMode.allCases) { mode in
                            M3SortRow(
                                title: mode.label(for: kind),
                                isSelected: settings.sortMode == mode,
                                descending: settings.descending,
                                showRefreshIcon: mode == .random
                            ) {
                                if mode == .random {
                                    settings.sortMode = .random
                                    settings.descending = false
                                    settings.randomSeed = Int.random(in: 1...999_999)
                                } else if settings.sortMode == mode {
                                    settings.descending.toggle()
                                } else {
                                    settings.sortMode = mode
                                }
                            }
                        }
                    } else {
                        Text("Display mode")
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(palette.onSurfaceVariant)
                            .padding(.horizontal, 20)
                            .padding(.top, 12)
                        ScrollView(.horizontal, showsIndicators: false) {
                            HStack(spacing: 8) {
                                ForEach(MediaDisplayMode.allCases) { mode in
                                    let selected = settings.displayMode == mode
                                    Button {
                                        settings.displayMode = mode
                                    } label: {
                                        Text(mode.displayName)
                                            .font(.caption.weight(.semibold))
                                            .foregroundStyle(selected ? palette.onSecondaryContainer : palette.onSurface)
                                            .padding(.horizontal, 14)
                                            .padding(.vertical, 8)
                                            .background(
                                                RoundedRectangle(cornerRadius: 8)
                                                    .fill(selected ? palette.secondaryContainer : Color.clear)
                                            )
                                            .overlay(
                                                RoundedRectangle(cornerRadius: 8)
                                                    .strokeBorder(selected ? Color.clear : palette.outlineVariant, lineWidth: 1)
                                            )
                                    }
                                    .buttonStyle(.plain)
                                }
                            }
                            .padding(.horizontal, 20)
                            .padding(.vertical, 8)
                        }

                        if settings.displayMode != .list {
                            HStack {
                                Text("Items per row")
                                    .font(.body)
                                    .foregroundStyle(palette.onSurface)
                                Spacer()
                                Text(settings.columns == 0 ? "Auto" : "\(settings.columns)")
                                    .font(.subheadline.weight(.semibold))
                                    .foregroundStyle(palette.primary)
                            }
                            .padding(.horizontal, 20)
                            .padding(.top, 8)

                            Slider(
                                value: Binding(
                                    get: { Double(settings.columns) },
                                    set: { settings.columns = Int($0.rounded()) }
                                ),
                                in: 0...6,
                                step: 1
                            )
                            .tint(palette.primary)
                            .padding(.horizontal, 20)
                        }

                        Text("Overlay")
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(palette.onSurfaceVariant)
                            .padding(.horizontal, 20)
                            .padding(.top, 14)
                        M3CheckboxRow(title: "Downloaded items", checked: $settings.downloadBadge)
                        M3CheckboxRow(title: kind == .video ? "Unwatched items" : "Unread items", checked: $settings.unfinishedBadge)
                        M3CheckboxRow(title: "Language", checked: $settings.languageBadge)
                        M3CheckboxRow(title: kind == .video ? "Continue watching button" : "Continue reading button", checked: $settings.showContinue)

                        Text("Tabs")
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(palette.onSurfaceVariant)
                            .padding(.horizontal, 20)
                            .padding(.top, 14)
                        M3CheckboxRow(title: "Show category tabs", checked: $settings.showTabs)
                        M3CheckboxRow(title: "Show number of items", checked: $settings.showCount)
                    }
                }
                .padding(.vertical, 8)
            }
        }
        .background(palette.surfaceContainerLow)
        .presentationDetents([.medium, .large])
        .presentationDragIndicator(.visible)
    }
}

// MARK: - Tabbed Updates Filter Sheet (matching VideoUpdatesFilterDialog)

struct UpdatesFilterSheet: View {
    let kind: MediaKind
    let categories: [LibraryCategory]
    let sources: [ExtensionEntry]
    @Binding var filters: UpdatesFilterSettings
    @Environment(\.miyomiPalette) private var palette
    @State private var tab = 0

    var body: some View {
        VStack(spacing: 0) {
            M3PrimaryTabBar(
                items: [
                    M3TabItem(id: 0, title: "Filter"),
                    M3TabItem(id: 1, title: "Categories"),
                    M3TabItem(id: 2, title: "Sources")
                ],
                selectedIndex: $tab
            )
            ScrollView {
                VStack(alignment: .leading, spacing: 2) {
                    if tab == 0 {
                        M3TriStateRow(title: "Downloaded", state: $filters.downloaded)
                        M3TriStateRow(title: kind == .video ? "Unwatched" : "Unread", state: $filters.unfinished)
                        M3TriStateRow(title: "Started", state: $filters.started)
                        M3TriStateRow(title: "Bookmarked", state: $filters.bookmarked)
                    } else if tab == 1 {
                        ForEach(categories) { cat in
                            M3CheckboxRow(
                                title: cat.name,
                                checked: Binding(
                                    get: { filters.categoryIds.contains(cat.id) },
                                    set: { isOn in
                                        if isOn { filters.categoryIds.insert(cat.id) } else { filters.categoryIds.remove(cat.id) }
                                    }
                                )
                            )
                        }
                    } else {
                        if sources.isEmpty {
                            Text("No installed sources.")
                                .font(.subheadline)
                                .foregroundStyle(palette.onSurfaceVariant)
                                .padding(20)
                        } else {
                            ForEach(sources) { src in
                                M3CheckboxRow(
                                    title: src.name,
                                    checked: Binding(
                                        get: { filters.sourceIds.contains(src.pkg) },
                                        set: { isOn in
                                            if isOn { filters.sourceIds.insert(src.pkg) } else { filters.sourceIds.remove(src.pkg) }
                                        }
                                    )
                                )
                            }
                        }
                    }
                }
                .padding(.vertical, 8)
            }
        }
        .background(palette.surfaceContainerLow)
        .presentationDetents([.medium])
        .presentationDragIndicator(.visible)
    }
}

// MARK: - Tabbed Episode/Chapter Filter & Sort Sheet (matching VideoEpisodeSettingsDialog)

struct UnitFilterSheet: View {
    let kind: MediaKind
    @Binding var settings: MediaUnitFilterSettings
    @Environment(\.miyomiPalette) private var palette
    @State private var tab = 0

    var body: some View {
        VStack(spacing: 0) {
            M3PrimaryTabBar(
                items: [
                    M3TabItem(id: 0, title: "Filter"),
                    M3TabItem(id: 1, title: "Sort"),
                    M3TabItem(id: 2, title: "Display")
                ],
                selectedIndex: $tab
            )
            ScrollView {
                VStack(alignment: .leading, spacing: 2) {
                    if tab == 0 {
                        M3TriStateRow(title: "Downloaded", state: $settings.downloaded)
                        M3TriStateRow(title: kind == .video ? "Unwatched" : "Unread", state: $settings.unfinished)
                        M3TriStateRow(title: "Bookmarked", state: $settings.bookmarked)
                    } else if tab == 1 {
                        ForEach(UnitSortMode.allCases) { mode in
                            M3SortRow(
                                title: mode.displayName,
                                isSelected: settings.sortMode == mode,
                                descending: settings.descending
                            ) {
                                if settings.sortMode == mode {
                                    settings.descending.toggle()
                                } else {
                                    settings.sortMode = mode
                                    settings.descending = false
                                }
                            }
                        }
                    } else {
                        M3RadioRow(title: "Source title", selected: !settings.displayNumberOnly) {
                            settings.displayNumberOnly = false
                        }
                        M3RadioRow(
                            title: kind == .video ? "Episode number" : "Chapter number",
                            selected: settings.displayNumberOnly
                        ) {
                            settings.displayNumberOnly = true
                        }
                    }
                }
                .padding(.vertical, 8)
            }
        }
        .background(palette.surfaceContainerLow)
        .presentationDetents([.medium])
        .presentationDragIndicator(.visible)
    }
}

// MARK: - Media Notes Screen (matching MangaNotesScreen / VideoNotesScreen)

struct MediaNotesView: View {
    let media: MediaItem
    @Environment(AppStore.self) private var store
    @Environment(\.miyomiPalette) private var palette
    @Environment(\.dismiss) private var dismiss
    @State private var text = ""

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(media.title)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(palette.onSurfaceVariant)
                .padding(.horizontal, 16)
                .padding(.top, 12)

            TextEditor(text: $text)
                .scrollContentBackground(.hidden)
                .padding(12)
                .background(
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .fill(palette.surfaceContainer)
                )
                .padding(.horizontal, 16)

            Spacer()
        }
        .background(palette.background.ignoresSafeArea())
        .navigationTitle("Notes")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button("Save") {
                    store.preferences.setNote(text, for: media.id)
                    dismiss()
                }
                .fontWeight(.semibold)
            }
        }
        .onAppear {
            text = store.preferences.note(for: media.id)
        }
    }
}
