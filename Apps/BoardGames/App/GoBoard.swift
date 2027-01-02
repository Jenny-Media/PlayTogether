import BoardKit
import GoCore
import SwiftUI

/// Orthographic passes from the same playing set as the spatial models.
/// Keep the grid live so 9, 13 and 19 lines align with their hit targets.
struct GoWood: View {
    var body: some View {
        Image("GoKaya").resizable().interpolation(.high)
            #if !os(visionOS)
            .shadow(color: .brown.opacity(0.24), radius: 6, y: 3)
            #endif
    }
}

/// The cross should remain visible on both shell and slate, even when
/// a spatial highlight darkens the translucent stone during scoring.
struct GoDeadMark: View {
    let step: CGFloat

    var body: some View {
        #if os(visionOS)
        // Keep the rim, fill and cross in one plane above the relief. Nested
        // symbol/background layers can fall behind a translucent 3D stone.
        Canvas { context, size in
            let d = size.width
            let bounds = CGRect(origin: .zero, size: size)
            context.fill(Path(ellipseIn: bounds), with: .color(.white))
            context.fill(Path(ellipseIn: bounds.insetBy(dx: d * 0.06, dy: d * 0.06)),
                         with: .color(Color(red: 0.68, green: 0.12, blue: 0.10)))
            var cross = Path()
            for x in [0.32, 0.68] as [CGFloat] {
                cross.move(to: CGPoint(x: x * d, y: 0.32 * d))
                cross.addLine(to: CGPoint(x: (1 - x) * d, y: 0.68 * d))
            }
            context.stroke(cross, with: .color(.white), style: StrokeStyle(lineWidth: 0.1 * d, lineCap: .round))
        }
        .frame(width: step * 0.69, height: step * 0.69)
        .accessibilityHidden(true).allowsHitTesting(false)
        #else
        Image(systemName: "xmark.circle.fill")
            .font(.system(size: step * 0.64, weight: .bold))
            .symbolRenderingMode(.palette)
            .foregroundStyle(.white, Color(red: 0.68, green: 0.12, blue: 0.10))
            .background { Circle().fill(.white).frame(width: step * 0.69, height: step * 0.69) }
            .accessibilityHidden(true).allowsHitTesting(false)
        #endif
    }
}

struct GoSurface: View {
    let grid: BoardGrid

    var body: some View {
        GoWood().background { BoardRim(corner: grid.step * 0.30) }.overlay {
            Canvas { context, _ in
                drawIntersections(grid, in: &context, ink: Color(red: 0.24, green: 0.13, blue: 0.055))
            }
        }
    }
}

private struct GoStone: View {
    let black: Bool
    let diameter: CGFloat

    var body: some View {
        Image(black ? "GoSlate" : "GoShell").resizable().interpolation(.high)
            .frame(width: diameter, height: diameter)
            .shadow(color: .black.opacity(0.42), radius: diameter * 0.062,
                    x: diameter * 0.031, y: diameter * 0.08)
    }
}

struct GoBoard: View {
    #if os(visionOS)
    @Environment(\.freeBoardOverlay) private var freeBoardOverlay
    #endif
    let game: GoGame
    let flipped: Bool
    let enabled: Bool
    let pending: Int?
    let play: (GoMove) -> Void
    private let legal: Set<Int>
    private let score: GoScore?
    @State private var drag: BoardDrag?
    @GestureState private var contact: CGPoint?
    @Environment(\.scenePhase) private var phase

    init(game: GoGame, flipped: Bool, enabled: Bool, pending: Int? = nil, play: @escaping (GoMove) -> Void) {
        self.game = game
        self.flipped = flipped
        self.enabled = enabled
        self.pending = pending
        self.play = play
        score = game.hasScore ? game.score : nil
        // Keep the same legal targets for every sample of a drag, including
        // the loupe. Recheck against the authoritative game on submission.
        legal = enabled && !game.scoring ? Set(game.stones.indices.filter(game.canPlace)) : []
    }

    private var n: Int { game.size.rawValue }

    private func point(_ index: Int) -> BoardPoint {
        BoardPoint(row: index / n, column: index % n)
    }

    private func index(_ point: BoardPoint) -> Int { point.row * n + point.column }

    private var preview: Int? {
        guard let drag else { return pending }
        guard let target = drag.target, legal.contains(index(target)) else { return nil }
        return index(target)
    }

    var body: some View {
        GeometryReader { proxy in
            let side = min(proxy.size.width, proxy.size.height)
            let grid = BoardGrid(rows: n, columns: n, style: .intersections,
                                 size: CGSize(width: side, height: side), flipped: flipped)
            let focus = drag == nil ? contact : drag?.target.map(grid.center)
            BoardWithLoupe(focus: focus, cell: CGSize(width: grid.step, height: grid.step),
                           valid: drag == nil || preview != nil) { layer in
                ZStack {
                    artwork(grid, layer: layer).accessibilityHidden(true).allowsHitTesting(false)
                    if layer != .lens {
                        ForEach(game.stones.indices, id: \.self) { i in
                            intersection(i, grid: grid)
                        }
                    }
                }
                .frame(width: side, height: side)
            }
            .position(x: proxy.size.width / 2, y: proxy.size.height / 2)
            .onChange(of: proxy.size) { drag = nil }
        }
        .aspectRatio(1, contentMode: .fit)
        .environment(\.layoutDirection, .leftToRight)
        .onChange(of: game) { drag = nil }
        .onChange(of: enabled) { drag = nil }
        .onChange(of: flipped) { drag = nil }
        .onChange(of: phase) { drag = nil }
        .sensoryFeedback(.selection, trigger: preview) { _, new in new != nil }
    }

    private func intersection(_ i: Int, grid: BoardGrid) -> some View {
        let p = point(i)
        let bounds = grid.hitTarget(p)
        let input = enabled && phase == .active && (game.scoring ? game.stones[i] != nil : legal.contains(i))
        return Button {
            guard input, drag == nil else { return }
            play(game.scoring ? .mark(i) : .place(i))
        } label: {
            Color.clear.frame(width: bounds.width, height: bounds.height).contentShape(Rectangle())
        }
        #if os(visionOS)
        .buttonStyle(YashiPointStyle())
        .offset(z: game.scoring && game.stones[i] != nil
                ? grid.step * YashiPiece.goScoringHeight : 0)
        #else
        .buttonStyle(.plain)
        #endif
        .disabled(!input)
        .accessibilityIdentifier("go-point-\(p.row)-\(p.column)")
        .accessibilityLabel(Text("第 \(p.row + 1) 行，第 \(p.column + 1) 列"))
        .accessibilityValue(value(at: i))
        .accessibilityAddTraits(preview == i || game.dead.contains(i) ? .isSelected : [])
        .boardDragSource(p, grid: grid, enabled: input && !game.scoring, drag: $drag) { target in
            let i = index(target)
            guard enabled, phase == .active, legal.contains(i) else { return }
            play(.place(i))
        }
        .boardContact(at: grid.center(p), enabled: input, contact: $contact)
        .position(x: bounds.midX, y: bounds.midY)
    }

    private func value(at i: Int) -> Text {
        if preview == i, let side = game.turn {
            return side == .black ? Text("准备落黑子") : Text("准备落白子")
        }
        if let stone = game.stones[i] {
            if game.dead.contains(i) {
                return stone == .black ? Text("黑方死子") : Text("白方死子")
            }
            return stone == .black ? Text("黑子") : Text("白子")
        }
        if let owner = score?.territory[i] {
            return owner == .black ? Text("黑方领地") : Text("白方领地")
        }
        return Text("空位")
    }

    private func artwork(_ grid: BoardGrid, layer: BoardDrawingLayer) -> some View {
        let step = grid.step
        let last = if case .place(let p) = game.moves.last { p } else { nil as Int? }
        var projection = game
        if let preview, let side = game.turn { projection.play(.place(preview), by: side) }
        let removed = preview != nil ? projection.lastCaptures : []
        return ZStack {
            GoSurface(grid: grid)
                #if os(visionOS)
                .opacity(freeBoardOverlay ? 0 : 1)
                #endif
            #if os(visionOS)
            if layer != .lens {
                YashiRelief(pieces: YashiPositions.go(game, grid: grid, removing: Set(removed),
                                                         showingDead: true), goban: true)
            }
            #endif
            ForEach(game.stones.indices, id: \.self) { i in
                let center = grid.center(point(i))
                if let stone = game.stones[i] {
                    GoStone(black: stone == .black, diameter: step * 0.93)
                        #if os(visionOS)
                        .opacity(removed.contains(i) ? 0.28 : (layer == .lens ? (game.dead.contains(i) ? 0.28 : 1) : 0))
                        #else
                        .opacity(game.dead.contains(i) || removed.contains(i) ? 0.28 : 1)
                        #endif
                        .position(center)
                    if game.dead.contains(i) {
                        GoDeadMark(step: step).position(center)
                            #if os(visionOS)
                            .offset(z: layer == .lens ? 0 : step * YashiPiece.goScoringHeight)
                            #endif
                    } else if last == i {
                        Circle().stroke(stone == .black ? Color.white : Color.black, lineWidth: step * 0.07)
                            .frame(width: step * 0.38, height: step * 0.38).position(center)
                            #if os(visionOS)
                            .offset(z: layer == .lens ? 0 : step * 0.46)
                            #endif
                    }
                } else if let owner = score?.territory[i] {
                    Rectangle().fill(owner == .black ? Color.black : Color.white)
                        .frame(width: step * 0.30, height: step * 0.30).position(center)
                }
            }
            if let side = game.turn, !game.scoring {
                if let preview {
                    GoStone(black: side == .black, diameter: step * 0.92)
                        .opacity(0.65).position(grid.center(point(preview)))
                } else if let contact, drag == nil {
                    GoStone(black: side == .black, diameter: step * 0.92)
                        .opacity(0.65).position(contact)
                }
            }
        }
    }
}

struct GoStatus: View {
    let game: GoGame
    private var headline: LocalizedStringKey {
        if let side = game.resigned { return side == .black ? "黑棋认输，白棋获胜" : "白棋认输，黑棋获胜" }
        if let winner = game.winner { return winner == .black ? "黑棋获胜" : "白棋获胜" }
        if game.scoring { return game.turn == .black ? "黑棋确认计分" : "白棋确认计分" }
        return game.turn == .black ? "黑棋落子" : "白棋落子"
    }

    var body: some View {
        Text(headline).font(.title.bold()).accessibilityIdentifier(game.winner == nil ? "go-turn" : "go-outcome")
        if game.hasScore {
            let score = game.score
            Text("黑 \(score.black) · 白 \(score.white.formatted())")
                .monospacedDigit().accessibilityIdentifier("go-score")
        }
    }
}

struct GoReplay: View {
    let game: GoGame
    @State private var replay: BoardReplay<GoMove>
    @State private var flipped: Bool
    @Environment(\.dismiss) private var dismiss

    init(game: GoGame, flipped: Bool) {
        self.game = game
        _flipped = State(initialValue: flipped)
        _replay = State(initialValue: BoardReplay(publicMoves: game.moves))
    }

    var body: some View {
        NavigationStack {
            VStack {
                let board = game.replay(through: replay.cursor)
                GoStatus(game: board)
                GoBoard(game: board, flipped: flipped, enabled: false) { _ in }
                    .frame(maxWidth: 650)
                ReplayControls(replay: $replay, previous: "上一手", next: "下一手") { count, move in
                    VStack {
                        Text("第 \(count) 手").font(.headline)
                        switch move {
                        case .pass: Text("停一手")
                        case .accept: Text("确认计分")
                        case .resume: Text("继续对弈")
                        case .mark: Text("死子")
                        case .place(let i): Text("第 \(i / game.size.rawValue + 1) 行，第 \(i % game.size.rawValue + 1) 列")
                        case nil: EmptyView()
                        }
                    }
                }
                .frame(maxWidth: 540)
            }
            .padding()
            .navigationTitle("复盘").navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button { flipped.toggle() } label: { Label("翻转棋盘", systemImage: "arrow.triangle.2.circlepath") }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("关闭") { dismiss() }.accessibilityIdentifier("close-replay")
                }
            }
        }
    }
}
