import BoardKit
import StarCore
import SwiftUI

extension StarPoint {
    private static let leftEdge = Dictionary(grouping: StarPoint.all, by: \.r).mapValues { $0[0].q }

    func coordinate(orientation: Int) -> BoardCoordinate {
        let local = rotated(by: orientation)
        return BoardCoordinate(row: local.r + 9, column: local.q - (Self.leftEdge[local.r] ?? 0) + 1)
    }
}

/// An adjacent step ends the turn. Jumps leave the rest of the board
/// unchanged, so the first legal path to each hole is a shortest route.
struct StarRoutes {
    private(set) var moves: [StarPoint: StarMove] = [:]

    init(from origin: StarPoint?, in game: StarGame) {
        guard let origin, let turn = game.turn, game.piece(at: origin) == turn else { return }
        var queue = [[origin]]
        var index = 0
        while index < queue.count {
            let path = queue[index]
            index += 1
            for next in game.legalDestinations(after: path) where moves[next] == nil {
                let route = path + [next]
                moves[next] = StarMove(path: route)
                queue.append(route)
            }
        }
    }
}

struct StarBoardView: View {
    let game: StarGame
    let orientation: Int
    let allowsInput: Bool
    @Binding var selection: StarSelection
    var queuedMove: StarMove? = nil
    var showsCampNumbers = true
    var play: (StarMove) -> Void = { _ in }
    @GestureState private var contact: CGPoint?
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.scenePhase) private var phase
    @Namespace private var boardSpace
    #if os(visionOS)
    @Environment(\.freeBoardOverlay) private var freeBoardOverlay
    @Environment(\.boardDragPlane) private var dragPlane
    #endif
    @GestureState private var drag: Drag? = nil

    private struct Drag {
        let origin: StarPoint
        let routes: StarRoutes
        var location: CGPoint
    }

    var body: some View {
        GeometryReader { geometry in
            let grid = StarBoard(size: geometry.size, clockwiseSteps: orientation)
            let origin = allowsInput ? drag?.origin ?? selection.path.first : nil
            let routes = allowsInput ? drag?.routes ?? StarRoutes(from: origin, in: game) : StarRoutes(from: nil, in: game)
            let hole = drag.flatMap { grid.hitTest($0.location) }
            let hovered = hole.flatMap { routes.moves[$0] }
            let preview = hovered?.path ?? queuedMove?.path ?? origin.map { [$0] } ?? []
            let last = preview.isEmpty ? game.lastMove?.path ?? [] : []
            let focus = drag == nil ? contact : LoupeLayout.dragFocus(
                drag?.location, snapped: hole.map(grid.center), in: geometry.size)
            BoardWithLoupe(focus: focus, cell: CGSize(width: grid.step, height: grid.step),
                           valid: drag == nil || hole == origin || hovered != nil) { layer in
                ZStack {
                    StarSurface(grid: grid, orientation: orientation, game: game, showsCampNumbers: showsCampNumbers)
                    #if os(visionOS)
                        .opacity(freeBoardOverlay ? 0 : 1)
                    #endif
                        .accessibilityHidden(true)
                        .allowsHitTesting(false)
                    #if os(visionOS)
                    if layer != .lens {
                        YashiRelief(pieces: YashiPositions.star(game, grid: grid, path: preview), outline: .star)
                        YashiMarbleMarks(game: game, grid: grid, origin: preview.first)
                    }
                    #endif
                    trace(grid, points: preview.isEmpty ? last : preview, previous: preview.isEmpty)
                        .accessibilityHidden(true)
                        .allowsHitTesting(false)
                    ForEach(StarPoint.all, id: \.self) { point in
                        let move = routes.moves[point]
                        let cell = StarCell(point: point, owner: game.piece(at: point),
                                            active: allowsInput ? game.turn : nil,
                                            steps: move.map { $0.path.count - 1 }, path: preview, last: last)
                        cell.artwork(step: grid.step, layer: layer)
                            .opacity(drag?.origin == point ? 0.35 : 1)
                            .animation(reduceMotion || drag != nil ? nil : .easeOut(duration: 0.12), value: preview)
                            .position(grid.center(point))
                            .accessibilityHidden(true)
                            .allowsHitTesting(false)
                        if layer != .lens && cell.visible { button(for: cell, move: move, grid: grid) }
                    }
                    if drag == nil, let target = queuedMove?.path.last, let seat = game.turn {
                        StarMark.forSeat(seat).marble(grid.step * 0.77)
                            .opacity(0.78)
                            .position(grid.center(target))
                            .allowsHitTesting(false).accessibilityHidden(true)
                    }
                    if layer == .normal, let drag, let seat = game.turn, allowsInput {
                        StarMark.forSeat(seat).marble(grid.step * 0.94)
                            .position(x: drag.location.x, y: drag.location.y - grid.step)
                            .allowsHitTesting(false)
                            .accessibilityHidden(true)
                    }
                }
            }
            .coordinateSpace(name: boardSpace)
            .id(orientation).id(geometry.size.width).id(geometry.size.height)
            .onChange(of: geometry.size) {
                if queuedMove == nil { selection.cancel() }
            }
        }
        .aspectRatio(13 / (8 * CGFloat(3).squareRoot() + 1), contentMode: .fit)
        .environment(\.layoutDirection, .leftToRight)
        .onChange(of: game) { selection.cancel() }
        .onChange(of: allowsInput) { selection.cancel() }
        .onChange(of: orientation) { selection.cancel() }
        .onChange(of: phase) { selection.cancel() }
        .sensoryFeedback(.selection, trigger: selection.path) { _, path in !path.isEmpty }
    }

    @ViewBuilder private func button(for cell: StarCell, move: StarMove?, grid: StarBoard) -> some View {
        let point = cell.point
        let button = Button {
            guard allowsInput, cell.enabled, drag == nil else { return }
            if let move { submit(move) } else { selection.tap(point, in: game) }
        } label: {
            Color.clear.frame(width: grid.step, height: grid.step).contentShape(Circle())
        }
        #if os(visionOS)
        .buttonStyle(YashiPointStyle(circular: true, destination: move == nil ? .none : .move))
        .offset(z: freeBoardOverlay && cell.owner != nil
                ? grid.step * YashiPiece.marbleHitHeight : 0)
        #else
        .buttonStyle(.plain)
        #endif
        .disabled(!cell.enabled)
        .accessibilityIdentifier("star-point-\(point.q)-\(point.r)")
        .accessibilityLabel(cell.label(orientation: orientation))
        .accessibilityValue(cell.value)
        .accessibilityHint(cell.hint)
        .accessibilityAddTraits(cell.selected ? .isSelected : [])
        if cell.enabled, let origin = cell.owner != nil ? point : move?.path.first {
            button.highPriorityGesture(dragPiece(origin, grid: grid))
                .boardContact(at: grid.center(point), enabled: cell.enabled, contact: $contact)
                .position(grid.center(point))
        } else {
            button.boardContact(at: grid.center(point), enabled: cell.enabled, contact: $contact)
                .position(grid.center(point))
        }
    }

    private func dragPiece(_ point: StarPoint, grid: StarBoard) -> some Gesture {
        DragGesture(minimumDistance: 6, coordinateSpace: .named(boardSpace))
            #if os(visionOS)
            .map { [dragPlane] in dragPlane.sample($0) }
            #endif
            .updating($drag) { value, state, _ in
                if state == nil {
                    state = Drag(origin: point, routes: StarRoutes(from: point, in: game), location: value.location)
                }
                state?.location = value.location
            }
            .onEnded { value in
                guard let target = grid.hitTest(value.location),
                      let move = StarRoutes(from: point, in: game).moves[target] else { return }
                submit(move)
            }
    }

    private func submit(_ move: StarMove) {
        guard allowsInput, phase == .active, game.isLegal(move) else { return }
        selection.cancel()
        play(move)
    }

    /// The path is drawn under occupied holes so pieces jumped over remain legible.
    @ViewBuilder private func trace(_ grid: StarBoard, points: [StarPoint], previous: Bool) -> some View {
        if let start = points.first, points.count > 1 {
            let route = Path { path in
                path.move(to: grid.center(start))
                for point in points.dropFirst() { path.addLine(to: grid.center(point)) }
            }
            let step = grid.step
            if previous {
                route.stroke(StarInk.previous, style: StrokeStyle(lineWidth: step * 0.07, lineCap: .round,
                                                                 dash: [step * 0.10, step * 0.12]))
            } else {
                route.stroke(.white, style: StrokeStyle(lineWidth: step * 0.22, lineCap: .round, lineJoin: .round))
                route.stroke(StarInk.focus, style: StrokeStyle(lineWidth: step * 0.13, lineCap: .round, lineJoin: .round))
            }
        }
    }
}

struct StarRouteControls: View {
    let game: StarGame
    let allowsInput: Bool
    @Binding var selection: StarSelection

    private var instruction: Text {
        guard let origin = selection.path.first else { return Text("轻点棋子再点落点，或直接拖动。") }
        let moves = StarRoutes(from: origin, in: game).moves
        if moves.isEmpty { return Text("这枚棋子暂时不能移动。") }
        if moves.values.contains(where: { $0.path.count > 2 }) { return Text("轻点落点，可直接连跳。") }
        return Text("轻点标记的落点。")
    }

    var body: some View {
        if let seat = game.turn, allowsInput {
            VStack(spacing: 10) {
                HStack(spacing: 7) {
                    StarSeatBadge(seat: seat)
                    Text("目标为 \(game.targetCamp(for: seat) + 1) 号营地")
                        .font(.subheadline.bold())
                }
                .accessibilityElement(children: .combine)
                instruction.font(.callout)
                    #if os(visionOS)
                    .foregroundStyle(.white.opacity(0.91))
                    #else
                    .foregroundStyle(.secondary)
                    #endif
                    .multilineTextAlignment(.center)
                    .accessibilityIdentifier("star-instruction")
            }
        }
    }
}

private enum StarInk {
    static let focus = Color(red: 0.02, green: 0.32, blue: 0.26)
    static let previous = Color(red: 0.18, green: 0.15, blue: 0.43)
}

struct StarMark {
    let seat: Int
    let color: Color
    let icon: String
    let label: LocalizedStringKey

    static func forSeat(_ seat: Int) -> Self {
        switch seat {
        case 0: .init(seat: seat, color: Color(red: 0.73, green: 0.08, blue: 0.15), icon: "diamond.fill", label: "红色菱形")
        case 1: .init(seat: seat, color: Color(red: 0.04, green: 0.30, blue: 0.76), icon: "star.fill", label: "蓝色星形")
        case 2: .init(seat: seat, color: Color(red: 0.02, green: 0.43, blue: 0.26), icon: "triangle.fill", label: "绿色三角形")
        case 3: .init(seat: seat, color: Color(red: 0.68, green: 0.29, blue: 0.02), icon: "heart.fill", label: "橙色心形")
        case 4: .init(seat: seat, color: Color(red: 0.50, green: 0.18, blue: 0.70), icon: "moon.fill", label: "紫色月牙")
        default: .init(seat: seat, color: Color(red: 0.00, green: 0.39, blue: 0.50), icon: "square.fill", label: "青色方形")
        }
    }

    func symbol(_ diameter: CGFloat) -> some View {
        Image(systemName: icon).resizable().scaledToFit()
            .foregroundStyle(.white)
            .shadow(color: .black.opacity(0.44), radius: max(0.6, diameter * 0.055))
            .frame(width: diameter * 0.53, height: diameter * 0.53)
    }

    func marble(_ diameter: CGFloat) -> some View {
        Image("AtelierMarble\(seat)").resizable().interpolation(.high)
            .overlay { symbol(diameter) }
            .frame(width: diameter, height: diameter)
            .shadow(color: .black.opacity(0.36), radius: diameter * 0.07, x: diameter * 0.02, y: diameter * 0.08)
    }
}

struct StarSeatBadge: View {
    let seat: Int
    @ScaledMetric(relativeTo: .body) private var size: CGFloat = 22

    var body: some View {
        let mark = StarMark.forSeat(seat)
        mark.marble(size)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(Text(mark.label))
    }
}

private struct StarCell {
    let point: StarPoint
    let owner: Int?
    let active: Int?
    let steps: Int?
    private var choice: Bool { steps != nil }
    let path: [StarPoint]
    let last: [StarPoint]

    private var first: Bool { path.first == point }
    private var landing: Int? { path.firstIndex(of: point) }
    private var preview: Bool { path.count > 1 && path.last == point }
    var selected: Bool { first || preview }
    var visible: Bool { owner != nil || choice || landing != nil || last.first == point }
    var enabled: Bool {
        active != nil && (owner == active || choice || (landing != nil && !preview))
    }

    func label(orientation: Int) -> Text {
        let position = point.coordinate(orientation: orientation).label
        if let camp = StarGame.camp(at: point) { return Text("\(position)，\(camp + 1) 号营地") }
        return position
    }

    var hint: Text {
        guard enabled else { return Text(verbatim: "") }
        if first { return Text("轻点两下取消选择") }
        return choice ? Text("轻点两下走到这里") : Text("轻点两下选择棋子")
    }

    var value: Text {
        if let steps, steps > 1 { return Text("连跳 \(steps) 步") }
        if choice { return Text("可选落点") }
        if last.first == point { return Text("上一手起点") }
        if let landing, landing > 0 { return Text("路线第 \(landing) 步") }
        guard let owner else { return Text("空位") }
        let name = Text(StarMark.forSeat(owner).label)
        return point == last.last ? Text("\(name)，最后一手") : name
    }

    func artwork(step: CGFloat, layer: BoardDrawingLayer = .normal) -> some View {
        ZStack {
            if let steps, steps > 1 || preview {
                Circle().fill(StarInk.focus)
                    .overlay {
                        Text(verbatim: String(steps))
                            .font(.system(size: step * 0.37, weight: .bold)).foregroundStyle(.white)
                    }
                    .frame(width: step * 0.66, height: step * 0.66)
            } else if choice {
                Circle().fill(StarInk.focus)
                    .overlay { Circle().stroke(.white, lineWidth: step * 0.07) }
                    .frame(width: step * 0.46, height: step * 0.46)
            } else if let seat = owner {
                StarMark.forSeat(seat).marble(step * 0.77)
                    .opacity(first && path.count > 1 ? 0.45 : 1)
                    #if os(visionOS)
                    .opacity(layer == .lens ? 1 : 0)
                    #endif
            } else if let landing {
                Circle().fill(StarInk.focus)
                    .overlay {
                        Text(verbatim: String(landing)).font(.system(size: step * 0.37, weight: .bold))
                            .foregroundStyle(.white)
                    }
                    .frame(width: step * 0.60, height: step * 0.60)
            }
            if selected || last.first == point || last.last == point {
                ZStack {
                    if selected {
                        Circle().strokeBorder(.white, lineWidth: step * 0.10)
                        Circle().strokeBorder(StarInk.focus, lineWidth: step * 0.065)
                    } else {
                        Circle().strokeBorder(StarInk.previous, lineWidth: step * 0.063)
                    }
                }
                #if os(visionOS)
                // At tabletop angles a raised marble covers the landing
                // circle. Center the ring on its body, retaining the empty
                // source and route on the wood.
                .offset(z: layer == .lens || owner == nil ? 0
                        : step * (0.38 + (first ? YashiPiece.lift : 0)))
                #endif
            }
        }
        .frame(width: step, height: step)
    }
}

/// The six numbered camps stay fixed to the board. Their markers and piece
/// symbols stay upright. A tinted camp carries the color of its incoming marbles.
struct StarSurface: View {
    let grid: StarBoard
    let orientation: Int
    let game: StarGame
    let showsCampNumbers: Bool
    #if os(visionOS)
    @Environment(\.windowBoard) private var framed
    #else
    private let framed = true
    #endif

    var body: some View {
        let step = grid.step
        let edge = RoundedRectangle(cornerRadius: step * 0.61, style: .continuous)
        let honey = Color(red: 1, green: 0.88, blue: 0.67)
        let ink = Color(red: 0.31, green: 0.18, blue: 0.08)
        let goals = (0 ..< 6).map { camp in
            (0 ..< game.seatCount).first { game.targetCamp(for: $0) == camp }
        }
        let wood = YashiCarving(outline: .star)
            .background {
                if framed { Image(uiImage: BoardTimber.walnut).resizable().clipShape(edge) }
            }
        return wood
            .overlay {
                Canvas { context, size in
                    guard step > 0 else { return }
                    for camp in 0 ..< 6 {
                        let color = goals[camp].map { StarMark.forSeat($0).color } ?? ink
                        let triangle = campOutline(camp)
                        let wash = color.opacity(goals[camp] == nil ? 0.08 : 0.23)
                        context.stroke(triangle, with: .color(wash),
                                       style: StrokeStyle(lineWidth: step * 0.91, lineJoin: .round))
                        context.fill(triangle, with: .color(wash))
                        guard showsCampNumbers else { continue }
                        let center = marker(camp, size: size)
                        let radius = step * 0.47
                        let seal = Path(ellipseIn: CGRect(origin: center, size: .zero)
                            .insetBy(dx: -radius, dy: -radius))
                        #if os(visionOS)
                        context.fill(seal, with: .color(goals[camp] == nil ? Color(white: 0.16) : color))
                        #else
                        context.fill(seal, with: .color(color.opacity(goals[camp] == nil ? 0.64 : 1)))
                        #endif
                        context.stroke(seal, with: .color(honey), lineWidth: step * 0.042)
                        let label = Text(verbatim: String(camp + 1))
                            .font(.system(size: step * 0.57, weight: .bold, design: .rounded))
                            .foregroundStyle(.white)
                        context.draw(label, at: center)
                    }

                    context.stroke(connections, with: .color(ink.opacity(0.43)), lineWidth: step * 0.037)
                    for point in StarPoint.all {
                        let center = grid.center(point)
                        let rect = CGRect(origin: center, size: .zero).insetBy(dx: -step * 0.24, dy: -step * 0.24)
                        let socket = Path(ellipseIn: rect)
                        context.fill(Path(ellipseIn: rect.offsetBy(dx: 0, dy: step * 0.054)),
                                     with: .color(.white.opacity(0.68)))
                        let shadow = Gradient(colors: [ink.opacity(0.86), ink.opacity(0.38)])
                        context.fill(socket, with: .linearGradient(shadow,
                            startPoint: CGPoint(x: rect.midX, y: rect.minY),
                            endPoint: CGPoint(x: rect.midX, y: rect.maxY)))
                    }
                }
                #if !os(visionOS)
                .clipShape(edge)
                #endif
            }
            .overlay {
                if framed {
                    edge.strokeBorder(LinearGradient(colors: [.white.opacity(0.74), .brown.opacity(0.56)],
                                                     startPoint: .top, endPoint: .bottom), lineWidth: step * 0.10)
                }
            }
            .background { BoardRim(corner: step * 0.61) }
    }

    private var connections: Path {
        Path { path in
            for point in StarPoint.all {
                for (dq, dr) in [(1, 0), (0, 1), (-1, 1)] {
                    if let end = StarPoint(q: point.q + dq, r: point.r + dr) {
                        path.move(to: grid.center(point))
                        path.addLine(to: grid.center(end))
                    }
                }
            }
        }
    }

    private func campOutline(_ camp: Int) -> Path {
        Path { path in
            for (q, r) in [(-4, 8), (-4, 5), (-1, 5)] {
                guard let corner = StarPoint(q: q, r: r) else { continue }
                let point = grid.center(corner.rotated(by: camp))
                if path.isEmpty { path.move(to: point) } else { path.addLine(to: point) }
            }
            path.closeSubpath()
        }
    }

    /// Place each seal in the open wood just beside its camp's second row.
    func marker(_ camp: Int, size: CGSize) -> CGPoint {
        #if os(visionOS)
        // Raised marbles obscure more of the rear camps when viewed over
        // the near edge. Keep each seal in open wood for every seat.
        let (x, y): (CGFloat, CGFloat) = switch ((camp + orientation) % 6 + 6) % 6 {
        case 0: (2.44, 5.69)
        case 1: (-4.50, 5.46)
        case 2: (-5.70, -0.45)
        case 3: (-2.60, -6.02)
        case 4: (4.54, -5.98)
        default: (5.88, 0.17)
        }
        #else
        let angle = CGFloat(camp + orientation % 6) * .pi / 3
        let x = 2.2 * cos(angle) - 5.35 * sin(angle)
        let y = 2.2 * sin(angle) + 5.35 * cos(angle)
        #endif
        return CGPoint(x: size.width / 2 + x * grid.step, y: size.height / 2 + y * grid.step)
    }
}
