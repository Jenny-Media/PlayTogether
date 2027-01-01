import BoardKit
import SwiftUI
import XiangqiCore

/// Keep taps in canonical coordinates even when the player sits on the black side.
struct XiangqiSelection: Equatable {
    private(set) var origin: XiangqiPoint?

    mutating func cancel() {
        origin = nil
    }

    mutating func tap(_ point: XiangqiPoint, in game: XiangqiGame) -> XiangqiMove? {
        guard let turn = game.turn else { cancel(); return nil }
        if game.piece(at: point)?.side == turn {
            origin = origin == point ? nil : point
            return nil
        }
        guard let origin else { return nil }
        return drop(from: origin, to: point, in: game)
    }

    mutating func drop(from source: XiangqiPoint, to point: XiangqiPoint, in game: XiangqiGame) -> XiangqiMove? {
        cancel()
        let move = XiangqiMove(from: source, to: point)
        return game.legalMoves(from: source).contains(move) ? move : nil
    }
}

private extension XiangqiPoint {
    init(_ point: BoardPoint) { self.init(row: point.row, column: point.column) }

    func address(flipped: Bool) -> Text {
        if flipped {
            Text("黑方第 \(XiangqiSide.black.fileNumber(column: column)) 路，第 \(row + 1) 横线")
        } else {
            Text("红方第 \(XiangqiSide.red.fileNumber(column: column)) 路，第 \(10 - row) 横线")
        }
    }
}

/// The upright window and the spatial board leave the same clearance
/// for the raised back rank. On touch screens labels fit inside the edge.
enum XiangqiFace {
    static let files: CGFloat = 9.6
    static let rows: CGFloat = 10.6
    static let band: CGFloat = 0.8
    static let spatialAspect = files / (rows + 2 * band)
}

struct XiangqiBoard: View {
    let game: XiangqiGame
    let flipped: Bool
    let allowsInput: Bool
    @Binding var selection: XiangqiSelection
    var pendingMove: XiangqiMove? = nil
    let confirm: (XiangqiMove) -> Void

    #if os(visionOS)
    @Environment(\.freeBoardOverlay) private var freeBoardOverlay
    @Environment(\.windowBoard) private var windowFace
    #else
    private let windowFace = false
    #endif
    @GestureState private var contact: CGPoint?
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.scenePhase) private var phase
    @State private var drag: BoardDrag?

    private func cancelInput() {
        drag = nil
        selection.cancel()
    }

    var body: some View {
        GeometryReader { proxy in
            let grid = BoardGrid(rows: 10, columns: 9, style: .intersections, size: proxy.size, flipped: flipped)
            let origin = drag.flatMap { drag -> XiangqiPoint? in
                let source = XiangqiPoint(drag.source)
                return game.piece(at: source)?.side == game.turn ? source : nil
            } ?? selection.origin
            let destinations = origin.map { Set(game.legalMoves(from: $0).map(\.to)) } ?? []
            let target = drag?.target.map { XiangqiPoint($0) } ?? pendingMove?.to
            let checkedSide = game.checkedSide
            let focus = drag == nil ? contact : drag?.target.map(grid.center)
            BoardWithLoupe(focus: focus, cell: CGSize(width: grid.step, height: grid.step),
                           valid: drag == nil || target == origin || target.map(destinations.contains) == true) { layer in
                ZStack {
                    XiangqiSurface(step: grid.step, flipped: flipped, spatial: windowFace)
                        .frame(width: grid.frame.width, height: grid.frame.height +
                               (windowFace ? 2 * grid.step * XiangqiFace.band : 0))
                        .position(x: grid.frame.midX, y: grid.frame.midY)
                        .accessibilityHidden(true)
                        .allowsHitTesting(false)
                    #if os(visionOS)
                        .opacity(freeBoardOverlay ? 0 : 1)
                    #endif
                    #if os(visionOS)
                    if layer != .lens {
                        YashiRelief(pieces: YashiPositions.xiangqi(game, grid: grid, selected: freeBoardOverlay ? nil : origin, preview: pendingMove))
                    }
                    #endif
                    ForEach(0 ..< 90, id: \.self) { index in
                        let point = XiangqiPoint(row: index / 9, column: index % 9)
                        let piece = game.piece(at: point)
                        let cell = XiangqiCell(
                            piece: piece,
                            checked: piece?.kind == .general && piece?.side == checkedSide,
                            lastFrom: game.lastMove?.from == point,
                            lastTo: game.lastMove?.to == point,
                            selected: allowsInput && origin == point,
                            immobile: destinations.isEmpty,
                            legal: allowsInput && destinations.contains(point),
                            preview: allowsInput && target == point && destinations.contains(point)
                        )
                        intersection(point, cell: cell, grid: grid, layer: layer)
                    }
                    if drag == nil, let pendingMove, let piece = game.piece(at: pendingMove.from) {
                        XiangqiToken(piece: piece, diameter: grid.step)
                            .opacity(0.72)
                            #if os(visionOS)
                            .offset(z: layer == .lens || (freeBoardOverlay && game.piece(at: pendingMove.to) == nil)
                                    ? 0 : grid.step * 0.34)
                            #endif
                            .position(grid.center(BoardPoint(row: pendingMove.to.row, column: pendingMove.to.column)))
                            .allowsHitTesting(false).accessibilityHidden(true)
                    }
                    if layer == .normal, let drag, let origin, let piece = game.piece(at: origin), target != nil {
                        XiangqiToken(piece: piece, diameter: grid.step)
                            .opacity(0.82)
                            .position(drag.liftedLocation(in: grid))
                            .allowsHitTesting(false)
                            .accessibilityHidden(true)
                    }
                }
            }
            .onChange(of: proxy.size) {
                // Only the drag depends on screen coordinates. A queued
                // move still refers to the same squares after a resize.
                drag = nil
                if pendingMove == nil { selection.cancel() }
            }
        }
        .aspectRatio(9.6 / 10.6, contentMode: .fit)
        .environment(\.layoutDirection, .leftToRight)
        .onChange(of: game) { cancelInput() }
        .onChange(of: allowsInput) { cancelInput() }
        .onChange(of: flipped) { cancelInput() }
        .onChange(of: phase) { cancelInput() }
        .sensoryFeedback(.selection, trigger: selection) { _, new in new.origin != nil }
        .sensoryFeedback(.selection, trigger: drag?.source) { _, next in next != nil }
    }

    @ViewBuilder private func intersection(_ point: XiangqiPoint, cell: XiangqiCell, grid: BoardGrid, layer: BoardDrawingLayer) -> some View {
        let position = BoardPoint(row: point.row, column: point.column)
        let area = grid.hitTarget(position)
        let own = game.turn != nil && cell.piece?.side == game.turn
        let enabled = allowsInput && phase == .active && (cell.legal || own)
        let step = grid.step

        cell.artwork(step: step)
            .frame(width: step, height: step)
            .opacity(drag != nil && cell.selected || pendingMove?.from == point ? 0.45 : pendingMove?.to == point ? 0.24 : 1)
            .animation(reduceMotion ? nil : .easeOut(duration: 0.12), value: selection)
            .accessibilityHidden(true)
            .allowsHitTesting(false)
            .position(grid.center(position))
            #if os(visionOS)
            .environment(\.yashiInscriptionOnly, layer != .lens)
            .offset(z: layer == .lens || (freeBoardOverlay && cell.piece == nil) ? 0 :
                        step * (cell.selected && !freeBoardOverlay ? 0.33 : 0.22))
            #endif
        if layer != .lens {
            Button {
                guard enabled, drag == nil else { return }
                if let move = selection.tap(point, in: game) { confirm(move) }
            } label: {
                Color.clear.frame(width: area.width, height: area.height).contentShape(Rectangle())
            }
            #if os(visionOS)
            .buttonStyle(XiangqiFocus(grid: grid, point: position, occupied: cell.piece != nil, legal: cell.legal))
            .offset(z: freeBoardOverlay && cell.piece != nil ? step * YashiPiece.diskHitHeight : 0)
            #else
            .buttonStyle(.plain)
            #endif
            .disabled(!enabled)
            .accessibilityIdentifier("xq-point-\(point.row)-\(point.column)")
            .accessibilityLabel(point.address(flipped: flipped))
            .accessibilityValue(cell.value)
            .accessibilityHint(enabled ? cell.hint : Text(""))
            .accessibilityAddTraits(cell.selected || cell.preview ? .isSelected : [])
            .accessibilityHidden(cell.piece == nil && !cell.legal && !cell.lastFrom)
            .boardDragSource(position, grid: grid, enabled: enabled, drag: $drag) { target in
                guard allowsInput, phase == .active,
                      let source = own ? point : selection.origin,
                      let move = selection.drop(from: source, to: XiangqiPoint(target), in: game) else { return }
                confirm(move)
            }
            .boardContact(at: grid.center(position), enabled: enabled, contact: $contact)
            .position(x: area.midX, y: area.midY)
        }
    }
}

#if os(visionOS)
/// At the corners the hit rectangle extends into two margins. Keep that
/// forgiving target, but center the feedback on the actual intersection.
struct XiangqiFocus: ButtonStyle {
    @Environment(\.isEnabled) private var enabled
    let center: CGPoint
    let activation: UnitPoint
    let diameter: CGFloat
    let capture: Bool

    init(grid: BoardGrid, point: BoardPoint, occupied: Bool, legal: Bool) {
        let area = grid.hitTarget(point)
        let location = grid.center(point)
        center = CGPoint(x: location.x - area.minX, y: location.y - area.minY)
        activation = area.isEmpty ? .center : UnitPoint(x: center.x / area.width, y: center.y / area.height)
        diameter = grid.step * (occupied ? 0.96 : 0.52)
        capture = occupied && legal
    }

    func makeBody(configuration: Configuration) -> some View {
        let pressed = configuration.isPressed
        configuration.label
            .background {
                // The artwork already draws the selection and legal moves.
                // Leave the glyph and the small landing dot unobscured.
                if enabled {
                    // The attachment also needs a hit surface inside the ring.
                    Circle().fill(.white.opacity(0.10))
                        .overlay {
                            Circle().strokeBorder(capture ? Color.orange : .white, lineWidth: diameter * 0.05)
                        }
                        .shadow(color: .black.opacity(0.65), radius: diameter * 0.035)
                        .frame(width: diameter, height: diameter)
                        .position(center)
                }
            }
            .contentShape(.interaction, Rectangle())
            .contentShape(.hoverEffect, Rectangle())
            .hoverEffect(isEnabled: enabled) { effect, active, _ in
                effect.opacity(active || pressed ? 1 : 0.015)
            }
            .accessibilityActivationPoint(activation)
    }
}
#endif

/// The drawing and VoiceOver descriptions derive from the same flags.
private struct XiangqiCell {
    let piece: XiangqiPiece?
    let checked: Bool
    let lastFrom: Bool
    let lastTo: Bool
    let selected: Bool
    let immobile: Bool
    let legal: Bool
    let preview: Bool

    var hint: Text {
        if selected { return Text("轻点两下取消选择") }
        if legal { return piece == nil ? Text("轻点两下走棋") : Text("轻点两下吃子") }
        return Text("轻点两下选择棋子")
    }

    var value: Text {
        var label = piece.map { Text($0.name) } ?? Text("空位")
        if lastFrom { label = Text("上一手起点") }
        if lastTo { label = Text("\(label)，最后一手") }
        if checked { label = Text("\(label)，被将军") }
        if selected && immobile { label = Text("\(label)，无合法走法") }
        if legal { label = piece == nil ? Text("\(label)，可走") : Text("\(label)，可吃") }
        if preview { label = Text("\(label)，已预选") }
        return label
    }

    func artwork(step: CGFloat) -> some View {
        let jade = Color(red: 0.01, green: 0.33, blue: 0.26)
        let indigo = Color(red: 0.15, green: 0.18, blue: 0.49)
        let warning = Color(red: 0.77, green: 0.11, blue: 0.04)
        return ZStack {
            if lastFrom {
                Circle().stroke(indigo, style: StrokeStyle(lineWidth: step * 0.055, dash: [step * 0.12, step * 0.08]))
                    .frame(width: step * 0.58, height: step * 0.58)
            }
            if let piece {
                XiangqiToken(piece: piece, diameter: step * XiangqiInk.diameter)
            }
            if lastTo {
                Rectangle().fill(indigo)
                    .overlay { Rectangle().stroke(.white, lineWidth: step * 0.035) }
                    .frame(width: step * 0.18, height: step * 0.18)
                    .rotationEffect(.degrees(45))
                    .offset(x: step * 0.30, y: step * 0.30)
            }
            if selected || preview {
                Circle().strokeBorder(.white, lineWidth: step * 0.11)
                    .overlay { Circle().strokeBorder(jade, lineWidth: step * 0.073) }
            } else if legal {
                if piece == nil {
                    Circle().fill(jade)
                        .overlay { Circle().stroke(.white, lineWidth: step * 0.045) }
                        .frame(width: step * 0.31, height: step * 0.31)
                } else {
                    Image(systemName: "viewfinder").resizable().foregroundStyle(jade)
                }
            }
            if checked {
                badge("exclamationmark.circle.fill", color: warning, step: step)
                    .offset(x: step * 0.32, y: -step * 0.32)
            }
            if preview || (selected && immobile) {
                badge(preview ? "checkmark.circle.fill" : "xmark.circle.fill",
                      color: preview ? jade : warning, step: step)
                    .offset(x: -step * 0.32, y: -step * 0.32)
            }
        }
    }

    private func badge(_ symbol: String, color: Color, step: CGFloat) -> some View {
        Image(systemName: symbol).resizable()
            .symbolRenderingMode(.palette).foregroundStyle(.white, color)
            .frame(width: step * 0.35, height: step * 0.35)
            .background(.white, in: Circle().inset(by: -step * 0.03))
    }
}

extension XiangqiPiece {
    var glyph: String {
        switch kind {
        case .general: side == .red ? "帥" : "將"
        case .advisor: side == .red ? "仕" : "士"
        case .elephant: side == .red ? "相" : "象"
        case .horse: side == .red ? "傌" : "馬"
        case .chariot: side == .red ? "俥" : "車"
        case .cannon: side == .red ? "炮" : "砲"
        case .soldier: side == .red ? "兵" : "卒"
        }
    }

    var name: LocalizedStringResource {
        switch kind {
        case .general: side == .red ? "红帅" : "黑将"
        case .advisor: side == .red ? "红仕" : "黑士"
        case .elephant: side == .red ? "红相" : "黑象"
        case .horse: side == .red ? "红马" : "黑马"
        case .chariot: side == .red ? "红车" : "黑车"
        case .cannon: side == .red ? "红炮" : "黑炮"
        case .soldier: side == .red ? "红兵" : "黑卒"
        }
    }
}

/// The same raster stamps are baked into the display case. Crop once, in
/// pixels, so the rare horse, chariot and cannon forms never use font fallback.
enum XiangqiInk {
    static let diameter: CGFloat = 0.826
    static let red = Color(red: 0.576, green: 0.059, blue: 0.031)
    static let black = Color(red: 0.125, green: 0.075, blue: 0.055)
    static let stamps: [String: CGImage] = {
        guard let sheet = UIImage(named: "XiangqiInk")?.cgImage else { return [:] }
        let width = CGFloat(sheet.width) / 4
        var result: [String: CGImage] = [:]
        let labels = Array("帥仕相傌俥炮兵將士象馬車砲卒").map(String.init) + ["楚河", "漢界"]
        for (i, label) in labels.enumerated() {
            result[label] = sheet.cropping(to: CGRect(x: CGFloat(i % 4) * width, y: CGFloat(i / 4) * width,
                                                      width: width, height: width))
        }
        return result
    }()

    static func image(_ glyph: String) -> Image? {
        stamps[glyph].map { Image(decorative: $0, scale: 1).renderingMode(.template).interpolation(.high) }
    }
}

struct XiangqiInscription: View {
    let glyph: String
    let red: Bool
    let diameter: CGFloat

    var body: some View {
        Group {
            if let stamp = XiangqiInk.image(glyph) {
                stamp.resizable()
            } else {
                Text(verbatim: glyph).font(.system(size: diameter * 0.59, weight: .semibold, design: .serif))
                    .frame(width: diameter, height: diameter)
                    .overlay { Circle().inset(by: diameter * 0.089).stroke(lineWidth: diameter * 0.016) }
            }
        }
        .foregroundStyle(red ? XiangqiInk.red : XiangqiInk.black)
        .frame(width: diameter, height: diameter)
        #if !os(visionOS)
        // Only the flat disk needs an engraved highlight. A shadow on the
        // spatial attachment can outline the entire transparent stamp.
        .shadow(color: .white.opacity(0.44), radius: diameter * 0.004, y: diameter * 0.009)
        #endif
    }
}

struct XiangqiToken: View {
    #if os(visionOS)
    @Environment(\.yashiInscriptionOnly) private var inscriptionOnly
    #endif
    let piece: XiangqiPiece
    let diameter: CGFloat

    var body: some View {
        ZStack {
            #if os(visionOS)
            if !inscriptionOnly { disk }
            #else
            disk
            // Tint only the flattened PNG. A second surface coincident with
            // the RealityKit disk can occlude parts of its fine ink ring.
            Circle().fill(Color(red: 1, green: 0.87, blue: 0.62).opacity(0.20))
                .frame(width: diameter * 0.86, height: diameter * 0.86)
            #endif
            XiangqiInscription(glyph: piece.glyph, red: piece.side == .red, diameter: diameter)
        }
        .frame(width: diameter, height: diameter)
    }

    private var disk: some View {
        Image("AtelierPearDisk").resizable().interpolation(.high)
            .shadow(color: .black.opacity(0.26), radius: diameter * 0.038,
                    x: diameter * 0.015, y: diameter * 0.044)
    }
}

/// Both inscriptions face the reader. A flip swaps edges and reverses the
/// files along with the pieces, without changing the underlying coordinates.
struct XiangqiFiles: View {
    let flipped: Bool
    let top: Bool
    var spatial = false

    var body: some View {
        Canvas { context, size in
            guard size.width > 0 else { return }
            let step = size.width / 9.6
            let side: XiangqiSide = (top == flipped) ? .red : .black
            let red = side == .red
            let ink = red ? Color(red: 0.54, green: 0.09, blue: 0.045) : Color(red: 0.29, green: 0.16, blue: 0.065)
            let scale: CGFloat = spatial ? 0.36 : 0.245
            for column in 0..<9 {
                let x = size.width / 2 + CGFloat(flipped ? 4 - column : column - 4) * step
                let label = Text(verbatim: side.fileLabel(column: column))
                    .font(.system(size: step * scale, weight: .medium))
                    .foregroundStyle(ink)
                context.draw(label, at: CGPoint(x: x, y: size.height / 2))
            }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

struct XiangqiSurface: View {
    let step: CGFloat
    let flipped: Bool
    let spatial: Bool

    var body: some View {
        let edge = RoundedRectangle(cornerRadius: step * 0.42, style: .continuous)
        return YashiGrain(radius: step * 0.42)
            .overlay { edge.fill(Color(red: 0.92, green: 0.73, blue: 0.47).opacity(0.29)) }
            .overlay {
                Canvas { context, size in
                    guard step > 0 else { return }
                    let ink = Color(red: 0.29, green: 0.16, blue: 0.065)
                    for (offset, title) in [(-2, "楚河"), (2, "漢界")] {
                        let center = CGPoint(x: size.width / 2 + CGFloat(offset) * step, y: size.height / 2)
                        if let stamp = XiangqiInk.image(title) {
                            var image = context.resolve(stamp)
                            image.shading = .color(ink.opacity(0.84))
                            context.draw(image, in: CGRect(x: center.x - step, y: center.y - step,
                                                           width: 2 * step, height: 2 * step))
                        } else {
                            context.draw(Text(verbatim: title).font(.system(size: step * 0.44))
                                .foregroundStyle(ink), at: center)
                        }
                    }
                    context.translateBy(x: size.width / 2 - step * 4, y: size.height / 2 - step * 4.5)
                    context.scaleBy(x: step, y: step)
                    context.stroke(lines, with: .color(ink.opacity(0.85)), lineWidth: 0.023)
                    let rim = CGRect(x: 0, y: 0, width: 8, height: 9)
                    context.stroke(Path(rim), with: .color(ink), lineWidth: 0.041)
                    context.stroke(Path(rim.insetBy(dx: -0.09, dy: -0.09)), with: .color(ink), lineWidth: 0.011)
                }
                .clipShape(edge)
            }
            .overlay {
                edge.strokeBorder(LinearGradient(colors: [.white.opacity(0.62), .brown.opacity(0.64)],
                                                 startPoint: .top, endPoint: .bottom), lineWidth: step * 0.052)
            }
            .overlay {
                let band = step * (spatial ? XiangqiFace.band : 0.40)
                VStack(spacing: 0) {
                    XiangqiFiles(flipped: flipped, top: true, spatial: spatial).frame(height: band)
                    Spacer(minLength: 0)
                    XiangqiFiles(flipped: flipped, top: false, spatial: spatial).frame(height: band)
                }
            }
            .background { BoardRim(corner: step * 0.42) }
    }

    private var lines: Path {
        Path { path in
            func segment(_ x: CGFloat, _ y: CGFloat, _ endX: CGFloat, _ endY: CGFloat) {
                path.move(to: CGPoint(x: x, y: y))
                path.addLine(to: CGPoint(x: endX, y: endY))
            }
            for row in 1 ... 8 {
                segment(0, CGFloat(row), 8, CGFloat(row))
            }
            for column in 1 ... 7 {
                segment(CGFloat(column), 0, CGFloat(column), 4)
                segment(CGFloat(column), 5, CGFloat(column), 9)
            }
            for y: CGFloat in [0, 7] {
                segment(3, y, 5, y + 2)
                segment(5, y, 3, y + 2)
            }
            for row in [2, 3, 6, 7] {
                let columns = row == 2 || row == 7 ? [1, 7] : [0, 2, 4, 6, 8]
                for column in columns {
                    for dx: CGFloat in [-1, 1] where (column > 0 || dx > 0) && (column < 8 || dx < 0) {
                        for dy: CGFloat in [-1, 1] {
                            let x = CGFloat(column) + dx * 0.07
                            let y = CGFloat(row) + dy * 0.07
                            segment(x, y + dy * 0.12, x, y)
                            path.addLine(to: CGPoint(x: x + dx * 0.12, y: y))
                        }
                    }
                }
            }
        }
    }
}

#Preview("中国象棋") {
    XiangqiBoard(game: XiangqiGame(), flipped: false, allowsInput: true, selection: .constant(.init())) { _ in }
        .padding()
}
