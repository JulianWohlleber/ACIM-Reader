import SwiftUI

/// The player, and the only thing on screen you press.
///
/// There is no header any more: everything the reader does lives here, within
/// reach of a thumb, and the page gets the rest of the glass. So the three
/// things you can do are three visible places — the voice, the chapter, the
/// transport — rather than words that happen to be tappable.
///
/// The bar behind them carries two different positions, which are not the same
/// thing and used to be conflated. **Filled** is how far the voice has read.
/// The **line** is where the eye is. They coincide while you listen and part
/// company the moment you turn a page ahead.
struct PlayerOverlay: View {
    @ObservedObject var viewModel: ReaderViewModel
    let pageIndex: Int
    let pageCount: Int
    /// Where the voice is in this chapter, or nil when it is reading another.
    let audioPageIndex: Int?
    let bottomInset: CGFloat
    @Binding var hidden: Bool
    let onVoices: () -> Void
    let onChapters: () -> Void
    let onPage: (Int) -> Void

    @Environment(\.colorScheme) private var scheme
    private var theme: RamsTheme { RamsTheme.current(scheme) }

    /// The page the finger is over mid-drag. Nothing turns until it lifts:
    /// running past six pages should not mean rendering six of them.
    @State private var preview: Int?

    private var shownIndex: Int { min(max(preview ?? pageIndex, 0), max(0, pageCount - 1)) }

    private func share(of index: Int) -> Double {
        guard pageCount > 1 else { return 1 }
        return Double(min(max(index, 0), pageCount - 1) + 1) / Double(pageCount)
    }

    var body: some View {
        Group {
            if hidden {
                Text("Page \(shownIndex + 1) of \(pageCount)")
                    .panelLabel(theme)
                    .padding(.bottom, Grid.x(1))
            } else {
                card
            }
        }
        .padding(.horizontal, Grid.margin)
        .padding(.bottom, bottomInset > 0 ? bottomInset : Grid.x(2))
    }

    private var card: some View {
        ZStack {
            GeometryReader { rail in
                ZStack(alignment: .leading) {
                    Rectangle().fill(.ultraThinMaterial)

                    if let audioPageIndex {
                        Rectangle()
                            .fill(theme.accentC.opacity(0.32))
                            .frame(width: rail.size.width * CGFloat(share(of: audioPageIndex)))
                    }

                    // Where the eye is. A line, because it is a position and
                    // not an amount.
                    Rectangle()
                        .fill(theme.inkC.opacity(preview == nil ? 0.45 : 0.9))
                        .frame(width: 2)
                        .offset(x: rail.size.width * CGFloat(share(of: shownIndex)) - 1)
                }
                .contentShape(Rectangle())
                .gesture(scrub(width: rail.size.width))
            }

            HStack(spacing: Grid.x(0.75)) {
                key(onVoices) {
                    Text("Voice").panelLabel(theme)
                }

                key(onChapters) {
                    VStack(spacing: 1) {
                        Text(viewModel.audioChapterTitle)
                            .font(.ramsMedium(15))
                            .foregroundStyle(theme.inkC)
                            .lineLimit(1)
                            .minimumScaleFactor(0.7)
                        Text("Page \(shownIndex + 1) of \(pageCount)")
                            .panelLabel(theme)
                    }
                    .frame(maxWidth: .infinity)
                }

                key({
                    if viewModel.audio.isPlaying { viewModel.pressedPause() }
                    else { viewModel.pressedPlay() }
                }) {
                    transportMark.frame(width: Grid.x(3.5))
                }
                .accessibilityLabel(viewModel.audio.isPlaying ? "Pause" : "Play")
            }
            .padding(Grid.x(0.75))
        }
        .frame(height: Grid.x(9))
        .clipShape(RoundedRectangle(cornerRadius: Grid.x(2.75), style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: Grid.x(2.75), style: .continuous)
                .stroke(theme.hairlineC, lineWidth: 0.5)
        )
    }

    /// A key on the panel: its own field, so it reads as something to press
    /// rather than as a word that happens to respond.
    private func key<Content: View>(_ action: @escaping () -> Void,
                                    @ViewBuilder content: () -> Content) -> some View {
        Button(action: action) {
            content()
                .padding(.vertical, Grid.x(1.25))
                .padding(.horizontal, Grid.x(1.25))
                .frame(maxHeight: .infinity)
                .background(
                    RoundedRectangle(cornerRadius: Grid.x(2), style: .continuous)
                        .fill(theme.paperC.opacity(0.65))
                )
                .overlay(
                    RoundedRectangle(cornerRadius: Grid.x(2), style: .continuous)
                        .stroke(theme.hairlineC, lineWidth: 0.5)
                )
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    private var transportMark: some View {
        Group {
            if viewModel.audio.isPreparing {
                ProgressView().progressViewStyle(.circular).tint(theme.inkC)
            } else {
                Image(systemName: viewModel.audio.isPlaying ? "pause.fill" : "play.fill")
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundStyle(theme.inkC)
            }
        }
    }

    /// Hold and run along the bar to look through the chapter. The number and
    /// the line follow the finger; the page itself waits until it lifts.
    private func scrub(width: CGFloat) -> some Gesture {
        DragGesture(minimumDistance: 0)
            .onChanged { value in
                guard width > 0, pageCount > 1 else { return }
                let share = min(max(value.location.x / width, 0), 1)
                preview = min(pageCount - 1, Int(share * CGFloat(pageCount)))
            }
            .onEnded { _ in
                if let wanted = preview, wanted != pageIndex { onPage(wanted) }
                preview = nil
            }
    }
}

extension Collection {
    /// Index without the crash, for the handful of places where a page number
    /// and a page list can be a frame apart.
    subscript(safe index: Index) -> Element? {
        indices.contains(index) ? self[index] : nil
    }
}
