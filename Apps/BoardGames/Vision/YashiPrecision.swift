import BoardKit
import GoCore
import GomokuCore
import SwiftUI

/// Each region includes the shared boundary with its neighbours. A 19-line
/// board becomes 7×7, a 15-line board becomes 7×7, and a 13-line board 5×5.
struct YashiRegion: Equatable {
    let side: Int
    let count: Int
    let row: Int
    let column: Int
    let flipped: Bool

    init(side: Int, sector: Int, flipped: Bool) {
        let radius = (side - 1 + 5) / 6
        let width = radius * 2 + 1
        self.side = side
        count = width
        row = (sector / 3) * ((side - width) / 2)
        column = (sector % 3) * ((side - width) / 2)
        self.flipped = flipped
    }

    func point(at i: Int) -> BoardPoint {
        let r = row + i / count, c = column + i % count
        return BoardPoint(row: flipped ? side - r - 1 : r, column: flipped ? side - c - 1 : c)
    }
}

enum YashiFocus: Equatable {
    case board, picking, detail(Int)
}

struct YashiPicker: View {
    @Binding var focus: YashiFocus
    @Environment(\.yashiBearing) private var bearing

    var body: some View {
        VStack(spacing: 6) {
            ForEach(0..<3, id: \.self) { row in
                HStack(spacing: 6) {
                    ForEach(0..<3, id: \.self) { column in
                        let index = row * 3 + column
                        Button { focus = .detail(index) } label: {
                            Image(systemName: "plus.magnifyingglass").font(.title)
                                .rotationEffect(.degrees(-bearing))
                                .padding(12).background(.black.opacity(0.58), in: Circle())
                                .frame(maxWidth: .infinity, maxHeight: .infinity)
                                .background(.black.opacity(0.075), in: .rect(cornerRadius: 14))
                                .overlay { RoundedRectangle(cornerRadius: 14).strokeBorder(.white.opacity(0.85), lineWidth: 3) }
                                .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel(Text("第 \(row + 1) 行，第 \(column + 1) 列"))
                        .accessibilityIdentifier("sector-\(index)")
                    }
                }
            }
        }
        .environment(\.layoutDirection, .leftToRight)
        .offset(z: 24)
    }
}

/// The enlarged board takes a tap only. It gives the exact same canonical
/// move back to BoardTable for validation, optional confirmation and transport.
struct YashiPrecision: View {
    let position: BoardPosition
    let sector: Int
    let flipped: Bool
    let enabled: Bool
    let submit: (BoardMove) -> Void

    var body: some View {
        switch position {
        case .go(let game):
            let n = game.board.size.rawValue
            YashiRegionView(region: .init(side: n, sector: sector, flipped: flipped), enabled: enabled, goban: true,
                            marked: { game.board.dead.contains($0.row * n + $0.column) }) { p in
                game.board.stones[p.row * n + p.column].map { $0 == .black }
            } legal: { p in
                let i = p.row * n + p.column
                return game.board.scoring ? game.board.stones[i] != nil : game.board.canPlace(i)
            } select: { p in
                let i = p.row * n + p.column
                submit(.go(.play(game.board.scoring ? .mark(i) : .place(i))))
            }
        case .gomoku(let game):
            YashiRegionView(region: .init(side: GomokuGame.size, sector: sector, flipped: flipped), enabled: enabled) { p in
                game.board.stone(at: .init(row: p.row, column: p.column)).map { $0 == .black }
            } legal: { p in
                game.board.canPlace(at: .init(row: p.row, column: p.column))
            } select: { p in
                submit(.gomoku(.place(.init(row: p.row, column: p.column))))
            }
        default: EmptyView()
        }
    }
}

private struct YashiRegionView: View {
    let region: YashiRegion
    let enabled: Bool
    var goban = false
    var marked: (BoardPoint) -> Bool = { _ in false }
    let black: (BoardPoint) -> Bool?
    let legal: (BoardPoint) -> Bool
    let select: (BoardPoint) -> Void
    @Environment(\.scenePhase) private var phase
    @Environment(\.freeBoardOverlay) private var free
    @Environment(\.yashiBearing) private var bearing

    var body: some View {
        GeometryReader { proxy in
            let n = region.count
            let grid = BoardGrid(rows: n, columns: n, style: .intersections, size: proxy.size)
            let indices = 0..<(n * n)
            let pieces = indices.compactMap { index -> YashiPiece? in
                guard let dark = black(region.point(at: index)) else { return nil }
                let center = grid.center(.init(row: index / n, column: index % n))
                return YashiPiece(.stone(black: dark), center, grid.step, ghost: marked(region.point(at: index)))
            }
            ZStack {
                if !free {
                    YashiRegionSurface(region: region, grid: grid, goban: goban)
                        .allowsHitTesting(false).accessibilityHidden(true)
                }
                YashiRelief(pieces: pieces, goban: goban)
                ForEach(indices, id: \.self) { i in
                    let p = region.point(at: i)
                    let local = BoardPoint(row: i / n, column: i % n)
                    let b = grid.hitTarget(local)
                    let center = grid.center(local)
                    let accepts = enabled && phase == .active && legal(p)
                    Button {
                        if accepts { select(p) }
                    } label: {
                        Color.clear.frame(width: b.width, height: b.height).contentShape(Rectangle())
                    }
                    .buttonStyle(YashiPointStyle()).disabled(!accepts)
                    .accessibilityIdentifier("precision-\(p.row)-\(p.column)")
                    .accessibilityLabel(Text("第 \(p.row + 1) 行，第 \(p.column + 1) 列"))
                    .accessibilityValue(value(p))
                    .accessibilityAddTraits(marked(p) ? .isSelected : [])
                    .overlay {
                        if marked(p) {
                            Image(systemName: "xmark").font(.system(size: grid.step * 0.5, weight: .bold))
                                .foregroundStyle(.red)
                                .offset(x: center.x - b.midX, y: center.y - b.midY)
                                .offset(z: free ? 0 : grid.step * 0.31)
                                .accessibilityHidden(true).allowsHitTesting(false)
                        }
                    }
                    .offset(z: free && black(p) != nil ? grid.step * YashiPiece.goScoringHeight : 0)
                    .position(x: b.midX, y: b.midY)
                }
            }
        }.environment(\.layoutDirection, .leftToRight)
    }

    private func value(_ point: BoardPoint) -> Text {
        guard let dark = black(point) else { return Text("空位") }
        if marked(point) { return dark ? Text("黑方死子") : Text("白方死子") }
        return dark ? Text("黑子") : Text("白子")
    }

}

struct YashiRegionSurface: View {
    let region: YashiRegion
    let grid: BoardGrid
    let goban: Bool
    @Environment(\.yashiBearing) private var bearing

    var body: some View {
        if goban { GoWood() }
        else { YashiGrain(radius: grid.step * 0.18) }
        lines
    }

    private var lines: some View {
        Canvas { context, size in
            let ink = Color(red: 0.22, green: 0.12, blue: 0.05)
            let step = grid.step
            var lines = Path()
            for i in 0..<region.count {
                let pos = grid.inset + step * CGFloat(i)
                let p = region.point(at: i * region.count + i)
                let row = Text(verbatim: String(p.row + 1)).font(.system(size: step * 0.225)).foregroundStyle(ink)
                let column = Text(verbatim: String(p.column + 1)).font(.system(size: step * 0.225)).foregroundStyle(ink)
                var side = context
                side.translateBy(x: step * 0.185, y: pos)
                side.rotate(by: .degrees(-bearing))
                side.draw(row, at: .zero)
                var top = context
                top.translateBy(x: pos, y: step * 0.185)
                top.rotate(by: .degrees(-bearing))
                top.draw(column, at: .zero)
                // Lines continue to the edge on sides where the board continues.
                lines.move(to: .init(x: region.column == 0 ? grid.inset : step * 0.33, y: pos))
                lines.addLine(to: .init(x: size.width - (region.column + region.count == region.side ? grid.inset : 0), y: pos))
                lines.move(to: .init(x: pos, y: region.row == 0 ? grid.inset : step * 0.33))
                lines.addLine(to: .init(x: pos, y: size.height - (region.row + region.count == region.side ? grid.inset : 0)))
            }
            context.stroke(lines, with: .color(ink), lineWidth: max(1.5, step * 0.022))
        }
    }
}
