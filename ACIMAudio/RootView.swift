import SwiftUI

/// What the app shows: the book that was open, while it loads, or why it could
/// not be loaded.
///
/// The shelf decides which book; this only reacts to it. Opening a different
/// book is therefore one assignment, not a navigation.
struct RootView: View {
    @StateObject private var shelf = Shelf()
    @StateObject private var store = BookStore()

    @Environment(\.colorScheme) private var scheme
    private var theme: RamsTheme { RamsTheme.current(scheme) }

    var body: some View {
        Group {
            switch store.state {
            case .ready(let book):
                ReaderScreen(book: book, ref: shelf.openBook, shelf: shelf)
                    .id(shelf.openBookID)      // a different book is a different reader
            case .loading:
                WaitingView(title: shelf.openBook.title)
            case .failed(let message):
                FailureView(message: message)
            }
        }
        .background(theme.paperC.ignoresSafeArea())
        .onAppear { store.load(shelf.openBook) }
        .onChange(of: shelf.openBookID) { _, _ in store.load(shelf.openBook) }
    }
}

private struct WaitingView: View {
    let title: String
    @Environment(\.colorScheme) private var scheme
    private var theme: RamsTheme { RamsTheme.current(scheme) }

    var body: some View {
        VStack(alignment: .leading, spacing: Grid.x(1)) {
            Spacer()
            Text("Opening").panelLabel(theme)
            Text(title)
                .font(.ramsMedium(22))
                .foregroundStyle(theme.inkC)
            Rectangle()
                .fill(theme.accentC)
                .frame(width: Grid.x(5), height: 2)
                .padding(.top, Grid.x(2))
            Spacer()
        }
        .padding(.horizontal, Grid.margin)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(theme.paperC.ignoresSafeArea())
    }
}

private struct FailureView: View {
    let message: String
    @Environment(\.colorScheme) private var scheme
    private var theme: RamsTheme { RamsTheme.current(scheme) }

    var body: some View {
        VStack(alignment: .leading, spacing: Grid.x(1)) {
            Spacer()
            Text("Cannot open").panelLabel(theme)
            Text(message)
                .font(.rams(17))
                .foregroundStyle(theme.inkC)
            Spacer()
        }
        .padding(.horizontal, Grid.margin)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(theme.paperC.ignoresSafeArea())
    }
}
