/// The game supplies legality at every input event. Cancel on a turn, board,
/// or orientation change, or when waiting for the host to acknowledge a move.
public struct BoardSelection<Point: Equatable & Sendable>: Equatable, Sendable {
    public private(set) var preview: Point?
    private var dragging = false

    public init() {}

    /// Tap once to preview, then tap the same legal position again to commit.
    public mutating func tap(_ point: Point, allowed: Bool) -> Point? {
        let confirmed = allowed && !dragging && point == preview
        cancel()
        if confirmed { return point }
        if allowed { preview = point }
        return nil
    }

    public mutating func drag(over point: Point?, allowed: Bool) {
        dragging = true
        preview = allowed ? point : nil
    }

    /// Never place at an unpreviewed location or commit a canceled drag.
    public mutating func endDrag(at point: Point?, allowed: Bool) -> Point? {
        defer { cancel() }
        guard dragging, allowed, point == preview else { return nil }
        return point
    }

    public mutating func cancel() {
        preview = nil
        dragging = false
    }
}

#if canImport(SwiftUI)
import SwiftUI
#if os(visionOS)
/// Convert a drag parallel to the window into the local plane of a tilted
/// board. A SwiftUI drag already reports local XY, but omitting the change
/// in local Z shortens movement along the slope by a factor of cos²(pitch).
/// A finger traveling on the surface has zero local Z change.
public struct BoardDragPlane: Sendable {
    private let slope: CGVector

    public init(pitch: Double = 0, bearing: Double = 0) {
        let gradient = tan(pitch * .pi / 180)
        let angle = bearing * .pi / 180
        slope = CGVector(dx: sin(angle) * gradient, dy: cos(angle) * gradient)
    }

    public func project(_ point: CGPoint, depthChange: Double) -> CGPoint {
        CGPoint(x: point.x - depthChange * slope.dx, y: point.y - depthChange * slope.dy)
    }

    public struct Sample {
        public let location: CGPoint
    }

    public func sample(_ drag: DragGesture.Value) -> Sample {
        Sample(location: project(drag.location, depthChange: drag.translation3D.z))
    }
}

public extension EnvironmentValues {
    @Entry var boardDragPlane = BoardDragPlane()
}
#endif

/// Coordinates are local to the fitted grid, independent of seat and scroll offset.
public struct BoardDrag: Equatable {
    public let source: BoardPoint
    public let location: CGPoint
    public let target: BoardPoint?

    /// Keep the moving piece visible above a fingertip. At the top edge
    /// draw it below the finger instead, without shifting the actual drop.
    public func liftedLocation(in grid: BoardGrid) -> CGPoint {
        let radius = grid.step / 2
        let x = min(max(location.x, grid.frame.minX + radius), grid.frame.maxX - radius)
        let lift = max(36, grid.step)
        let y = location.y - lift < grid.frame.minY + radius ? location.y + lift : location.y - lift
        return CGPoint(x: x, y: min(max(y, grid.frame.minY + radius), grid.frame.maxY - radius))
    }
}

public extension View {
    /// Attach before positioning a cell. Leave non-sources alone so users can
    /// scroll the table from empty squares or a read-only board.
    @ViewBuilder func boardDragSource(_ source: BoardPoint, grid: BoardGrid, enabled: Bool,
                                      drag: Binding<BoardDrag?>, drop: @escaping (BoardPoint) -> Void) -> some View {
        if enabled {
            modifier(DragSource(source: source, grid: grid, drag: drag, drop: drop))
        } else {
            self
        }
    }
}

private struct DragSource: ViewModifier {
    let source: BoardPoint
    let grid: BoardGrid
    @Binding var drag: BoardDrag?
    let drop: (BoardPoint) -> Void
    @State private var started = false
    @GestureState private var moving = false
    #if os(visionOS)
    @Environment(\.boardDragPlane) private var plane
    #endif

    func body(content: Content) -> some View {
        // A drag wins over the button's tap, even when the finger returns to
        // its starting square. Short taps and VoiceOver still use the button.
        content.highPriorityGesture(
            DragGesture(minimumDistance: 5)
                .updating($moving) { _, moving, _ in moving = true }
                .onChanged { value in
                    if !started {
                        started = true
                        guard drag == nil else { return }
                    } else {
                        // Once the parent invalidates a drag (rotation, turn
                        // change or disconnect), further samples cannot revive it.
                        guard drag?.source == source else { return }
                    }
                    drag = sample(value)
                }
                .onEnded { value in
                    guard started, drag?.source == source else { return }
                    started = false
                    drag = nil
                    if let point = sample(value).target { drop(point) }
                }
        )
        .onChange(of: moving) {
            // A system cancellation does not send onEnded.
            if !moving && started {
                started = false
                if drag?.source == source { drag = nil }
            }
        }
    }

    private func sample(_ value: DragGesture.Value) -> BoardDrag {
        let area = grid.hitTarget(source)
        #if os(visionOS)
        let point = plane.sample(value).location
        let location = CGPoint(x: area.minX + point.x, y: area.minY + point.y)
        #else
        let location = CGPoint(x: area.minX + value.location.x, y: area.minY + value.location.y)
        #endif
        return BoardDrag(source: source, location: location, target: grid.hitTest(location))
    }
}
#endif
