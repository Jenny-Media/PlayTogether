import BoardKit
import ChessCore
import JunqiCore
import StarCore
import SwiftUI
import XiangqiCore

struct YashiShelfButton: View {
    let game: BoardTitle
    let selected: Bool
    let height: CGFloat
    let choose: () -> Void
    @Environment(\.yashiCovered) private var covered
    private var shelfDepth: CGFloat { covered ? 0 : height * 0.21 }

    var body: some View {
        Button(action: choose) {
            VStack(spacing: 4) {
                YashiPreview(setup: GroupSetup(game, players: 6, variant: .teamHidden, goSize: .thirteen), shelf: true)
                    .frame(height: height)
                Text(game.name)
                    .font(.system(height < 145 ? .title3 : .title, design: .serif, weight: .semibold))
                    .lineLimit(2).minimumScaleFactor(0.8)
                    .offset(z: shelfDepth)
            }
            .padding(.vertical, 14).frame(maxWidth: .infinity)
            .background(alignment: .bottom) {
                let plinth = RoundedRectangle(cornerRadius: 32, style: .continuous)
                plinth.fill(selected ? Color.mint.opacity(0.29) : .black.opacity(0.20))
                    .frame(height: height * 0.39 + 64)
                    .glassBackgroundEffect(in: plinth)
                    .overlay {
                        plinth.strokeBorder(selected ? Color.mint : .white.opacity(0.22), lineWidth: selected ? 3 : 1.5)
                    }
                    .overlay {
                        plinth.strokeBorder(.linearGradient(colors: [.white.opacity(0.48), .clear, .white.opacity(0.18)],
                                                            startPoint: .topLeading, endPoint: .bottomTrailing), lineWidth: 2)
                    }
                    .padding(.horizontal, 10)
                    .offset(z: shelfDepth)
            }
            .contentShape(.hoverEffect, .rect(cornerRadius: 26))
            .contentShape(.interaction, .rect(cornerRadius: 26))
            .hoverEffect()
        }
        .buttonStyle(.plain)
        .accessibilityLabel(Text(game.name))
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
}

/// Decorative miniatures have no connection to a live game. In particular
/// the army display is strictly a set of face-down tiles from board geometry.
struct YashiPreview: View {
    let setup: GroupSetup
    var shelf = false
    @Environment(\.yashiCovered) private var covered

    var body: some View {
        GeometryReader { proxy in
            let aspect: CGFloat = switch setup.title {
            case .xiangqi: 9.6 / 10.6
            case .junqi where setup.players == 2: 0.76
            case .star: 0.875
            default: 1
            }
            let h = max(1, min(proxy.size.width / aspect, proxy.size.height) * 0.84)
            let size = CGSize(width: h * aspect, height: h)
            // A modal sheet has a finite distance from the window. Put
            // the preview back on the glass while that space is occupied.
            Group {
                surface(size)
                    .rotation3DEffect(.degrees(covered ? 0 : (shelf ? 43 : 46)), axis: (x: 1, y: 0, z: 0))
                    .scaleEffect(covered ? 0.81 : 1)
                    .offset(z: covered ? 0 : h * (shelf ? 0.415 : 0.405))
                    .offset(y: h * (shelf ? shelfAdjustment : -0.070))
                    .opacity(covered ? 0.38 : 1)
            }
            .frame(width: size.width, height: size.height)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    private var shelfAdjustment: CGFloat {
        switch setup.title {
        case .go, .gomoku, .star: 0.020
        case .junqi, .xiangqi, .chess: -0.085
        }
    }

    @ViewBuilder private func surface(_ size: CGSize) -> some View {
        switch setup.title {
        case .go, .gomoku:
            let n = setup.title == .go ? setup.goSize.rawValue : 15
            let grid = BoardGrid(rows: n, columns: n, style: .intersections, size: size)
            let cluster = setup.title == .go
                ? [11, 12, 21, 22, 32, 71, 61, 67, 66, 76, 57, 16, 26, 27, 17, 35, 20, 62, 52, 65]
                : [44, 54, 55, 35, 46, 64, 33, 45, 22, 34, 57]
            let pieces = cluster.enumerated().map { index, location in
                let p = BoardPoint(row: location / 10 + n / 2 - 4, column: location % 10 + n / 2 - 4)
                return YashiPiece(.stone(black: index.isMultiple(of: 2)), grid.center(p), grid.step)
            }
            ZStack {
                if setup.title == .go { GoSurface(grid: grid) }
                else { WoodSurface(grid: grid) }
                YashiRelief(pieces: pieces, goban: setup.title == .go)
                    .id(setup.title)
            }
        case .chess:
            let w = size.width * 8 / 8.64
            let grid = BoardGrid(rows: 8, columns: 8, style: .squares, size: CGSize(width: w, height: w))
            ZStack {
                ChessSurface(grid: grid)
                YashiRelief(pieces: YashiPositions.chess(ChessGame(), grid: grid), margin: grid.step * 0.32)
                    .frame(width: w, height: w)
            }
        case .xiangqi:
            let grid = BoardGrid(rows: 10, columns: 9, style: .intersections, size: size)
            let game = XiangqiGame()
            ZStack {
                XiangqiSurface(step: grid.step)
                YashiRelief(pieces: YashiPositions.xiangqi(game, grid: grid))
                ForEach(0..<90, id: \.self) { i in
                    if let piece = game.piece(at: XiangqiPoint(row: i / 9, column: i % 9)) {
                        XiangqiToken(piece: piece, diameter: grid.step * 0.86)
                            .offset(z: grid.step * 0.24)
                            .position(grid.center(BoardPoint(row: i / 9, column: i % 9)))
                    }
                }
            }
        case .star:
            let grid = StarBoard(size: size, clockwiseSteps: 0)
            let game = StarGame(seatCount: setup.players) ?? StarGame()
            ZStack {
                StarSurface(grid: grid, orientation: 0, game: game, showsCampNumbers: false)
                YashiRelief(pieces: YashiPositions.star(game, grid: grid), outline: .star)
            }
        case .junqi:
            let board = JunqiBoard(variant: setup.variant)
            let grid = JunqiGrid(board: board, size: size, rotation: 0)
            let pieces = (0..<setup.players).flatMap { seat in
                board.home(for: seat).map { point in
                    YashiPiece(.tile(setup.variant == .flip ? nil : seat), grid.center(point),
                               grid.width, height: grid.height)
                }
            }
            ZStack {
                JunqiSurface(grid: grid)
                YashiRelief(pieces: pieces, outline: board.columns == 5 ? nil : .cross)
            }
        }
    }
}
