import SwiftUI

struct BrowseView: View {
    @State private var selectedKind: MediaKind = .video
    @State private var selectedSection = 0

    var body: some View {
        NavigationStack {
            VStack(spacing: 12) {
                Picker("Media Type", selection: $selectedKind) {
                    ForEach(MediaKind.allCases) { kind in
                        Text(kind.displayName).tag(kind)
                    }
                }
                .pickerStyle(.segmented)
                .padding(.horizontal)

                Picker("Section", selection: $selectedSection) {
                    Text("Sources").tag(0)
                    Text("Extensions").tag(1)
                }
                .pickerStyle(.segmented)
                .padding(.horizontal)

                ContentUnavailableView(
                    selectedSection == 0
                        ? "No \(selectedKind.displayName) Sources"
                        : "No \(selectedKind.displayName) Extensions",
                    systemImage: selectedSection == 0 ? "square.stack.3d.up" : "puzzlepiece.extension",
                    description: Text(
                        "iOS uses JavaScriptCore extensions instead of Android APKs. Repository management will be added next."
                    )
                )
                .frame(maxHeight: .infinity)
            }
            .padding(.top, 8)
            .navigationTitle("Browse")
        }
    }
}
