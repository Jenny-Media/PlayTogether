private let numerals = ["一", "二", "三", "四", "五", "六", "七", "八", "九"]

extension XiangqiSide {
    /// Files run right to left for the side reading its own edge.
    public func fileNumber(column: Int) -> Int {
        self == .red ? 9 - column : column + 1
    }

    public func fileLabel(column: Int) -> String {
        guard (0..<9).contains(column) else { return "" }
        return numeral(fileNumber(column: column))
    }

    fileprivate func numeral(_ number: Int) -> String {
        self == .red ? numerals[number - 1] : String(number)
    }
}

/// A display record derived from a played move. Never stored in a save or sent to a peer.
public struct XiangqiNotation: Sendable {
    public let piece: XiangqiPiece
    public let move: XiangqiMove
    private let prefix: Prefix?

    private enum Prefix: Sendable {
        case front, middle, rear, ordinal(Int)

        func chinese(traditional: Bool) -> String {
            switch self {
            case .front: "前"
            case .middle: "中"
            case .rear: traditional ? "後" : "后"
            case .ordinal(let index): numerals[index]
            }
        }

        var symbol: String {
            switch self {
            case .front: "+"
            case .middle: "."
            case .rear: "-"
            case .ordinal(let index): ["a", "b", "c", "d", "e"][index]
            }
        }
    }

    init?(move: XiangqiMove, position: XiangqiPosition) {
        guard let piece = position.piece(at: move.from) else { return nil }
        self.piece = piece
        self.move = move
        prefix = Self.disambiguate(piece, at: move.from, in: position)
    }

    private static func disambiguate(_ piece: XiangqiPiece, at source: XiangqiPoint,
                                     in position: XiangqiPosition) -> Prefix? {
        // For advisors and elephants the direction already determines the piece.
        guard piece.kind != .advisor, piece.kind != .elephant, piece.kind != .general else { return nil }
        func file(_ point: XiangqiPoint) -> Int { piece.side.fileNumber(column: point.column) }
        let peers = position.cells.indices.compactMap { index in
            position.cells[index] == piece ? XiangqiPoint(index: index) : nil
        }
        let stacks = Dictionary(grouping: peers, by: file).filter { $0.value.count > 1 }
        guard let stack = stacks[file(source)] else { return nil }
        let ahead = stack.filter { ($0.row - source.row) * piece.side.forward > 0 }.count
        if stacks.count == 1 && stack.count <= 3 {
            if ahead == 0 { return .front }
            return ahead == stack.count - 1 ? .rear : .middle
        }
        // Number only stacked soldiers, in ascending file order then front to back.
        let preceding = stacks.filter { $0.key < file(source) }.values.reduce(0) { $0 + $1.count }
        return .ordinal(preceding + ahead)
    }

    private var advance: Int { (move.to.row - move.from.row) * piece.side.forward }
    private var target: Int {
        move.from.column == move.to.column ? abs(advance) : piece.side.fileNumber(column: move.to.column)
    }

    public func chinese(traditional: Bool = false) -> String {
        let red = piece.side == .red
        let name = switch piece.kind {
        case .general: traditional ? (red ? "帥" : "將") : (red ? "帅" : "将")
        case .advisor: red ? "仕" : "士"
        case .elephant: red ? "相" : "象"
        case .horse: traditional ? "馬" : "马"
        case .chariot: traditional ? "車" : "车"
        case .cannon: traditional && !red ? "砲" : "炮"
        case .soldier: red ? "兵" : "卒"
        }
        let start = prefix.map { $0.chinese(traditional: traditional) + name }
            ?? name + piece.side.fileLabel(column: move.from.column)
        let direction = advance == 0 ? "平" : advance < 0 ? "退" : (traditional ? "進" : "进")
        return start + direction + piece.side.numeral(target)
    }

    public var international: String {
        let name = switch piece.kind {
        case .general: "K"
        case .advisor: "A"
        case .elephant: "E"
        case .horse: "H"
        case .chariot: "R"
        case .cannon: "C"
        case .soldier: "P"
        }
        let start = prefix?.symbol ?? String(piece.side.fileNumber(column: move.from.column))
        let direction = advance == 0 ? "." : advance < 0 ? "-" : "+"
        return name + start + direction + String(target)
    }
}
