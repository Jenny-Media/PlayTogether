import SwiftUI

extension EnvironmentValues {
    @Entry var cardRoomRevision: Int?
}

/// Measure the actual viewport separately from the content, including on iOS 17.
struct HandScrollView<Content: View>: View {
    @Binding var sizes: HandScroll
    @ViewBuilder var content: () -> Content

    var body: some View {
        ScrollView {
            content()
                .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { sizes.content = $0 }
        }
        .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { sizes.viewport = $0 }
        .scrollBounceBehavior(.basedOnSize)
        .scrollClipDisabled(!sizes.overflows)
    }
}

/// All interaction is local until a legal release. No drag item is exported.
struct HandRack<Position: Equatable>: View {
    let position: Position
    let cards: [Int]
    let width: CGFloat
    var heightLimit: CGFloat? = nil
    let prefix: String
    let label: (Int) -> String
    @Binding var selection: [Int]
    @Binding var interaction: HandInteraction
    let canSelect: Bool
    let canSwipe: Bool
    let accepts: ([Int]) -> Bool
    /// False when the play still requires a declaration.
    let play: ([Int]) -> Bool
    var move: ((Int, Int) -> Void)? = nil
    var preview: ((Int?, CGPoint, Bool) -> Void)? = nil
    var dropFrame: CGRect = .null
    var drop: ((Int, CGPoint) -> Void)? = nil

    @Environment(\.dynamicTypeSize) private var textSize
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.scenePhase) private var phase
    @Environment(\.cardRoomRevision) private var roomRevision
    @Environment(\.cardFeedback) private var feedback
    @Environment(\.padTable) private var pad
    @State private var previous: HandRows?
    @State private var stroke: HandStroke?
    @State private var inputGeneration = 0
    @State private var signaledReady = false
    @State private var warning = 0
    @State private var departure: Departure?

    var body: some View {
        let accessible = textSize.isAccessibilitySize
        let capacity = pad?.capacity ?? HandLayout.capacity(width: width, count: cards.count, accessibility: accessible)
        let rows = HandRows(cards, capacity: capacity, previous: previous)
        let layout = HandLayout(rows: rows, available: width, heightLimit: heightLimit, accessibility: accessible, pad: pad)
        let marked = Set(interaction.draft ?? selection)
        VStack(spacing: 7) {
            ForEach(rows.rows.indices, id: \.self) { line in
                let row = rows.rows[line]
                HStack(spacing: 0) {
                    ForEach(Array(row.enumerated()), id: \.element) { index, id in
                        let last = index == row.count - 1
                        let exposed = last ? layout.width : min(layout.width, layout.step)
                        card(id, selected: marked.contains(id), layout: layout, exposed: exposed)
                            // Quick Undo and remote acknowledgement can keep the old hand alive.
                            .opacity(departure?.ids.contains(id) == true ? 0 : 1)
                            .padding(.trailing, last ? 0 : max(0, layout.step - layout.width))
                            .zIndex(moving(id) ? 1 : 0)
                    }
                }
                .padding(.top, layout.lift)
                .overlay {
                    if canSelect {
                        RowInput(generation: { inputGeneration }, horizontalOnly: !canSwipe, tap: { point in
                            if let index = layout.hit(point, row: row, selected: selection) {
                                toggle(row[index])
                            }
                        }, pan: { start, location, translation, ended in
                            track(row, rows: rows, layout: layout, start: start, location: location,
                                  translation: translation, ended: ended)
                        }, cancel: {
                            if stroke?.row == row { finish() }
                        })
                        .accessibilityHidden(true)
                    }
                }
                .allowsHitTesting(canSelect)
                .frame(width: layout.width + CGFloat(row.count - 1) * layout.step,
                       height: layout.height + layout.lift)
                .zIndex(row.contains(where: moving) ? 1 : 0)
            }
        }
        .padding(.top, 3)
        .overlay {
            if let departure, !reduceMotion, phase == .active {
                DepartingCards(snapshot: departure)
                    .id(departure.id)
                    .accessibilityHidden(true).allowsHitTesting(false)
                    .task {
                        try? await Task.sleep(for: .milliseconds(220))
                        if self.departure?.id == departure.id { self.departure = nil }
                    }
            }
        }
        .environment(\.layoutDirection, .leftToRight)
        .task(id: warning) {
            guard warning != 0 else { return }
            do { try await Task.sleep(for: .seconds(2)) } catch { return }
            if !interaction.isActive { interaction.rejected = nil }
        }
        .onChange(of: rows, initial: true) { previous = rows }
        .onChange(of: layout) { invalidate() }
        .onChange(of: rows) { invalidate() }
        .onChange(of: position) {
            departure = nil
            invalidate()
        }
        .onChange(of: roomRevision) { invalidate() }
        .onChange(of: phase) { invalidate() }
        .onChange(of: selection) { invalidate() }
        .onChange(of: canSelect) { invalidate() }
        .onChange(of: canSwipe) { invalidate() }
        .onDisappear { invalidate() }
    }

    private func toggle(_ id: Int) {
        guard canSelect, stroke == nil, phase == .active else { return }
        feedback?.send(.select)
        if selection.contains(id) { selection = selection.filter { $0 != id } }
        else { selection = selection + [id] }
    }

    private func moving(_ id: Int) -> Bool {
        stroke?.mode == .play && !interaction.targetingTable && interaction.draft?.contains(id) == true
    }

    private func card(_ id: Int, selected: Bool, layout: HandLayout, exposed: CGFloat) -> some View {
        let tracksFinger = moving(id)
        let lift = tracksFinger ? stroke?.travel(lift: layout.lift, reduceMotion: reduceMotion) : nil
        let rejected = interaction.rejected?.contains(id) == true
        let shake = rejected && !reduceMotion
        // Keep distinct VoiceOver frames even when the painted faces overlap.
        return Color.clear.frame(width: exposed, height: layout.height)
            .contentShape(Rectangle())
            .accessibilityRepresentation {
                Button { toggle(id) } label: { Text(verbatim: label(id)) }
                    .frame(width: exposed, height: layout.height)
                    .disabled(!canSelect)
                    .accessibilityIdentifier("\(prefix)-card-\(id)")
                    .accessibilityAddTraits(selected ? .isSelected : [])
                    .accessibilityActions {
                        if let move {
                            Button("向左移") { move(id, -1) }
                            Button("向右移") { move(id, 1) }
                        }
                    }
            }
            .overlay(alignment: .leading) {
                HandFace(id: id, width: layout.width, exposed: exposed,
                         selected: selected, armed: selected && interaction.ready, rejected: rejected)
                    .allowsHitTesting(false)
            }
            .offset(y: -(lift ?? (selected ? layout.lift : 0)))
            .animation(!reduceMotion && !tracksFinger ? .spring(duration: 0.23, bounce: 0.18) : nil,
                       value: tracksFinger)
            .animation(interaction.animatesLift(reduceMotion: reduceMotion) ? .spring(duration: 0.16, bounce: 0.12) : nil,
                       value: selected)
            .keyframeAnimator(initialValue: CGFloat.zero, trigger: warning) { content, x in
                content.offset(x: shake ? x : 0)
            } keyframes: { _ in
                LinearKeyframe(-4, duration: 0.05)
                LinearKeyframe(4, duration: 0.08)
                LinearKeyframe(0, duration: 0.05)
            }
    }

    private func track(_ row: [Int], rows: HandRows, layout: HandLayout, start: CGPoint?, location: CGPoint,
                       translation: CGSize, ended: Bool) {
        guard canSelect, phase == .active else { return }
        // Only the first sample may begin a stroke. A turn or layout change
        // can then cancel it without a later sample starting another one.
        if let start {
            guard stroke == nil, let index = layout.hit(start, row: row, selected: selection) else { return }
            stroke = HandStroke(row: row, index: index, original: selection, step: layout.step,
                                startX: start.x - CGFloat(index) * layout.step,
                                translation: translation, allowsPlay: canSwipe)
        }
        guard var current = stroke, current.row == row else { return }
        guard current.original == selection else { invalidate(); return }
        current.translation = translation
        stroke = current
        let targeting = canSwipe && dropFrame.contains(location)
        let draft = HandInteraction(stroke: current, targetingTable: targeting, accepts: accepts)
        if current.mode == .select && !targeting && draft.draft != (interaction.draft ?? selection) {
            feedback?.send(.sweep)
        } else if draft.ready && !signaledReady && !ended {
            signaledReady = true
            feedback?.send(.ready)
        }
        if ended {
            defer { finish(rejected: draft.rejected) }
            guard draft.rejected == nil else { return }
            if targeting, let drop {
                drop(current.source, location)
            } else if current.mode == .select {
                selection = current.selection
            } else if canSwipe, draft.ready {
                let submitted = play(current.play)
                if submitted && !reduceMotion {
                    // Bridge a pending room acknowledgement or Big Two's Undo window.
                    // A committed play hands motion over to the public pile.
                    departure = Departure(rows: rows.rows, layout: layout, ids: Set(current.play),
                                          lift: current.travel(lift: layout.lift, reduceMotion: false))
                }
            }
        } else {
            if draft != interaction { interaction = draft }
            if targeting || (current.mode == .play && current.startedOnPlay) {
                preview?(current.source, location, draft.ready)
            } else if drop != nil {
                preview?(nil, .zero, false)
            }
        }
    }

    private func invalidate() {
        // A finger may already be down even when the pan hasn't crossed 12 pt.
        inputGeneration &+= 1
        guard stroke != nil || interaction.rejected != nil else { return }
        finish()
    }

    private func finish(rejected: [Int]? = nil) {
        stroke = nil
        signaledReady = false
        var idle = HandInteraction()
        idle.rejected = rejected
        interaction = idle
        if rejected != nil {
            warning &+= 1
            feedback?.send(.rejected)
        }
        preview?(nil, .zero, false)
    }
}

/// Freeze just the geometry at release. A new deal or network response never has to wait for animation.
private struct Departure {
    let id = UUID()
    let rows: [[Int]]
    let layout: HandLayout
    let ids: Set<Int>
    let lift: CGFloat
}

private struct DepartingCards: View {
    let snapshot: Departure
    @State private var flying = false

    var body: some View {
        let layout = snapshot.layout
        GeometryReader { proxy in
            ForEach(snapshot.rows.indices, id: \.self) { line in
                let row = snapshot.rows[line]
                let y = CGFloat(line) * (layout.height + layout.lift + 7) + 3 + layout.lift - snapshot.lift
                ForEach(row.indices, id: \.self) { index in
                    if snapshot.ids.contains(row[index]) {
                        let x = (CGFloat(index) - CGFloat(row.count - 1) / 2) * layout.step
                        HandFace(id: row[index], width: layout.width,
                                 exposed: index == row.count - 1 ? layout.width : min(layout.width, layout.step),
                                 selected: true, armed: true)
                            .position(x: proxy.size.width / 2 + x, y: y + layout.height / 2)
                    }
                }
            }
        }
        .offset(y: flying ? -64 : 0).opacity(flying ? 0 : 1)
        .onAppear { withAnimation(.easeOut(duration: 0.18)) { flying = true } }
    }
}

/// Decline vertical pans before they begin when the enclosing scroll view
/// needs them. Ignoring a recognized SwiftUI drag would still block scrolling.
private struct RowInput: UIViewRepresentable {
    let generation: () -> Int
    let horizontalOnly: Bool
    let tap: (CGPoint) -> Void
    let pan: (CGPoint?, CGPoint, CGSize, Bool) -> Void
    let cancel: () -> Void

    func makeUIView(context: Context) -> InputView { InputView() }
    func updateUIView(_ view: InputView, context: Context) { view.input = self }

    final class InputView: UIView, UIGestureRecognizerDelegate {
        var input: RowInput?
        private var touchGeneration: Int?
        private var currentInput: RowInput? {
            guard let input, touchGeneration == input.generation() else { return nil }
            return input
        }
        private var start: CGPoint?
        private var origin = CGPoint.zero
        private let drag = UIPanGestureRecognizer()

        override init(frame: CGRect) {
            super.init(frame: frame)
            drag.maximumNumberOfTouches = 1
            drag.delegate = self
            drag.addTarget(self, action: #selector(dragged))
            addGestureRecognizer(drag)
            let tap = UITapGestureRecognizer(target: self, action: #selector(tapped))
            tap.require(toFail: drag)
            addGestureRecognizer(tap)
        }

        required init?(coder: NSCoder) { nil }

        func gestureRecognizer(_ gestureRecognizer: UIGestureRecognizer, shouldReceive touch: UITouch) -> Bool {
            let point = touch.location(in: self)
            if drag.state == .possible {
                touchGeneration = input?.generation()
                start = point
                origin = touch.location(in: window)
            }
            return bounds.contains(point)
        }

        override func gestureRecognizerShouldBegin(_ gestureRecognizer: UIGestureRecognizer) -> Bool {
            guard let currentInput else { return false }
            guard gestureRecognizer === drag, currentInput.horizontalOnly else { return true }
            let velocity = drag.velocity(in: self)
            return abs(velocity.x) > abs(velocity.y) * 1.2
        }

        @objc private func tapped(_ tap: UITapGestureRecognizer) {
            currentInput?.tap(tap.location(in: self))
        }

        @objc private func dragged() {
            guard let currentInput else { return }
            switch drag.state {
            case .began, .changed, .ended:
                // UIKit can omit the distance travelled before recognition, especially on iPad.
                let point = drag.location(in: window)
                let movement = CGSize(width: point.x - origin.x, height: point.y - origin.y)
                if start != nil && hypot(movement.width, movement.height) < HandStroke.minimumDistance { return }
                currentInput.pan(start, point, movement, drag.state == .ended)
                start = nil
            case .cancelled, .failed: currentInput.cancel()
            default: break
            }
        }
    }
}
