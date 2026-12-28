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

    static func go(_ game: GoGame, grid: BoardGrid, removing: Set<Int> = []) -> [YashiPiece] {
        let n = game.size.rawValue
        return game.stones.indices.compactMap { i in
            guard let stone = game.stones[i], !game.dead.contains(i), !removing.contains(i) else { return nil }
            let center = grid.center(BoardPoint(row: i / n, column: i % n))
            return YashiPiece(.stone(black: stone == .black), center, grid.step)
        }
    }

    static func chess(_ game: ChessGame, grid: BoardGrid, selected: ChessPoint? = nil,
                      preview: ChessGame? = nil, angled: Bool = true) -> [YashiPiece] {
        (0..<64).compactMap { i in
            let square = ChessPoint(row: i / 8, column: i % 8)
            guard let piece = (preview ?? game).piece(at: square) else { return nil }
            let point = BoardPoint(row: square.row, column: square.column)
            return YashiPiece(angled ? .chess(piece) : .disk, grid.center(point), grid.step,
                              raised: selected == square, ghost: piece != game.piece(at: square))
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

    static func junqi(_ display: JunqiDisplay, grid: JunqiGrid) -> [YashiPiece] {
        grid.board.points.compactMap { point in
            guard let piece = display.pieces[point] else { return nil }
            return YashiPiece(.tile(piece.owner), grid.center(point), grid.width, height: grid.height)
        }
    }
}

struct YashiMarbleMarks: View {
    @Environment(\.freeBoardOverlay) private var free
    let game: StarGame
    let grid: StarBoard
    let origin: StarPoint?

    var body: some View {
        ForEach(StarPoint.all, id: \.self) { point in
            if let seat = game.piece(at: point) {
                Image(systemName: StarMark.forSeat(seat).icon)
                    .font(.system(size: grid.step * 0.28, weight: .bold))
                    .foregroundStyle(.white)
                    .offset(z: free ? 0 : grid.step * (origin == point ? 0.81 : 0.70))
                    .position(grid.center(point))
                    .allowsHitTesting(false)
                    .accessibilityHidden(true)
            }
        }
    }
}
