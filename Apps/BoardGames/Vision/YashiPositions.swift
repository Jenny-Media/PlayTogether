import BoardKit
import ChessCore
import GoCore
import GomokuCore
import StarCore
import SwiftUI
import XiangqiCore

/// All positions use the same grids as the accessible tap and drag targets.
/// Never reconstruct a spectator's board from a host game or an action log.
enum YashiPositions {
    static func gomoku(_ game: GomokuGame, grid: BoardGrid) -> [YashiPiece] {
        game.moves.compactMap { point in
            guard let stone = game.stone(at: point) else { return nil }
            let center = grid.center(BoardPoint(row: point.row, column: point.column))
            return YashiPiece(.stone(black: stone == .black), center, grid.step)
        }
    }

    static func go(_ game: GoGame, grid: BoardGrid, removing: Set<Int> = [], showingDead: Bool = false) -> [YashiPiece] {
        let n = game.size.rawValue
        return game.stones.indices.compactMap { i in
            guard let stone = game.stones[i], showingDead || !game.dead.contains(i), !removing.contains(i) else { return nil }
            let center = grid.center(BoardPoint(row: i / n, column: i % n))
            return YashiPiece(.stone(black: stone == .black), center, grid.step, ghost: game.dead.contains(i))
        }
    }

    static func chess(_ game: ChessGame, grid: BoardGrid, selected: ChessPoint? = nil,
                      preview: ChessGame? = nil, angled: Bool = true, tabletop: Bool = false) -> [YashiPiece] {
        (0..<64).compactMap { i in
            let square = ChessPoint(row: i / 8, column: i % 8)
            guard let piece = (preview ?? game).piece(at: square) else { return nil }
            let point = BoardPoint(row: square.row, column: square.column)
            var model = YashiPiece(angled ? .chess(piece) : .chessMedallion, grid.center(point), grid.step,
                                   raised: selected == square, ghost: piece != game.piece(at: square))
            model.tabletop = tabletop
            return model
        }
    }

    static func xiangqi(_ game: XiangqiGame, grid: BoardGrid, selected: XiangqiPoint? = nil,
                        preview: XiangqiMove? = nil) -> [YashiPiece] {
        (0..<90).compactMap { i in
            let point = XiangqiPoint(row: i / 9, column: i % 9)
            guard game.piece(at: point) != nil else { return nil }
            let center = grid.center(BoardPoint(row: point.row, column: point.column))
            return YashiPiece(.disk, center, grid.step, raised: point == selected,
                              ghost: preview?.from == point || preview?.to == point)
        }
    }

    static func star(_ game: StarGame, grid: StarBoard, path: [StarPoint] = []) -> [YashiPiece] {
        StarPoint.all.compactMap { point in
            guard let owner = game.piece(at: point) else { return nil }
            return YashiPiece(.marble(owner), grid.center(point), grid.step,
                              raised: path.first == point, ghost: path.first == point && path.count > 1)
        }
    }

    static func junqi(_ display: JunqiDisplay, grid: JunqiGrid, stampBacks: Bool = false,
                      held: Int? = nil, queued: Int? = nil) -> [YashiPiece] {
        grid.board.points.compactMap { point in
            guard let piece = display.pieces[point] else { return nil }
            var tile = YashiPiece(.tile(piece.owner), grid.center(point), grid.width, height: grid.height)
            tile.printedBack = stampBacks && piece.owner == nil && held != point && queued != point
            return tile
        }
    }
}

/// The sculpture and the square form one button. Raised hit regions inside
/// its label share the original drag coordinates and accessibility action.
struct ChessBodyTargets: View {
    let piece: ChessPiece
    let step: CGFloat
    let selected: Bool
    var clearance: CGFloat = .infinity

    // Normalized mesh heights from casework.py, checked against the USDZ.
    var height: CGFloat {
        let mesh: CGFloat = switch piece.kind {
        case .king: 1.60
        case .queen: 1.48
        case .rook: 1.05
        case .bishop: 1.39
        case .knight: 1.21
        case .pawn: 0.88
        }
        return mesh * YashiPiece.chessDepth
    }

    // Turning a free board can put *any* neighbor behind the king's crown.
    // Reserve a line to each other selectable center. At the starting pose
    // a ray travels at most 1.8 cells horizontally per cell of height.
    // The widest hit disk has radius 0.35. Beyond three cells even the
    // lifted king cannot interfere. Always keep the square itself tappable.
    static func clearance(at point: ChessPoint, in game: ChessGame, destinations: Set<ChessPoint>) -> CGFloat {
        guard let side = game.turn else { return .infinity }
        var nearest = 10
        for row in -3...3 {
            for column in -3...3 {
                let squared = row * row + column * column
                guard squared > 0, squared < nearest else { continue }
                let other = ChessPoint(row: point.row + row, column: point.column + column)
                if destinations.contains(other) || game.piece(at: other)?.side == side {
                    nearest = squared
                }
            }
        }
        let radius = game.piece(at: point)?.kind == .pawn ? pawnRadius : 0.35
        return nearest == 10 ? .infinity : (sqrt(CGFloat(nearest)) - radius - 0.02) / 1.8
    }

    static let pawnRadius: CGFloat = 0.24
    private var base: CGFloat { 0.01 + (selected ? YashiPiece.chessLift(piece.kind) : 0) }
    var targetHeight: CGFloat { min(height, max(0, clearance - base)) }
    var count: Int { Int(ceil(targetHeight / 0.23)) }

    func depth(_ index: Int) -> CGFloat {
        // Place the top disk at the last safe height, not half a layer
        // below it. Otherwise a look at the pawn can activate its landing.
        let level = (CGFloat(index) + (targetHeight < height ? 1 : 0.5)) / CGFloat(max(1, count))
        return step * (base + targetHeight * level)
    }

    var body: some View {
        ZStack {
            ForEach(0..<count, id: \.self) { index in
                let width = step * (piece.kind == .pawn ? 2 * Self.pawnRadius : index == 0 ? 0.70 : 0.56)
                Circle().fill(.white.opacity(0.015))
                    .frame(width: width, height: width)
                    .contentShape(.interaction, Circle())
                    .contentShape(.hoverEffect, Circle())
                    .offset(z: depth(index))
            }
        }
        .accessibilityHidden(true)
    }
}

struct YashiMarbleMarks: View {
    let game: StarGame
    let grid: StarBoard
    let origin: StarPoint?

    var body: some View {
        if YashiMarbleInk.materials == nil {
            ForEach(StarPoint.all, id: \.self) { point in
                if let seat = game.piece(at: point) {
                    StarMark.forSeat(seat).symbol(grid.step * 0.77)
                        .offset(z: grid.step * (YashiMarbleInk.height + (origin == point ? YashiPiece.lift : 0)))
                        .position(grid.center(point))
                        .allowsHitTesting(false)
                        .accessibilityHidden(true)
                }
            }
        }
    }
}
