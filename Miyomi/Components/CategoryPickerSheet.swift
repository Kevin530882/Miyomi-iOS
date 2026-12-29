import SwiftUI

struct CategoryPickerSheet: View {
    let title: String
    let categories: [LibraryCategory]
    let initialSelection: Set<Int64>
    var allowRemovalWhenEmpty: Bool = true
    let onConfirm: (Set<Int64>) -> Void

    @Environment(\.dismiss) private var dismiss
    @Environment(\.miyomiPalette) private var palette
    @State private var selection: Set<Int64>

    init(
        title: String = "Set Categories",
        categories: [LibraryCategory],
        initialSelection: Set<Int64>,
        allowRemovalWhenEmpty: Bool = true,
        onConfirm: @escaping (Set<Int64>) -> Void
    ) {
        self.title = title
        self.categories = categories
        self.initialSelection = initialSelection
        self.allowRemovalWhenEmpty = allowRemovalWhenEmpty
        self.onConfirm = onConfirm
        _selection = State(initialValue: initialSelection)
    }

    var body: some View {
        NavigationStack {
            List {
                ForEach(categories) { category in
                    Button {
                        if selection.contains(category.id) {
                            selection.remove(category.id)
                        } else {
                            selection.insert(category.id)
                        }
                    } label: {
                        HStack {
                            Text(category.name)
                                .foregroundStyle(.primary)
                            Spacer()
                            Image(systemName: selection.contains(category.id) ? "checkmark.square.fill" : "square")
                                .font(.title3)
                                .foregroundStyle(selection.contains(category.id) ? palette.primary : palette.onSurfaceVariant)
                        }
                        .frame(minHeight: 40)
                    }
                }
            }
            .navigationTitle(title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button(selection.isEmpty && allowRemovalWhenEmpty ? "Remove" : "Save") {
                        onConfirm(selection)
                        dismiss()
                    }
                    .fontWeight(.semibold)
                }
            }
        }
    }
}
