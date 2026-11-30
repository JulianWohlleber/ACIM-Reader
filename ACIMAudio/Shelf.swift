import Foundation

/// One book the reader can open.
///
/// The id is also the storage key: reading position, progress and the parsed
/// cache all hang off it, which is what keeps two books from overwriting each
/// other's place.
struct BookRef: Identifiable, Hashable, Codable {

    enum Origin: Hashable, Codable {
        /// A corpus built at development time and shipped in the app.
        case bundled(resource: String)
        /// An EPUB the reader added, parsed into a corpus beside the app.
        case imported(file: String)
    }

    let id: String
    let title: String
    let author: String
    /// Decides which voice speaks it. espeak takes the same codes.
    let language: String
    let origin: Origin

    var isImported: Bool {
        if case .imported = origin { return true }
        return false
    }
}

/// What is on the shelf, and which book is open.
///
/// The shipped books are a constant; imported ones are discovered from disk, so
/// the shelf survives a reinstall of the app's state but not of the app itself.
@MainActor
final class Shelf: ObservableObject {

    @Published private(set) var books: [BookRef] = []
    /// The book the reader was last in. The app opens on it.
    @Published private(set) var openBookID: String

    private static let openKey = "shelf.openBook"
    private static let importIndex = "imported.json"

    static let shipped: [BookRef] = [
        BookRef(id: "acim",
                title: "A Course in Miracles",
                author: "Foundation for Inner Peace, 1975",
                language: "en-us",
                origin: .bundled(resource: "acim")),
        BookRef(id: "faust",
                title: "Faust. Der Tragödie erster Teil",
                author: "Johann Wolfgang von Goethe, 1808",
                language: "de",
                origin: .bundled(resource: "faust")),
    ]

    init() {
        openBookID = UserDefaults.standard.string(forKey: Self.openKey) ?? Self.shipped[0].id
        reload()
        if !books.contains(where: { $0.id == openBookID }) {
            openBookID = books.first?.id ?? Self.shipped[0].id
        }
    }

    var openBook: BookRef {
        books.first { $0.id == openBookID } ?? Self.shipped[0]
    }

    func open(_ book: BookRef) {
        guard openBookID != book.id else { return }
        openBookID = book.id
        UserDefaults.standard.set(book.id, forKey: Self.openKey)
    }

    // MARK: - Imported books

    nonisolated static var supportDirectory: URL {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        let dir = base.appendingPathComponent("Books", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir
    }

    private var indexURL: URL { Self.supportDirectory.appendingPathComponent(Self.importIndex) }

    func reload() {
        var imported: [BookRef] = []
        if let data = try? Data(contentsOf: indexURL),
           let decoded = try? JSONDecoder().decode([BookRef].self, from: data) {
            imported = decoded
        }
        books = Self.shipped + imported
    }

    /// Put an imported book on the shelf. The corpus itself is already written.
    func add(_ book: BookRef) {
        var imported = books.filter(\.isImported)
        imported.removeAll { $0.id == book.id }
        imported.append(book)
        if let data = try? JSONEncoder().encode(imported) {
            try? data.write(to: indexURL, options: .atomic)
        }
        books = Self.shipped + imported
        open(book)
    }

    func remove(_ book: BookRef) {
        guard book.isImported else { return }          // the shipped two stay
        var imported = books.filter(\.isImported)
        imported.removeAll { $0.id == book.id }
        if let data = try? JSONEncoder().encode(imported) {
            try? data.write(to: indexURL, options: .atomic)
        }
        if case .imported(let file) = book.origin {
            try? FileManager.default.removeItem(at: Self.supportDirectory.appendingPathComponent(file))
        }
        try? FileManager.default.removeItem(at: BookStore.cacheURL(for: book.id))
        UserDefaults.standard.removeObject(forKey: "position.\(book.id)")
        UserDefaults.standard.removeObject(forKey: "progress.\(book.id).v1")
        books = Self.shipped + imported
        if openBookID == book.id { openBookID = Self.shipped[0].id }
    }
}
