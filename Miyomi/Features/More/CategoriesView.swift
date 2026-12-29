import SwiftUI

struct CategoriesView: View {
    @Environment(AppStore.self) private var store
    @Environment(\.miyomiPalette) private var palette
    @State private var selectedPage = 0
    @State private var showCreateAlert = false
    @State private var newName = ""
    @State private var editingCategory: LibraryCategory?
    @State private var editName = ""

    private var selectedKind: MediaKind { selectedPage == 0 ? .video : .comic }

    private var categories: [LibraryCategory] {
        store.categories(for: selectedKind)
    }

    var body: some View {
        VStack(spacing: 0) {
            M3PrimaryTabBar(
                items: [
                    M3TabItem(id: 0, title: "Videos"),
                    M3TabItem(id: 1, title: "Comics")
                ],
                selectedIndex: $selectedPage
            )

            ScrollView {
                LazyVStack(spacing: 10) {
                    ForEach(categories) { category in
                        HStack(spacing: 14) {
                            Image(systemName: "line.3.horizontal")
                                .foregroundStyle(palette.onSurfaceVariant)
                            Text(category.name)
                                .font(.body.weight(.medium))
                                .foregroundStyle(palette.onSurface)
                            Spacer()
                            Button {
                                editingCategory = category
                                editName = category.name
                            } label: {
                                Image(systemName: "pencil")
                                    .foregroundStyle(palette.onSurfaceVariant)
                                    .frame(width: 34, height: 34)
                            }
                            .buttonStyle(.borderless)
                            Button {
                                store.deleteCategory(id: category.id)
                            } label: {
                                Image(systemName: "trash")
                                    .foregroundStyle(palette.onSurfaceVariant)
                                    .frame(width: 34, height: 34)
                            }
                            .buttonStyle(.borderless)
                        }
                        .padding(.horizontal, 16)
                        .padding(.vertical, 12)
                        .background(
                            RoundedRectangle(cornerRadius: 12, style: .continuous)
                                .fill(palette.surfaceContainer)
                        )
                    }
                }
                .padding(16)
                .padding(.bottom, 88)
            }
        }
        .screenTabSwipe(selection: $selectedPage, values: [0, 1])
        .background(palette.background.ignoresSafeArea())
        .overlay(alignment: .bottomTrailing) {
            Button {
                newName = ""
                showCreateAlert = true
            } label: {
                Label("Add", systemImage: "plus")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(palette.onPrimaryContainer)
                    .padding(.horizontal, 20)
                    .padding(.vertical, 14)
                    .background(
                        RoundedRectangle(cornerRadius: 16, style: .continuous)
                            .fill(palette.primaryContainer)
                            .shadow(color: .black.opacity(0.28), radius: 8, y: 3)
                    )
            }
            .padding(.trailing, 16)
            .padding(.bottom, 20)
        }
        .navigationTitle("Edit categories")
        .navigationBarTitleDisplayMode(.inline)
        .alert("Add category", isPresented: $showCreateAlert) {
            TextField("Name", text: $newName)
            Button("Add") {
                store.addCategory(name: newName, kind: selectedKind)
            }
            Button("Cancel", role: .cancel) {}
        }
        .alert("Rename category", isPresented: Binding(
            get: { editingCategory != nil },
            set: { if !$0 { editingCategory = nil } }
        )) {
            TextField("Name", text: $editName)
            Button("Save") {
                if let editingCategory {
                    store.renameCategory(id: editingCategory.id, name: editName)
                }
                editingCategory = nil
            }
            Button("Cancel", role: .cancel) {
                editingCategory = nil
            }
        }
    }
}
