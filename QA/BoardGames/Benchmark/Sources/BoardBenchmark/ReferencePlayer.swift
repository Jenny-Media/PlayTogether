import ChessCore
import Foundation
import GoCore
import GomokuCore
import XiangqiCore

protocol CoordinateMove {
    var uci: String { get }
}

private func square(_ file: Int, _ rank: Int) -> String {
    "\(Character(UnicodeScalar(97 + file)!))\(rank)"
}

extension ChessMove: CoordinateMove {
    var uci: String {
        let suffix = promotion.map { $0 == .knight ? "n" : String($0.rawValue.prefix(1)) } ?? ""
        return square(from.column, 8 - from.row) + square(to.column, 8 - to.row) + suffix
    }
}

extension XiangqiMove: CoordinateMove {
    var uci: String {
        // Fairy-Stockfish's UCI variant uses ranks 1 through 10.
        square(from.column, 10 - from.row) + square(to.column, 10 - to.row)
    }
}

final class ReferencePlayer {
    private let options: ExternalOptions
    private let pipe: EngineProcess
    private var synced = 0
    private(set) var name = ""

    init(_ options: ExternalOptions) throws {
        self.options = options
        switch options.engine {
        case .stockfish, .fairy:
            pipe = try EngineProcess(options.binary)
            try configureUCI()
        case .rapfi:
            // Rapfi also searches the launch and binary directories for third-party weights.
            let locations = [URL(fileURLWithPath: "config.toml"),
                             options.binary.resolvingSymlinksInPath().deletingLastPathComponent()
                                .appendingPathComponent("config.toml")]
            guard !locations.contains(where: { FileManager.default.fileExists(atPath: $0.path) }) else {
                throw Failure("Rapfi requires an isolated binary without config.toml")
            }
            pipe = try EngineProcess(options.binary, exitCommand: "END")
            try pipe.send("ABOUT")
            let reply = try pipe.read { !$0.hasPrefix("MESSAGE") }
            guard let id = reply.last, options.engine.accepts(name: id) else { throw Failure("Expected Rapfi") }
            name = id
        case .katago:
            guard let network = options.network else { throw Failure("Expected Go network") }
            // The search seed alone leaves the network free to choose a new symmetry per evaluation.
            let config = "logAllGTPCommunication=false,logSearchInfo=false,numSearchThreads=1,maxVisits=\(options.budget),"
                + "allowResignation=false,ponderingEnabled=false,logToStderr=false,rules=tromp-taylor,"
                + "nnCacheSizePowerOfTwo=16,startupPrintMessageToStderr=false,searchRandSeed=BoardBenchmark,"
                + "nnRandomize=false,nnRandSeed=BoardBenchmark"
            pipe = try EngineProcess(options.binary, arguments: [
                "gtp", "-model", network.path, "-config", "/dev/null", "-override-config", config
            ])
            guard try gtp("name") == "KataGo" else { throw Failure("Expected KataGo") }
            name = try "KataGo " + gtp("version")
            guard options.engine.accepts(name: name) else { throw Failure("Missing KataGo version") }
            try gtp("boardsize \(options.game.goSize.rawValue)")
            try gtp(#"kata-set-rules {"ko":"POSITIONAL","scoring":"AREA","tax":"NONE","suicide":false}"#)
            try gtp("komi \(GoScore.komi)")
        }
    }

    func finish() throws { try pipe.finish() }

    func newGame() throws {
        switch options.engine {
        case .stockfish, .fairy:
            try pipe.send("ucinewgame")
            try pipe.send("isready")
            _ = try pipe.read { $0 == "readyok" }
        case .rapfi:
            try pipe.send("START \(GomokuGame.size)")
            let response = try pipe.read { !$0.hasPrefix("MESSAGE") }
            guard response.last == "OK" else { throw Failure("Rapfi did not start") }
            try pipe.send("INFO rule 0\nINFO thread_num 1\nINFO pondering 0\nINFO max_node \(options.budget)\nYXHASHCLEAR")
            _ = try pipe.read { $0 == "MESSAGE Transposition table cleared." }
        case .katago:
            try gtp("clear_board")
            synced = 0
        }
    }

    private func configureUCI() throws {
        try pipe.send("uci")
        let reply = try pipe.read { $0 == "uciok" }
        let fairy = options.engine == .fairy
        let expected = fairy ? "Fairy-Stockfish" : "Stockfish"
        let prefix = "id name "
        guard let id = reply.first(where: { $0.hasPrefix(prefix) }),
              options.engine.accepts(name: String(id.dropFirst(prefix.count))),
              let skill = options.skill, reply.contains(where: { $0.hasPrefix("option name Skill Level ") })
        else { throw Failure("Expected \(expected) with Skill Level support") }
        name = String(id.dropFirst(prefix.count))
        if fairy {
            let variant = options.game.rawValue
            guard let modes = reply.first(where: { $0.hasPrefix("option name UCI_Variant ") }),
                  modes.split(separator: " ").contains(Substring(variant)) else {
                throw Failure("Missing UCI variant \(variant)")
            }
            try pipe.send("setoption name UCI_Variant value \(variant)")
            try pipe.send("setoption name Use NNUE value \(options.network != nil)")
            if let network = options.network { try pipe.send("setoption name EvalFile value \(network.path)") }
        }
        try pipe.send("setoption name Threads value 1")
        try pipe.send("setoption name Hash value 16")
        let value = fairy ? String(skill) : String(Int(skill))
        try pipe.send("setoption name Skill Level value \(value)")
    }

    func choose<M: CoordinateMove>(history: [M], legal: [M]) throws -> M {
        try pipe.send("position startpos moves " + history.map(\.uci).joined(separator: " "))
        try pipe.send("go nodes \(options.budget)")
        let reply = try pipe.read { $0.hasPrefix("bestmove ") }
        if options.engine == .fairy {
            let evaluation = options.network.map { "NNUE evaluation using \($0.path) enabled" } ?? "classical evaluation enabled"
            guard reply.contains("info string " + evaluation) else { throw Failure("Missing confirmation of \(evaluation)") }
        } else if !reply.contains(where: { $0.hasPrefix("info string NNUE evaluation using ") }) {
            throw Failure("Stockfish did not confirm NNUE")
        }
        let fields = reply.last?.split(separator: " ") ?? []
        guard fields.count >= 2, let move = legal.first(where: { $0.uci == fields[1] }) else {
            throw Failure("Invalid UCI move \(reply.last ?? "")")
        }
        return move
    }

    func choose(_ game: GomokuGame) throws -> GomokuPoint {
        // Gomocup BOARD uses x,y relative to the engine, independently of its color.
        let stones = game.moves.enumerated().map { index, point in
            "\(point.column),\(point.row),\(index % 2 == game.moves.count % 2 ? 1 : 2)"
        }
        try pipe.send("BOARD\n" + stones.joined(separator: "\n") + "\nDONE")
        let reply = try pipe.read { !$0.hasPrefix("MESSAGE") && !$0.hasPrefix("DEBUG") }
        let xy = reply.last?.split(separator: ",", omittingEmptySubsequences: false) ?? []
        guard xy.count == 2, let x = Int(xy[0]), let y = Int(xy[1]) else {
            throw Failure("Invalid Gomocup move \(reply.last ?? "")")
        }
        return GomokuPoint(row: y, column: x)
    }

    @discardableResult
    private func gtp(_ command: String) throws -> String {
        try pipe.send(command)
        let reply = try pipe.read { $0.isEmpty }
        guard reply.count == 2, let line = reply.first, line.hasPrefix("=") else {
            throw Failure("GTP \(command) failed \(reply.first ?? "")")
        }
        return String(line.dropFirst()).trimmingCharacters(in: .whitespaces)
    }

    func choose(_ game: GoGame) throws -> GoMove {
        if game.scoring { return .accept }
        let size = game.size.rawValue
        // genmove already played the engine's previous move. Forward only the opening and new Swift moves.
        for index in synced..<game.moves.count {
            let vertex = try Self.vertex(game.moves[index], size: size)
            try gtp("play \(index.isMultiple(of: 2) ? "B" : "W") \(vertex)")
        }
        let reply = try gtp("genmove \(game.turn == .black ? "B" : "W")")
        synced = game.moves.count + 1
        return try Self.goMove(reply, size: size)
    }

    private static let files = Array("ABCDEFGHJKLMNOPQRST")
    static func vertex(_ move: GoMove, size: Int) throws -> String {
        if move == .pass { return "pass" }
        guard case let .place(p) = move, (0..<(size * size)).contains(p) else { throw Failure("Invalid Go move") }
        return "\(files[p % size])\(size - p / size)"
    }

    static func goMove(_ vertex: String, size: Int) throws -> GoMove {
        if vertex.lowercased() == "pass" { return .pass }
        guard let letter = vertex.uppercased().first, let x = files.firstIndex(of: letter), x < size,
              let y = Int(vertex.dropFirst()), (1...size).contains(y) else { throw Failure("Invalid GTP move \(vertex)") }
        return .place((size - y) * size + x)
    }
}
