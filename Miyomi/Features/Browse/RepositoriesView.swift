import SwiftUI

struct RepositoriesView: View {
    let kind: MediaKind

    @Environment(AppStore.self) private var store
    @Environment(\.dismiss) private var dismiss

    @State private var urlInput = ""
    @State private var isAdding = false
    @State private var errorMessage: String?
    @State private var wrongKindOffer: MediaKind?

    private var repos: [ExtensionRepo] {
        store.repos.filter { $0.kind == kind }
    }

    var body: some View {
        NavigationStack {
            List {
                Section("Add Repository") {
                    TextField("https://.../index.json", text: $urlInput)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        .keyboardType(.URL)
                    Button {
                        Task { await addRepo(targetKind: kind) }
                    } label: {
                        if isAdding {
                            ProgressView()
                        } else {
                            Text("Add \(kind.displayName) Repository")
                        }
                    }
                    .disabled(isAdding || urlInput.trimmingCharacters(in: .whitespaces).isEmpty)

                    if let errorMessage {
                        Text(errorMessage)
                            .font(.caption)
                            .foregroundStyle(.red)
                    }
                }

                Section("Saved Repositories (\(repos.count))") {
                    if repos.isEmpty {
                        Text("No repositories added yet.")
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                    } else {
                        ForEach(repos) { repo in
                            VStack(alignment: .leading, spacing: 4) {
                                Text(repo.name).font(.subheadline.weight(.semibold))
                                Text(repo.indexUrl)
                                    .font(.caption2)
                                    .foregroundStyle(.secondary)
                                    .lineLimit(2)
                                if !repo.signingKey.isEmpty {
                                    Text("Key: \(repo.signingKey.prefix(16))...")
                                        .font(.caption2.monospaced())
                                        .foregroundStyle(.secondary)
                                }
                            }
                            .swipeActions(edge: .trailing) {
                                Button(role: .destructive) {
                                    store.removeRepository(repo)
                                } label: {
                                    Label("Delete", systemImage: "trash")
                                }
                            }
                        }
                    }
                }
            }
            .navigationTitle("\(kind.displayName) Repos")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button("Done") { dismiss() }
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button {
                        Task { await store.refreshRepositories(kind: kind) }
                    } label: {
                        Image(systemName: "arrow.clockwise")
                    }
                }
            }
            .alert(
                "Wrong Repository Type",
                isPresented: Binding(
                    get: { wrongKindOffer != nil },
                    set: { if !$0 { wrongKindOffer = nil } }
                )
            ) {
                if let offer = wrongKindOffer {
                    Button("Add to \(offer.displayName)") {
                        Task { await addRepo(targetKind: offer) }
                    }
                }
                Button("Cancel", role: .cancel) {}
            } message: {
                if let offer = wrongKindOffer {
                    Text("This repository contains \(offer.displayName.lowercased()) extensions instead. Would you like to add it there?")
                }
            }
        }
    }

    private func addRepo(targetKind: MediaKind) async {
        isAdding = true
        errorMessage = nil
        defer { isAdding = false }
        do {
            _ = try await store.addRepository(rawURL: urlInput, expectedKind: targetKind)
            urlInput = ""
        } catch ExtensionRepoError.wrongMediaKind(let actual) {
            wrongKindOffer = actual
        } catch {
            errorMessage = error.localizedDescription
        }
    }
}
