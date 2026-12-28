import SwiftUI

struct CategoriesView: View {
    @Environment(AppStore.self) private var store
    @State private var selectedKind: MediaKind = .video
    @State private var newName = ""
    @State private var editingCategory: LibraryCategory?
    @State private var editName = ""

    private var categories: [LibraryCategory] {
        store.categories(for: selectedKind)
    }

    var body: some View {
        VStack(spacing: 8) {
            Picker("Kind", selection: $selectedKind) {
                ForEach(MediaKind.allCases) { kind in
                    Text(kind.displayName).tag(kind)
                }
            }
            .pickerStyle(.segmented)
            .padding(.horizontal)

            List {
                Section("Add Category") {
                    HStack {
                        TextField("Category name", text: $newName)
                        Button("Add") {
                            store.addCategory(name: newName, kind: selectedKind)
                            newName = ""
                        }
                        .disabled(newName.trimmingCharacters(in: .whitespaces).isEmpty)
                    }
                }

                Section("Existing") {
                    ForEach(categories) { category in
                        HStack {
                            Text(category.name)
                            Spacer()
                            Button("Rename") {
                                editingCategory = category
                                editName = category.name
                            }
                            .buttonStyle(.borderless)
                            .font(.caption)
                        }
                        .swipeActions(edge: .trailing) {
                            Button(role: .destructive) {
                                store.deleteCategory(id: category.id)
                            } label: {
                                Label("Delete", systemImage: "trash")
                            }
                        }
                    }
                }
            }
            .listStyle(.insetGrouped)
        }
        .navigationTitle("Categories")
        .navigationBarTitleDisplayMode(.inline)
        .alert("Rename Category", isPresented: Binding(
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
