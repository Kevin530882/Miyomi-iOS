import Photos
import PhotosUI
import SwiftUI
import UIKit

/// Loads either a custom local cover file or a remote artwork URL with optional source headers.
struct CoverImageView: View {
    let customCoverPath: String?
    let remoteURL: URL?
    var placeholderIcon: String = "photo"
    var contentMode: ContentMode = .fill

    var body: some View {
        Group {
            if let path = customCoverPath,
               let uiImage = UIImage(contentsOfFile: path) {
                Image(uiImage: uiImage)
                    .resizable()
                    .aspectRatio(contentMode: contentMode)
            } else if let remoteURL {
                AsyncImage(url: remoteURL) { phase in
                    switch phase {
                    case .success(let image):
                        image
                            .resizable()
                            .aspectRatio(contentMode: contentMode)
                    case .failure:
                        placeholder
                    case .empty:
                        ZStack {
                            placeholder
                            ProgressView()
                                .scaleEffect(0.75)
                        }
                    @unknown default:
                        placeholder
                    }
                }
            } else {
                placeholder
            }
        }
    }

    private var placeholder: some View {
        ZStack {
            Color.secondary.opacity(0.16)
            Image(systemName: placeholderIcon)
                .font(.title3)
                .foregroundStyle(.secondary.opacity(0.65))
        }
    }
}

/// 2:3 poster card matching Miyomi Android's compact overlay title, In-Library badge,
/// and 0.34 dimmed cover alpha on browse/search grids.
struct MediaPosterCard: View {
    let title: String
    let customCoverPath: String?
    let remoteURL: URL?
    var inLibraryBadge: Bool = false
    var dimInLibrary: Bool = false
    var topTrailingBadge: String? = nil
    var bottomBadge: String? = nil
    var isSelected: Bool = false
    var showSelectionOverlay: Bool = false

    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        ZStack(alignment: .bottomLeading) {
            CoverImageView(
                customCoverPath: customCoverPath,
                remoteURL: remoteURL,
                placeholderIcon: "film"
            )
            .opacity(dimInLibrary && inLibraryBadge ? MiyomiTheme.libraryCoverDimAlpha : 1.0)
            .frame(maxWidth: .infinity, maxHeight: .infinity)

            LinearGradient(
                colors: [.clear, .clear, Color.black.opacity(0.78)],
                startPoint: .top,
                endPoint: .bottom
            )

            VStack(alignment: .leading, spacing: 2) {
                if let bottomBadge, !bottomBadge.isEmpty {
                    Text(bottomBadge)
                        .font(.system(size: 9, weight: .semibold))
                        .foregroundStyle(MiyomiTheme.darkSurface)
                        .padding(.horizontal, 5)
                        .padding(.vertical, 2)
                        .background(Capsule().fill(MiyomiTheme.accent))
                }
                Text(title)
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.white)
                    .lineLimit(2)
                    .shadow(color: .black.opacity(0.65), radius: 2, y: 1)
            }
            .padding(7)

            // Top badges.
            VStack {
                HStack(alignment: .top) {
                    if inLibraryBadge {
                        Text("In library")
                            .font(.system(size: 9, weight: .bold))
                            .foregroundStyle(MiyomiTheme.darkSurface)
                            .padding(.horizontal, 5)
                            .padding(.vertical, 2.5)
                            .background(RoundedRectangle(cornerRadius: 4).fill(MiyomiTheme.accent))
                    }
                    Spacer(minLength: 2)
                    if let topTrailingBadge, !topTrailingBadge.isEmpty {
                        Text(topTrailingBadge)
                            .font(.system(size: 9, weight: .bold))
                            .foregroundStyle(.white)
                            .padding(.horizontal, 5)
                            .padding(.vertical, 2.5)
                            .background(RoundedRectangle(cornerRadius: 4).fill(Color.black.opacity(0.72)))
                    }
                }
                Spacer()
            }
            .padding(5)

            if showSelectionOverlay {
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .fill(isSelected ? MiyomiTheme.accent.opacity(0.28) : Color.clear)
                    .overlay(alignment: .topTrailing) {
                        Image(systemName: isSelected ? "checkmark.circle.fill" : "circle")
                            .font(.title3)
                            .foregroundStyle(isSelected ? MiyomiTheme.accent : .white)
                            .shadow(radius: 3)
                            .padding(6)
                    }
            }
        }
        .aspectRatio(2.0 / 3.0, contentMode: .fit)
        .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
        .overlay {
            if isSelected {
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .strokeBorder(MiyomiTheme.accent, lineWidth: 2.5)
            } else {
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .strokeBorder(
                        colorScheme == .dark ? Color.white.opacity(0.08) : Color.black.opacity(0.06),
                        lineWidth: 0.6
                    )
            }
        }
    }
}

/// Floating Back-to-Top circular button matching Miyomi Round 4 details layout.
struct BackToTopButton: View {
    let action: () -> Void
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        Button(action: action) {
            Image(systemName: "arrow.up")
                .font(.system(size: 15, weight: .bold))
                .foregroundStyle(colorScheme == .dark ? MiyomiTheme.darkSurface : .white)
                .frame(width: 44, height: 44)
                .background(
                    Circle()
                        .fill(MiyomiTheme.adaptiveAccent(for: colorScheme))
                        .shadow(color: .black.opacity(0.28), radius: 8, y: 3)
                )
        }
        .accessibilityLabel("Back to top")
    }
}

/// Compact badge pill used for counts, NSFW warnings, and format tags.
struct StatusTag: View {
    let text: String
    var tint: Color = .secondary

    var body: some View {
        Text(text)
            .font(.caption2.weight(.semibold))
            .foregroundStyle(tint)
            .padding(.horizontal, 6)
            .padding(.vertical, 2.5)
            .background(Capsule().fill(tint.opacity(0.14)))
    }
}

/// Full-screen zoomable cover viewer with Share, Save, Replace custom cover, and Reset controls.
struct CoverViewerSheet: View {
    let title: String
    let customCoverPath: String?
    let remoteURL: URL?
    let onReplaceCover: (Data) -> Void
    let onResetCover: () -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var scale: CGFloat = 1.0
    @State private var lastScale: CGFloat = 1.0
    @State private var selectedPhoto: PhotosPickerItem?
    @State private var alertMessage: String?

    var body: some View {
        NavigationStack {
            ZStack {
                Color.black.ignoresSafeArea()
                CoverImageView(
                    customCoverPath: customCoverPath,
                    remoteURL: remoteURL,
                    contentMode: .fit
                )
                .scaleEffect(scale)
                .gesture(
                    MagnificationGesture()
                        .onChanged { value in
                            scale = max(1.0, min(4.0, lastScale * value))
                        }
                        .onEnded { _ in
                            lastScale = scale
                        }
                )
                .onTapGesture(count: 2) {
                    withAnimation(.spring(response: 0.28, dampingFraction: 0.8)) {
                        scale = scale > 1.2 ? 1.0 : 2.2
                        lastScale = scale
                    }
                }
            }
            .navigationTitle(title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbarColorScheme(.dark, for: .navigationBar)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button("Close") { dismiss() }
                }
                ToolbarItemGroup(placement: .bottomBar) {
                    Button {
                        Task { await saveCoverToPhotos() }
                    } label: {
                        Label("Save", systemImage: "square.and.arrow.down")
                    }
                    Spacer()
                    PhotosPicker(selection: $selectedPhoto, matching: .images) {
                        Label("Custom Cover", systemImage: "photo.badge.plus")
                    }
                    Spacer()
                    if customCoverPath != nil {
                        Button(role: .destructive) {
                            onResetCover()
                            dismiss()
                        } label: {
                            Label("Reset", systemImage: "trash")
                        }
                    }
                }
            }
            .onChange(of: selectedPhoto) { _, newItem in
                guard let newItem else { return }
                Task {
                    if let data = try? await newItem.loadTransferable(type: Data.self) {
                        onReplaceCover(data)
                        dismiss()
                    }
                }
            }
            .alert("Cover", isPresented: Binding(
                get: { alertMessage != nil },
                set: { if !$0 { alertMessage = nil } }
            )) {
                Button("OK", role: .cancel) {}
            } message: {
                Text(alertMessage ?? "")
            }
        }
    }

    private func saveCoverToPhotos() async {
        let image: UIImage?
        if let path = customCoverPath, let local = UIImage(contentsOfFile: path) {
            image = local
        } else if let remoteURL, let data = try? await NetworkClient.shared.fetchData(from: remoteURL) {
            image = UIImage(data: data)
        } else {
            image = nil
        }

        guard let image else {
            alertMessage = "Could not load cover image to save."
            return
        }

        let status = await PHPhotoLibrary.requestAuthorization(for: .addOnly)
        guard status == .authorized || status == .limited else {
            alertMessage = "Photo Library permission is required to save covers."
            return
        }

        do {
            try await PHPhotoLibrary.shared().performChanges {
                PHAssetChangeRequest.creationRequestForAsset(from: image)
            }
            alertMessage = "Cover saved to Photos."
        } catch {
            alertMessage = "Failed to save cover: \(error.localizedDescription)"
        }
    }
}
