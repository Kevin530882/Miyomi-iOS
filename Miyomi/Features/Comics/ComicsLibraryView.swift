import SwiftUI

struct ComicsLibraryView: View {
    @State private var comics: [MediaItem] = []

    private let columns = Array(repeating: GridItem(.flexible(), spacing: 10), count: 3)

    var body: some View {
        NavigationStack {
            Group {
                if comics.isEmpty {
                    ContentUnavailableView(
                        "Your Comics Library is Empty",
                        systemImage: "books.vertical",
                        description: Text("Add a comic extension in Browse or import a CBZ archive later.")
                    )
                } else {
                    ScrollView {
                        LazyVGrid(columns: columns, spacing: 12) {
                            ForEach(comics) { comic in
                                VStack(alignment: .leading, spacing: 4) {
                                    RoundedRectangle(cornerRadius: 8)
                                        .fill(Color.secondary.opacity(0.2))
                                        .aspectRatio(2.0 / 3.0, contentMode: .fit)
                                    Text(comic.title)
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
            .navigationTitle("Comics")
        }
    }
}
