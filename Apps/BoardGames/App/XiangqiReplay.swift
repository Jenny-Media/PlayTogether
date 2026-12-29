import GoCore
import BoardKit
import PlayTogetherUI
import SwiftUI
import XiangqiCore

extension XiangqiNotation {
    var displayText: String {
        switch GameLanguage.current {
        case .simplified: chinese()
        case .traditional: chinese(traditional: true)
        case .english, .spanish: international
        }
    }

    var spokenText: String {
        switch GameLanguage.current {
        case .simplified, .traditional:
            // 马二进三 and 马2进3 sound alike even though the numerals differ.
            let side = piece.side == .red ? GameLanguage.text("红方") : GameLanguage.text("黑方")
            return "\(side)，\(displayText)"
        case .english, .spanish:
            // VoiceOver can omit punctuation in C2.5 or H8+7. Read both
            // intersections from the mover's edge, regardless of the camera.
            var name = piece.name
            name.locale = GameLanguage.current.locale
            func address(_ point: XiangqiPoint) -> String {
                let file = piece.side.fileNumber(column: point.column)
                let rank = piece.side == .red ? 10 - point.row : point.row + 1
                return GameLanguage.text("第 \(file) 路，第 \(rank) 横线")
            }
            let route = GameLanguage.text("从 \(address(move.from)) 到 \(address(move.to))")
            return "\(String(localized: name)), \(route)"
        }
    }
}

struct XiangqiMoveLabel: View {
    let notation: XiangqiNotation

    var body: some View {
        Text(verbatim: notation.displayText)
            .accessibilityLabel(Text(verbatim: notation.spokenText))
    }
}

struct BoardHistory: Identifiable {
    let id = UUID()
    let position: BoardPosition
    let flipped: Bool
    let orientation: Int

    @MainActor @ViewBuilder var replay: some View {
        switch position {
        case .gomoku(let view):
            GomokuReplay(history: GomokuHistory(moves: view.board.moves, flipped: flipped))
        case .go(let match):
            GoReplay(game: match.board, flipped: flipped)
        case .chess(let match):
            ChessReplay(game: match.board, flipped: flipped)
        case .junqi(let view):
            JunqiReplay(view: view, flipped: flipped)
        case .star(let match):
            StarReplay(game: match.board, orientation: orientation)
        case .xiangqi(let match):
            XiangqiReplay(game: match.board, flipped: flipped)
        }
    }
}

private struct XiangqiReplay: View {
    let game: XiangqiGame
    @State private var replay: BoardReplay<XiangqiMove>
    @State private var flipped: Bool
    @Environment(\.dismiss) private var dismiss

    init(game: XiangqiGame, flipped: Bool) {
        self.game = game
        _flipped = State(initialValue: flipped)
        _replay = State(initialValue: BoardReplay(publicMoves: game.moves))
    }

    var body: some View {
        NavigationStack {
            VStack(spacing: 12) {
                XiangqiBoard(game: game.replay(through: replay.cursor), flipped: flipped,
                             allowsInput: false, selection: .constant(XiangqiSelection())) { _ in }
                    .frame(maxWidth: 640)
                ReplayControls(replay: $replay, previous: "上一手", next: "下一手") { count, _ in
                    VStack {
                        Text("第 \(count) 手").font(.headline)
                        if let notation = game.notation(at: count - 1) {
                            XiangqiMoveLabel(notation: notation).font(.subheadline)
                        }
                    }
                }
                .frame(maxWidth: 540)
            }
            .padding()
            .navigationTitle("复盘")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button { flipped.toggle() } label: {
                        Label("翻转棋盘", systemImage: "arrow.triangle.2.circlepath")
                    }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("关闭") { dismiss() }.accessibilityIdentifier("close-replay")
                }
            }
        }
    }
}
