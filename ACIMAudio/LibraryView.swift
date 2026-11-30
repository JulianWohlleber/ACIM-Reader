import SwiftUI
import UniformTypeIdentifiers

/// The shelf.
///
/// One row per book, and the row is the book: title, who wrote it, and a rule
/// that fills as far as it has been heard — the same rule the chapter index
/// uses, so progress looks the same wherever it is shown.
struct LibraryView: View {
    @ObservedObject var shelf: Shelf
    @ObservedObject var progress: ReadingProgress
    let onOpen: (BookRef) -> Void
    let onClose: () -> Void

    @Environment(\.colorScheme) private var scheme
    private var theme: RamsTheme { RamsTheme.current(scheme) }

    @State private var importing = false
    @State private var failure: String?

    var body: some View {
        VStack(spacing: 0) {
            header
            ScrollView {
                VStack(spacing: 0) {
                    ForEach(shelf.books) { book in
                        row(book)
                    }
                    importRow
                }
            }
        }
        .background(theme.paperC.ignoresSafeArea())
        .fileImporter(isPresented: $importing,
                      allowedContentTypes: [UTType(filenameExtension: "epub") ?? .data],
                      allowsMultipleSelection: false) { result in
            if case .success(let urls) = result, let url = urls.first { bring(in: url) }
        }
    }

    private var header: some View {
        HStack {
            Text("Library").font(.ramsMedium(17)).foregroundStyle(theme.inkC)
            Spacer()
            Button("Done", action: onClose).panelLabel(theme)
        }
        .padding(.horizontal, Grid.margin)
        .frame(height: Grid.x(7))
        .hairline(theme)
    }

    private func row(_ book: BookRef) -> some View {
        Button {
            onOpen(book)
        } label: {
            VStack(alignment: .leading, spacing: Grid.x(0.5)) {
                HStack(alignment: .firstTextBaseline) {
                    Text(book.title)
                        .font(.ramsMedium(17))
                        .foregroundStyle(theme.inkC)
                        .lineLimit(2)
                        .multilineTextAlignment(.leading)
                    Spacer(minLength: Grid.x(2))
                    if book.id == shelf.openBookID {
                        Text("Reading").panelLabel(theme)
                    }
                }
                Text(book.author)
                    .font(.rams(13))
                    .foregroundStyle(theme.inkMutedC)
                    .lineLimit(1)
            }
            .padding(.vertical, Grid.x(2))
            .padding(.horizontal, Grid.margin)
            .frame(maxWidth: .infinity, alignment: .leading)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .hairline(theme)
        .contextMenu {
            if book.isImported {
                Button("Remove", role: .destructive) { shelf.remove(book) }
            }
        }
    }

    private var importRow: some View {
        VStack(alignment: .leading, spacing: Grid.x(0.5)) {
            Button { importing = true } label: {
                HStack(spacing: Grid.x(1)) {
                    Text("Add a book").font(.ramsMedium(17)).foregroundStyle(theme.accentC)
                    Spacer()
                    Text("EPUB").panelLabel(theme)
                }
                .padding(.vertical, Grid.x(2))
                .padding(.horizontal, Grid.margin)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)

            if let failure {
                Text(failure)
                    .font(.rams(13))
                    .foregroundStyle(theme.accentC)
                    .padding(.horizontal, Grid.margin)
                    .padding(.bottom, Grid.x(2))
            }
        }
    }

    /// Read the file now rather than keeping a reference to it: a document
    /// picked elsewhere may not be readable later, and the book should survive
    /// the folder it came from being moved.
    private func bring(in url: URL) {
        failure = nil
        let scoped = url.startAccessingSecurityScopedResource()
        defer { if scoped { url.stopAccessingSecurityScopedResource() } }
        do {
            let imported = try Epub.read(try Data(contentsOf: url))
            let id = "import-\(UUID().uuidString.prefix(8).lowercased())"
            let file = "\(id).json"
            try imported.corpus.write(to: Shelf.supportDirectory.appendingPathComponent(file),
                                      options: .atomic)
            shelf.add(BookRef(id: id,
                              title: imported.title,
                              author: imported.author.isEmpty ? "Imported" : imported.author,
                              language: imported.language,
                              origin: .imported(file: file)))
        } catch {
            failure = error.localizedDescription
        }
    }
}
