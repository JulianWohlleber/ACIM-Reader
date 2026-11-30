import SwiftUI

/// The player: one glass panel that is also the progress bar, with three
/// controls lying on it.
///
/// The panel carries two positions — **filled** is how far the voice has read,
/// the **tick** is where the eye is — and dragging it runs through the
/// chapter. The controls are kept to the size of their own marks and the panel
/// is given far more room than they need, so a broad band of it stays free to
/// be grabbed: the surface the element exists for must not be the one part of
/// it you cannot reach.
///
/// Hiding it moves nothing. The place you are keeps its position and only the
/// glass, the fill and the two outer controls go, so the panel settles into
/// the page instead of dropping off it.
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
    /// the panel while the finger moves, so a scrub is a look through the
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

    /// A page is a span, and the panel shows two different things about it.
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

    /// Tall enough that the controls leave a band of it free above and below.
    private let panelHeight = Grid.x(9)
    private var shape: RoundedRectangle {
        RoundedRectangle(cornerRadius: Grid.x(2.75), style: .continuous)
    }

    var body: some View {
        GeometryReader { geo in
            ZStack {
                panel(width: geo.size.width)
                    .opacity(hidden ? 0 : 1)
                    .scaleEffect(hidden ? 0.96 : 1, anchor: .bottom)

                controls
            }
            .frame(width: geo.size.width, height: panelHeight)
            // Over the controls as well: a finger that sets out to scrub
            // should not be stopped by whichever pill it happened to start
            // on. A press that does not travel still belongs to the button.
            .highPriorityGesture(scrub(width: geo.size.width, minimum: 14),
                                 including: hidden ? .subviews : .all)
        }
        .frame(height: panelHeight)
        .overlay(alignment: .top) {
            if dragging {
                previewCard
                    .alignmentGuide(.top) { $0[.bottom] + Grid.x(1.5) }
            }
        }
        .padding(.horizontal, Grid.margin)
        // The strip runs to the physical edge, so the panel has to
        // clear the home indicator itself.
        .padding(.bottom, max(bottomInset, Grid.x(4.25)))
        .animation(.spring(response: 0.42, dampingFraction: 0.82), value: hidden)
    }

    // MARK: - The panel, which is the bar

    private func panel(width: CGFloat) -> some View {
        let readEdge = width * CGFloat(audioPageIndex.map(readShare(of:)) ?? 0)
        let tickX = width * CGFloat(tickShare(of: shownIndex))

        return ZStack(alignment: .leading) {
                // Fills the panel, so the whole of it answers to a finger.
                Color.clear

                if audioPageIndex != nil {
                    Rectangle()
                        .fill(LinearGradient(colors: [theme.accentC.opacity(0.82), theme.accentC],
                                             startPoint: .leading, endPoint: .trailing))
                        .frame(width: max(0, readEdge))
                }

                // The reading edge, alive while it speaks.
                if viewModel.audio.isPlaying, audioPageIndex != nil {
                    Embers(tint: theme.paperC)
                        .frame(width: Grid.x(9))
                        .offset(x: readEdge - Grid.x(9))
                        .allowsHitTesting(false)
                }

                // Where the eye is: a position, so a line and not an amount.
                // A chapter of one page has no position to show.
                if pageCount > 1 {
                    Rectangle()
                        .fill(tickX <= readEdge ? theme.paperC : theme.inkC)
                        .frame(width: dragging ? 4 : 2.5)
                        .offset(x: tickX - (dragging ? 2 : 1.25))
                }
            }
        .frame(width: width, height: panelHeight)
        .clipShape(shape)
        .glassy(stroke: theme.inkC.opacity(scheme == .dark ? 0.2 : 0.1), shape: shape)
        .animation(.interactiveSpring(response: 0.3, dampingFraction: 0.85), value: shownIndex)
        .animation(.interactiveSpring(response: 0.25, dampingFraction: 0.8), value: dragging)
        .contentShape(shape)
        // On the free bands a touch is enough: there is nothing else there
        // to mean, so tapping the bar goes to that page.
        .gesture(scrub(width: width, minimum: 0))
    }

    // MARK: - The controls lying on it

    private var controls: some View {
        HStack(spacing: Grid.x(1)) {
            chip(onVoices) {
                Image(systemName: "waveform")
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(theme.inkC)
                    .frame(width: Grid.x(2.5), height: Grid.x(2.5))
            }
            .accessibilityLabel("Voice")
            .opacity(hidden ? 0 : 1)
            .scaleEffect(hidden ? 0.6 : 1)

            Spacer(minLength: Grid.x(0.5))

            // Always on screen and always in the same place: hiding the player
            // must not move the page count, or the eye has to find it again
            // every time the panel comes and goes.
            place.layoutPriority(1)

            Spacer(minLength: Grid.x(0.5))

            Button {
                if viewModel.audio.isPlaying { viewModel.pressedPause() }
                else { viewModel.pressedPlay() }
            } label: {
                transportMark
                    .frame(width: Grid.x(4.5), height: Grid.x(4.5))
                    .background(theme.accentC, in: Circle())
                    .shadow(color: theme.accentC.opacity(0.35), radius: 8, y: 2)
                    .contentShape(Circle())
            }
            .buttonStyle(PressScale())
            .accessibilityLabel(viewModel.audio.isPlaying ? "Pause" : "Play")
            .opacity(hidden ? 0 : 1)
            .scaleEffect(hidden ? 0.6 : 1)
        }
        .padding(.horizontal, Grid.x(1.5))
    }

    /// Where you are: the chapter the voice is in, and the page you are
    /// looking at. A control while the panel is there, a label when it is not.
    private var place: some View {
        Button(action: onChapters) {
            placeLabel(muted: false)
                .padding(.vertical, Grid.x(1))
                .padding(.horizontal, Grid.x(1.5))
                .glassy(stroke: theme.inkC.opacity(scheme == .dark ? 0.22 : 0.14))
                .opacity(hidden ? 0 : 1)
                // The same words in the same place, without the glass.
                .overlay { if hidden { placeLabel(muted: true) } }
                .contentShape(Capsule())
        }
        .buttonStyle(PressScale())
        .disabled(hidden)
        .accessibilityLabel("Chapters")
    }

    private func placeLabel(muted: Bool) -> some View {
        HStack(spacing: Grid.x(0.75)) {
            Text(viewModel.audioChapterTitle)
                .font(.ramsMedium(12))
                .foregroundStyle(muted ? theme.inkMutedC : theme.inkC)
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

    /// A control the size of its own mark, in glass: it stays legible over the
    /// fill without putting a filled box between the reader and the text.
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

    // MARK: - Scrubbing

    private func scrub(width: CGFloat, minimum: CGFloat) -> some Gesture {
        DragGesture(minimumDistance: minimum)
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
                for i in 0..<Self.count {
                    let seed = Double(i) * 1.618
                    let speed = 0.42 + 0.3 * (seed.truncatingRemainder(dividingBy: 1))
                    let life = (t * speed + seed).truncatingRemainder(dividingBy: 1)
                    let rise = life                       // 0 at the edge, 1 at the top
                    // Sparks leave the edge, drift sideways as they lift, and
                    // thin out: the shape of heat, not of a progress bar.
                    let drift = sin(seed * 2.7 + t * 0.9) * 7 * rise
                    let x = size.width - 5 + drift * 0.5
                    let y = size.height * (0.8 - 0.65 * rise)
                    let r = (0.9 + 1.4 * (1 - rise)) * (0.7 + 0.6 * (seed.truncatingRemainder(dividingBy: 1)))
                    let fade = sin(life * .pi)            // in and out, never a pop
                    context.opacity = fade * 0.55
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
