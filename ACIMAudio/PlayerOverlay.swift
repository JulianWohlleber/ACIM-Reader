import SwiftUI

/// The player: a rail you scrub, and three small controls under it.
///
/// Two things were wrong with the earlier version. The controls were filled
/// boxes sitting *on* the rail, so they covered the very surface they asked you
/// to drag, and the whole thing read as one opaque slab rather than as
/// something lying over the page. Here the rail has the full width to itself
/// and a touch zone far taller than it looks, and the controls are glass
/// capsules the size of their own marks, in a row below it.
///
/// The rail carries two positions: **filled** is how far the voice has read,
/// the **tick** is where the eye is. Dragging previews pages — the page behind
/// turns with the finger — and only lifting the finger commits.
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
    /// What stands on a page: its heading and its opening words. Shown over
    /// the rail while the finger moves, so a scrub is a look through the
    /// chapter and not a blind jump.
    let previewOf: (Int) -> (heading: String, excerpt: String)
    /// On lift: go there.
    let onPage: (Int) -> Void

    @Environment(\.colorScheme) private var scheme
    private var theme: RamsTheme { RamsTheme.current(scheme) }

    /// The page the finger is over mid-drag. Nothing commits until it lifts.
    @State private var preview: Int?

    private var dragging: Bool { preview != nil }
    private var shownIndex: Int { clamp(preview ?? pageIndex) }

    private func clamp(_ index: Int) -> Int { min(max(index, 0), max(0, pageCount - 1)) }

    /// A page is a span, and the rail shows two different things about it.
    ///
    /// *Read* is an amount — the whole of the page the voice is on has been
    /// reached, so the fill runs to the end of its span. *Position* is a
    /// place, so the tick stands in the middle of the span: on page one of ten
    /// it is not already a tenth of the way in.
    private func readShare(of index: Int) -> Double {
        Double(clamp(index) + 1) / Double(max(1, pageCount))
    }

    private func tickShare(of index: Int) -> Double {
        (Double(clamp(index)) + 0.5) / Double(max(1, pageCount))
    }

    /// The zone the finger may land in. The rail itself is a few points
    /// tall, which is nothing to hit, so the band it sits in is given the
    /// whole of the comfortable target and the marks are centred in it.
    private let railHeight = Grid.x(6)
    private let trackHeight: CGFloat = 5

    var body: some View {
        Group {
            if hidden {
                Text("Page \(shownIndex + 1) of \(pageCount)")
                    .panelLabel(theme)
                    .padding(.bottom, Grid.x(1))
            } else {
                VStack(spacing: Grid.x(0.5)) {
                    rail
                        .overlay(alignment: .bottom) {
                            if dragging { previewCard.offset(y: -railHeight) }
                        }
                    controls
                }
            }
        }
        .padding(.horizontal, Grid.margin)
        .padding(.bottom, bottomInset > 0 ? bottomInset : Grid.x(2))
    }

    // MARK: - The rail

    private var rail: some View {
        GeometryReader { geo in
            let width = geo.size.width
            let readEdge = width * CGFloat(audioPageIndex.map(readShare(of:)) ?? 0)
            let tickX = width * CGFloat(tickShare(of: shownIndex))
            let height = dragging ? trackHeight + 4 : trackHeight

            ZStack(alignment: .leading) {
                // Fills the band, so the touch area is the band and not just
                // the few points the track happens to be drawn in.
                Color.clear

                Capsule()
                    .fill(theme.inkC.opacity(scheme == .dark ? 0.16 : 0.10))
                    .frame(height: height)

                if audioPageIndex != nil {
                    Capsule()
                        .fill(LinearGradient(colors: [theme.accentC.opacity(0.75), theme.accentC],
                                             startPoint: .leading, endPoint: .trailing))
                        .frame(width: max(height, readEdge), height: height)
                        .shadow(color: theme.accentC.opacity(0.45), radius: 6, y: 0)
                }

                // The reading edge, alive while it speaks.
                if viewModel.audio.isPlaying, audioPageIndex != nil {
                    Embers(tint: theme.accentC)
                        .frame(width: Grid.x(9), height: railHeight)
                        .offset(x: readEdge - Grid.x(4.5))
                        .allowsHitTesting(false)
                }

                // Where the eye is: a position, so a line and not an amount.
                // A chapter of one page has no position to show.
                if pageCount > 1 {
                    Capsule()
                        .fill(theme.inkC)
                        .frame(width: dragging ? 4 : 3,
                               height: dragging ? Grid.x(3) : Grid.x(2.25))
                        .shadow(color: theme.paperC.opacity(0.9), radius: 2)
                        .offset(x: tickX - (dragging ? 2 : 1.5))
                }
            }
            .frame(width: width, height: railHeight)
            .animation(.interactiveSpring(response: 0.25, dampingFraction: 0.8), value: dragging)
            .animation(.interactiveSpring(response: 0.3, dampingFraction: 0.85), value: shownIndex)
            .contentShape(Rectangle())
            .gesture(scrub(width: width))
        }
        .frame(height: railHeight)
    }

    /// The page under the finger, before you commit to it.
    private var previewCard: some View {
        let page = previewOf(shownIndex)
        return VStack(alignment: .leading, spacing: Grid.x(0.75)) {
            HStack(spacing: Grid.x(1)) {
                Text("\(shownIndex + 1) / \(pageCount)")
                    .font(.ramsMedium(10))
                    .tracking(1.2)
                    .monospacedDigit()
                    .foregroundStyle(theme.accentC)
                if !page.heading.isEmpty {
                    Text(page.heading)
                        .font(.ramsMedium(10))
                        .tracking(1.2)
                        .textCase(.uppercase)
                        .foregroundStyle(theme.inkMutedC)
                        .lineLimit(1)
                }
            }
            Text(page.excerpt)
                .font(.rams(13))
                .foregroundStyle(theme.inkC)
                .lineLimit(3)
                .multilineTextAlignment(.leading)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(Grid.x(1.75))
        .glassy(stroke: theme.inkC.opacity(scheme == .dark ? 0.22 : 0.12),
                shape: RoundedRectangle(cornerRadius: Grid.x(2), style: .continuous))
        .transition(.opacity.combined(with: .scale(scale: 0.96, anchor: .bottom)))
        .animation(.interactiveSpring(response: 0.25, dampingFraction: 0.85), value: dragging)
        .allowsHitTesting(false)
    }

    // MARK: - The controls

    private var controls: some View {
        HStack(spacing: Grid.x(1)) {
            chip(onVoices) {
                Image(systemName: "waveform")
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(theme.inkC)
                    .frame(width: Grid.x(2.5), height: Grid.x(2.5))
            }
            .accessibilityLabel("Voice")

            Spacer(minLength: Grid.x(0.5))

            chip(onChapters) {
                HStack(spacing: Grid.x(0.75)) {
                    Text(viewModel.audioChapterTitle)
                        .font(.ramsMedium(12))
                        .foregroundStyle(theme.inkC)
                        .lineLimit(1)
                        .truncationMode(.tail)
                    Text("\(shownIndex + 1)/\(pageCount)")
                        .font(.ramsMedium(10))
                        .tracking(0.6)
                        .foregroundStyle(theme.inkMutedC)
                        .monospacedDigit()
                }
                .frame(height: Grid.x(2.5))
            }
            .accessibilityLabel("Chapters")

            Spacer(minLength: Grid.x(0.5))

            Button {
                if viewModel.audio.isPlaying { viewModel.pressedPause() }
                else { viewModel.pressedPlay() }
            } label: {
                transportMark
                    .frame(width: Grid.x(4.5), height: Grid.x(4.5))
                    .background(theme.accentC, in: Circle())
                    .shadow(color: theme.accentC.opacity(0.4), radius: 10, y: 3)
                    .contentShape(Circle())
            }
            .buttonStyle(PressScale())
            .accessibilityLabel(viewModel.audio.isPlaying ? "Pause" : "Play")
        }
    }

    /// A control the size of its own mark, in glass: it stays legible over the
    /// page without putting a filled box between the reader and the text.
    private func chip<Content: View>(_ action: @escaping () -> Void,
                                     @ViewBuilder content: () -> Content) -> some View {
        Button(action: action) {
            content()
                .padding(.vertical, Grid.x(1))
                .padding(.horizontal, Grid.x(1.5))
                .glassy(stroke: theme.inkC.opacity(scheme == .dark ? 0.22 : 0.14))
                .contentShape(Capsule())
        }
        .buttonStyle(PressScale())
    }

    private var transportMark: some View {
        Group {
            if viewModel.audio.isPreparing {
                ProgressView().progressViewStyle(.circular).tint(theme.paperC)
            } else {
                Image(systemName: viewModel.audio.isPlaying ? "pause.fill" : "play.fill")
                    .font(.system(size: 15, weight: .bold))
                    .foregroundStyle(theme.paperC)
            }
        }
    }

    // MARK: - Scrubbing

    private func scrub(width: CGFloat) -> some Gesture {
        DragGesture(minimumDistance: 0)
            .onChanged { value in
                guard width > 0, pageCount > 1 else { return }
                let share = min(max(value.location.x / width, 0), 1)
                let wanted = min(pageCount - 1, Int(share * CGFloat(pageCount)))
                guard wanted != preview else { return }
                preview = wanted
            }
            .onEnded { _ in
                let wanted = preview
                preview = nil
                if let wanted, wanted != pageIndex { onPage(wanted) }
            }
    }
}

/// A control that gives under the finger. Nothing else moves on this screen,
/// so the press has to be felt on the control itself.
private struct PressScale: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? 0.92 : 1)
            .animation(.interactiveSpring(response: 0.2, dampingFraction: 0.7),
                       value: configuration.isPressed)
    }
}

private extension View {
    /// Liquid Glass where the system has it, a material where it does not.
    @ViewBuilder func glassy<S: InsettableShape>(stroke: Color, shape: S) -> some View {
        if #available(iOS 26.0, *) {
            self.glassEffect(.regular.interactive(), in: shape)
                .overlay(shape.stroke(stroke, lineWidth: 0.5))
        } else {
            self.background(.thinMaterial, in: shape)
                .overlay(shape.stroke(stroke, lineWidth: 0.5))
                .shadow(color: .black.opacity(0.12), radius: 8, y: 3)
        }
    }

    @ViewBuilder func glassy(stroke: Color) -> some View {
        self.glassy(stroke: stroke, shape: Capsule())
    }
}

/// Sparks lifting off the reading edge while the voice speaks.
///
/// Drawn in one `Canvas` from a seeded, time-driven formula rather than kept
/// as particle objects: there is no state to update, nothing to allocate per
/// frame, and the figure is identical on every device.
private struct Embers: View {
    let tint: Color
    private static let count = 18

    var body: some View {
        TimelineView(.animation) { timeline in
            let t = timeline.date.timeIntervalSinceReferenceDate
            Canvas { context, size in
                // A breath of light on the edge itself, under the sparks.
                let glow = 0.18 + 0.1 * sin(t * 2.2)
                context.opacity = glow
                context.fill(Path(ellipseIn: CGRect(x: size.width / 2 - 14,
                                                    y: size.height / 2 - 8,
                                                    width: 28, height: 16)),
                             with: .color(tint))

                for i in 0..<Self.count {
                    let seed = Double(i) * 1.618
                    let speed = 0.42 + 0.3 * (seed.truncatingRemainder(dividingBy: 1))
                    let life = (t * speed + seed).truncatingRemainder(dividingBy: 1)
                    let rise = life                       // 0 at the edge, 1 at the top
                    // Sparks leave the edge, drift sideways as they lift, and
                    // thin out: the shape of heat, not of a progress bar.
                    let drift = sin(seed * 2.7 + t * 0.9) * 9 * rise
                    let x = size.width / 2 + drift + sin(seed * 5.1) * 3
                    let y = size.height * (0.62 - 0.5 * rise)
                    let r = (0.9 + 1.5 * (1 - rise)) * (0.7 + 0.6 * (seed.truncatingRemainder(dividingBy: 1)))
                    let fade = sin(life * .pi)            // in and out, never a pop
                    context.opacity = fade * 0.7
                    context.fill(
                        Path(ellipseIn: CGRect(x: x - r, y: y - r, width: r * 2, height: r * 2)),
                        with: .color(tint)
                    )
                }
            }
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
