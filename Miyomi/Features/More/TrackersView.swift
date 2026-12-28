import SwiftUI

struct TrackersView: View {
    @State private var editingService: TrackerService?
    @State private var tokenInput = ""
    @State private var refreshToggle = false

    var body: some View {
        List {
            Section {
                ForEach(TrackerService.allCases) { service in
                    let loggedIn = TrackerClient.shared.isLoggedIn(service)
                    HStack {
                        Label(service.displayName, systemImage: service.systemImage)
                        Spacer()
                        if loggedIn {
                            StatusTag(text: "Connected", tint: .green)
                            Button("Sign Out", role: .destructive) {
                                TrackerClient.shared.logout(service)
                                refreshToggle.toggle()
                            }
                            .buttonStyle(.borderless)
                            .font(.caption)
                        } else {
                            Button("Connect") {
                                tokenInput = ""
                                editingService = service
                            }
                            .buttonStyle(.bordered)
                            .controlSize(.small)
                        }
                    }
                }
            } footer: {
                Text("Tokens are stored securely in the iOS Keychain and used to search and sync progress from Video and Comic details.")
            }
        }
        .id(refreshToggle)
        .navigationTitle("Trackers")
        .navigationBarTitleDisplayMode(.inline)
        .alert(
            editingService.map { "Connect \($0.displayName)" } ?? "Connect Tracker",
            isPresented: Binding(
                get: { editingService != nil },
                set: { if !$0 { editingService = nil } }
            )
        ) {
            SecureField("OAuth Access Token", text: $tokenInput)
            Button("Save") {
                if let service = editingService, !tokenInput.trimmingCharacters(in: .whitespaces).isEmpty {
                    TrackerClient.shared.saveToken(tokenInput, for: service)
                    refreshToggle.toggle()
                }
                editingService = nil
            }
            Button("Cancel", role: .cancel) {
                editingService = nil
            }
        } message: {
            Text("Paste your personal OAuth access token for this service.")
        }
    }
}
