import SwiftUI

struct UpdatesView: View {
    @State private var updates: [UpdateEntry] = []

    var body: some View {
        NavigationStack {
            Group {
                if updates.isEmpty {
                    ContentUnavailableView(
                        "No Updates",
                        systemImage: "bell",
                        description: Text("New episodes and chapters from your library will appear here.")
                    )
                } else {
                    List(updates) { entry in
                        VStack(alignment: .leading, spacing: 4) {
                            Text(entry.mediaTitle)
                                .font(.headline)
                            Text(entry.itemTitle)
                                .font(.subheadline)
                                .foregroundStyle(.secondary)
                        }
                    }
                }
            }
            .navigationTitle("Updates")
        }
    }
}
