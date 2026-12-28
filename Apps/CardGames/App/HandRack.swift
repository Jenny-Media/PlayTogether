import SwiftUI

/// All interaction is local until a legal release. In particular, sweeping
/// through a hand never changes the submitted move or exports a drag item.
struct HandRack<Position: Equatable>: View {
    let position: Position
    let cards: [Int]
    let width: CGFloat
    var heightLimit: CGFloat? = nil
    let prefix: String
    let label: (Int) -> String
    @Binding var selection: [Int]
    let canSelect: Bool
    let canSwipe: Bool
    let accepts: ([Int]) -> Bool
    let play: ([Int]) -> Void
    var move: ((Int, Int) -> Void)? = nil
    var preview: ((Int?, CGPoint, Bool) -> Void)? = nil
    var dropFrame: CGRect = .null
    var drop: ((Int, CGPoint) -> Void)? = nil

    @Environment(\.dynamicTypeSize) private var textSize
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.scenePhase) private var phase
    @State private var previous: HandRows?
    @State private var stroke: HandStroke?
    @State private var interrupted = false
    @GestureState private var touching = false

    private var visibleSelection: [Int] {
        guard let stroke else { return selection }
        return stroke.mode == .play && selection.isEmpty ? stroke.play : stroke.selection
    }

    private var armed: Bool {
        guard let stroke, stroke.reachedRelease, canSwipe, phase == .active else { return false }
        return accepts(stroke.play)
    }

    var body: some View {
        let accessible = textSize.isAccessibilitySize
        let capacity = HandLayout.capacity(width: width, count: cards.count, accessibility: accessible)
        let rows = HandRows(cards, capacity: capacity, previous: previous)
        let layout = HandLayout(rows: rows, available: width, heightLimit: heightLimit, accessibility: accessible)
        let marked = Set(visibleSelection)
        let ready = armed
        VStack(spacing: layout.lift + 7) {
            ForEach(rows.rows.indices, id: \.self) { line in
                let row = rows.rows[line]
                HStack(spacing: 0) {
                    ForEach(Array(row.enumerated()), id: \.element) { index, id in
                        let last = index == row.count - 1
                        let exposed = last ? layout.width : min(layout.width, layout.step)
                        let selected = marked.contains(id)
                        GeometryReader { slot in
                            card(id, selected: selected, layout: layout, exposed: exposed, armed: selected && ready)
                                .highPriorityGesture(gesture(row, index: index, step: layout.step,
                                                             origin: slot.frame(in: .global).minX),
                                                     including: canSelect ? .all : .subviews)
                        }
                        .frame(width: exposed, height: layout.height)
                        .padding(.trailing, last ? 0 : max(0, layout.step - layout.width))
                    }
                }
            }
        }
        .padding(.top, layout.lift + 3)
        .environment(\.layoutDirection, .leftToRight)
        .sensoryFeedback(.impact(weight: .light), trigger: ready) { _, new in new }
        .onChange(of: rows, initial: true) { previous = rows }
        .onChange(of: layout) { invalidate() }
        .onChange(of: cards) { invalidate() }
        .onChange(of: position) { invalidate() }
        .onChange(of: phase) { invalidate() }
        .onChange(of: selection) { invalidate() }
        .onChange(of: canSelect) { invalidate() }
        .onChange(of: canSwipe) { invalidate() }
        .onChange(of: touching) { if !touching { finish() } }
        .onDisappear { finish() }
    }

    private func card(_ id: Int, selected: Bool, layout: HandLayout, exposed: CGFloat, armed: Bool) -> some View {
        Button {
            guard canSelect, stroke == nil, !interrupted, phase == .active else { return }
            if selection.contains(id) { selection = selection.filter { $0 != id } }
            else { selection = selection + [id] }
        } label: {
            // Only the visible strip is tappable. The rest paints behind the next
            // card without covering its hit target or VoiceOver frame.
            Color.clear.frame(width: exposed, height: layout.height)
                .overlay(alignment: .leading) {
                    HandFace(id: id, width: layout.width, exposed: exposed, selected: selected, armed: armed)
                        .allowsHitTesting(false)
                }
                .contentShape(Rectangle())
        }
        .buttonStyle(RackButtonStyle())
        .disabled(!canSelect)
        .offset(y: selected ? -layout.lift : 0)
        .animation(reduceMotion ? nil : .easeOut(duration: 0.13), value: selected)
        .accessibilityLabel(Text(verbatim: label(id)))
        .accessibilityIdentifier("\(prefix)-card-\(id)")
        .accessibilityAddTraits(selected ? .isSelected : [])
        .accessibilityActions {
            if let move {
                Button("向左移") { move(id, -1) }
                Button("向右移") { move(id, 1) }
            }
        }
    }

    private func gesture(_ row: [Int], index: Int, step: CGFloat, origin: CGFloat) -> some Gesture {
        DragGesture(minimumDistance: HandStroke.minimumDistance, coordinateSpace: .global)
            .updating($touching) { _, tracking, _ in tracking = true }
            .onChanged { value in
                guard !interrupted, canSelect, phase == .active else { return }
                if let stroke, stroke.source != row[index] { invalidate(); return }
                var current = stroke ?? HandStroke(row: row, index: index, original: selection, step: step,
                                                   startX: value.startLocation.x - origin,
                                                   translation: value.translation, allowsPlay: canSwipe)
                current.translation = value.translation
                stroke = current
                if current.mode == .play || (canSwipe && dropFrame.contains(value.location)) {
                    preview?(current.source, value.location, armed)
                } else if drop != nil {
                    preview?(nil, .zero, false)
                }
            }
            .onEnded { value in
                defer { finish() }
                guard !interrupted, canSelect, phase == .active, var current = stroke,
                      current.source == row[index], current.original == selection else { return }
                current.translation = value.translation
                // A direct Big Two drop may be diagonal on iPad or horizontal
                // in book mode. Only an actual drop inside the table overrides selection.
                if canSwipe, let drop, dropFrame.contains(value.location) {
                    drop(current.source, value.location)
                } else if current.mode == .select {
                    selection = current.selection
                } else if current.reachedRelease, canSwipe, accepts(current.play) {
                    play(current.play)
                }
            }
    }

    private func invalidate() {
        guard stroke != nil else { return }
        interrupted = true
        stroke = nil
        preview?(nil, .zero, false)
    }

    private func finish() {
        stroke = nil
        interrupted = false
        preview?(nil, .zero, false)
    }
}

private struct RackButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label.opacity(configuration.isPressed ? 0.90 : 1)
    }
}
