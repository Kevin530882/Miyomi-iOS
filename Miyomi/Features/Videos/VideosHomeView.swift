import SwiftUI

struct VideosHomeView: View {
    private let categories = ["Anime", "Movies", "TV", "18+"]
    @State private var selectedCategory = "Anime"
    @State private var libraryItems: [MediaItem] = []

    private let columns = Array(repeating: GridItem(.flexible(), spacing: 10), count: 3)

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        ForEach(categories, id: \.self) { category in
                            Button {
                                selectedCategory = category
                            } label: {
                                Text(category)
                                    .font(.subheadline.weight(.medium))
                                    .padding(.horizontal, 14)
                                    .padding(.vertical, 8)
                                    .background(
                                        selectedCategory == category
                                            ? MiyomiTheme.accent
                                            : Color.secondary.opacity(0.15)
                                    )
                                    .foregroundStyle(
                                        selectedCategory == category
                                            ? MiyomiTheme.darkSurface
                                            : .primary
                                    )
                                    .clipShape(Capsule())
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .padding(.horizontal)
                    .padding(.vertical, 10)
                }

                if libraryItems.isEmpty {
                    ContentUnavailableView(
                        "No Videos Yet",
                        systemImage: "play.rectangle",
                        description: Text("Add a video extension in Browse to start watching.")
                    )
                    .frame(maxHeight: .infinity)
                } else {
                    ScrollView {
                        LazyVGrid(columns: columns, spacing: 12) {
                            ForEach(libraryItems) { item in
                                VStack(alignment: .leading, spacing: 4) {
                                    RoundedRectangle(cornerRadius: 8)
                                        .fill(Color.secondary.opacity(0.2))
                                        .aspectRatio(2.0 / 3.0, contentMode: .fit)
                                    Text(item.title)
                                        .font(.caption)
                                        .lineLimit(2)
                                }
                            }
                        }
                        .padding(.horizontal)
                        .padding(.top, 8)
                    }
                }
            }
            .navigationTitle("Videos")
        }
    }
}
