import SwiftUI

/// The player, lying over the page.
///
/// It is one element rather than a strip with things in it: the page progress
/// *is* the background, the way the chapter index's rule is its own progress
/// bar, and everything else sits on top of that. The page number is the middle
/// of it because it is what you look for; the chapter stands above the number
/// because it is the answer to "where am I" and is needed less often than it
/// used to be shown.
///
/// Holding and dragging anywhere on it runs through the pages, so a long book
/// does not have to be swiped a page at a time.
struct PlayerOverlay: View {
    @ObservedObject var viewModel: ReaderViewModel
    let pageIndex: Int
    let pageCount: Int
    let bottomInset: CGFloat
    @Binding var hidden: Bool
    let onVoices: () -> Void
    let onPage: (Int) -> Void

    @Environment(\.colorScheme) private var scheme
    private var theme: RamsTheme { RamsTheme.current(scheme) }

    @State private var scrubbing = false

    private var fraction: Double {
        guard pageCount > 1 else { return 1 }
        return Double(min(pageIndex, pageCount - 1) + 1) / Double(pageCount)
    }

    var body: some View {
        Group {
            if hidden {
                // Reading, not listening: all that is left is where you are.
                Text("Page \(min(pageIndex, pageCount - 1) + 1) of \(pageCount)")
                    .panelLabel(theme)
                    .padding(.bottom, Grid.x(1))
                    .transition(.opacity)
            } else {
                card
                    .transition(.move(edge: .bottom).combined(with: .opacity))
            }
        }
        .padding(.horizontal, Grid.margin)
        .padding(.bottom, bottomInset > 0 ? bottomInset : Grid.x(2))
        .animation(.spring(response: 0.35, dampingFraction: 0.9), value: hidden)
    }

    private var card: some View {
        ZStack {
            GeometryReader { rail in
                ZStack(alignment: .leading) {
                    Rectangle().fill(.ultraThinMaterial)
                    // How far through the chapter you are, as the thing itself
                    // rather than a line drawn under it.
                    Rectangle()
                        .fill(theme.accentC.opacity(scrubbing ? 0.55 : 0.38))
                        .frame(width: rail.size.width * CGFloat(fraction))
                }
                .contentShape(Rectangle())
                .gesture(scrub(width: rail.size.width))
            }

            HStack(spacing: Grid.x(1)) {
                Button(action: onVoices) {
                    Text("Voice")
                        .panelLabel(theme)
                        .padding(.vertical, Grid.x(1.5))
                        .padding(.horizontal, Grid.x(1))
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)

                Spacer(minLength: 0)

                VStack(spacing: 2) {
                    Text(viewModel.audioChapterTitle)
                        .font(.ramsMedium(12))
                        .foregroundStyle(theme.inkC)
                        .lineLimit(1)
                        .minimumScaleFactor(0.7)
                    Text("Page \(min(pageIndex, pageCount - 1) + 1) of \(pageCount)")
                        .panelLabel(theme)
                }
                .allowsHitTesting(false)

                Spacer(minLength: 0)

                Button {
                    if viewModel.audio.isPlaying { viewModel.pressedPause() }
                    else { viewModel.pressedPlay() }
                } label: {
                    transportMark
                        .frame(width: Grid.x(5), height: Grid.x(5))
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(viewModel.audio.isPlaying ? "Pause" : "Play")
            }
            .padding(.horizontal, Grid.x(1))
        }
        .frame(height: Grid.x(8))
        .clipShape(RoundedRectangle(cornerRadius: Grid.x(2.5), style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: Grid.x(2.5), style: .continuous)
                .stroke(theme.hairlineC, lineWidth: 0.5)
        )
    }

    private var transportMark: some View {
        Group {
            if viewModel.audio.isPreparing {
                ProgressView().progressViewStyle(.circular).tint(theme.inkC)
            } else {
                Image(systemName: viewModel.audio.isPlaying ? "pause.fill" : "play.fill")
                    .font(.system(size: 17, weight: .regular))
                    .foregroundStyle(theme.inkC)
            }
        }
    }

    /// Holding anywhere on the player and moving runs through the pages. The
    /// page follows the finger rather than waiting for it to be lifted, so a
    /// long chapter can be crossed by feel.
    private func scrub(width: CGFloat) -> some Gesture {
        DragGesture(minimumDistance: 0)
            .onChanged { value in
                scrubbing = true
                guard width > 0, pageCount > 1 else { return }
                let share = min(max(value.location.x / width, 0), 1)
                let wanted = min(pageCount - 1, Int(share * CGFloat(pageCount)))
                if wanted != pageIndex { onPage(wanted) }
            }
            .onEnded { _ in scrubbing = false }
    }
}

extension Collection {
    /// Index without the crash, for the handful of places where a page number
    /// and a page list can be a frame apart.
    subscript(safe index: Index) -> Element? {
        indices.contains(index) ? self[index] : nil
    }
}
