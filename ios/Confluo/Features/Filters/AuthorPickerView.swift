// A searchable list of the stored posts' authors (GET /api/authors); tap rows to pick several.
import SwiftUI

struct AuthorPickerView: View {
    let authors: [Author]
    /// `Author.id` values (`platform:author_id`).
    @Binding var selection: Set<String>

    @State private var searchText = ""

    /// Authors whose name or handle contains the search text (case and accent insensitive).
    private var shownAuthors: [Author] {
        guard !searchText.isEmpty else { return authors }
        return authors.filter {
            $0.name.localizedStandardContains(searchText) || $0.handle.localizedStandardContains(searchText)
        }
    }

    var body: some View {
        List(shownAuthors) { author in
            Button { toggle(author) } label: {
                AuthorRow(author: author, isSelected: selection.contains(author.id))
            }
            .tint(.primary)
        }
        .overlay {
            if authors.isEmpty {
                ContentUnavailableView("No authors yet", systemImage: "person.2",
                                       description: Text("Authors appear here once posts are stored."))
            } else if shownAuthors.isEmpty {
                ContentUnavailableView.search(text: searchText)
            }
        }
        .searchable(text: $searchText, prompt: "Name or handle")
        .navigationTitle("Authors")
        .toolbar {
            Button("Clear") { selection = [] }
                .disabled(selection.isEmpty)
        }
    }

    private func toggle(_ author: Author) {
        if selection.contains(author.id) {
            selection.remove(author.id)
        } else {
            selection.insert(author.id)
        }
    }
}

/// One author: platform logo, name, handle, number of stored posts, and a checkmark when picked.
private struct AuthorRow: View {
    let author: Author
    let isSelected: Bool

    var body: some View {
        HStack(spacing: 12) {
            PlatformLogo(author.platform, size: 24)
            VStack(alignment: .leading, spacing: 2) {
                Text(author.name)
                Text("\(author.handle) · \(author.postCount) posts")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            Spacer()
            if isSelected {
                Image(systemName: "checkmark")
                    .foregroundStyle(.tint)
                    .fontWeight(.semibold)
            }
        }
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}
