import BoardKit
import ChessCore
import GoCore
import GomokuCore
import XCTest
import XiangqiCore
@testable import BoardBenchmark

final class ExternalTests: XCTestCase {
    private var directory: URL!
    private var script: URL { directory.appendingPathComponent("engine with spaces") }
    private var output: URL { directory.appendingPathComponent("run") }

    override func setUpWithError() throws {
        directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: false)
    }

    override func tearDownWithError() throws {
        try FileManager.default.removeItem(at: directory)
    }

    private func fixture(_ commands: String) throws {
        try ("#!/bin/sh\nset -eu\n" + commands + "\n").write(to: script, atomically: true, encoding: .utf8)
        try FileManager.default.setAttributes([.posixPermissions: 0o700], ofItemAtPath: script.path)
    }

    private func options(_ engine: String, _ game: String, _ extra: [String] = []) throws -> ExternalOptions {
        try ExternalOptions(["--binary", script.path, "--engine", engine, "--game", game,
                             "--output", output.path, "--pairs", "1"] + extra)
    }

    func testSupportedProfilesAndBudgetValidation() throws {
        let all = try options("fairy", "xiangqi", ["--skill", "0.3"])
        XCTAssertEqual(all.skill, 0.3)
        XCTAssertEqual(all.levels, BoardDifficulty.allCases)
        XCTAssertEqual(try options("rapfi", "gomoku", ["--level", "expert"]).levels, [.expert])
        XCTAssertThrowsError(try options("stockfish", "xiangqi"))
        XCTAssertThrowsError(try options("pikafish", "xiangqi"))
        XCTAssertThrowsError(try options("katago", "go13"))
        XCTAssertThrowsError(try options("rapfi", "star6"))
        XCTAssertThrowsError(try options("fairy", "open"))
        for args in [["--pairs", "2"], ["--skip", "-1"], ["--nodes", "0"], ["--visits", "1"],
                     ["--level", "all4"], ["--skill", "nan"], ["--skill", "0.3"], ["--check-target"],
                     ["--network", "/tmp/example"], ["--binary", "second"]] {
            XCTAssertThrowsError(try options("stockfish", "chess", args))
        }
        XCTAssertThrowsError(try options("fairy", "chess", ["--network", "net\nquit"]))
    }

    // White wins by komi in both seats. Invalid controls keep the same outcomes
    // so the aggregate score checks alone cannot detect the mismatch.
    private func save(_ game: Mode, skip: Int, total: Int, visits: Int = 2,
                      binary: String = String(repeating: "c", count: 64),
                      native: String? = String(repeating: "a", count: 64),
                      final: ((GoGame) throws -> GoGame)? = nil) throws -> String {
        let folder = directory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: false)
        var log = Data()
        let encoder = JSONEncoder()
        let starts = try game.openings(pairs: total, skip: skip) { try $0.go(game.goSize) }
        var pairs = [Pair]()
        for (seed, start) in starts {
            let end = try final?(start) ?? finish(start)
            XCTAssertEqual(end.winner, .white)
            for seat in 0...1 {
                let row = ExternalReplay(game: game, seed: seed, level: .ultimate, nativeSeat: seat,
                                         result: seat == 0 ? .loss : .win, initial: start, final: end)
                log.append(try encoder.encode(row))
                log.append(10)
            }
            pairs.append(Pair(seed: seed, higherFirst: .loss, higherSecond: .win))
        }
        let score = ExternalScore(level: .ultimate, pairs: pairs, native: [], engine: [])
        let report = ExternalReport(game: game, engine: .katago, name: "KataGo 1.19.0+g170-b6c96-s175M",
                                    binarySHA256: binary, networkSHA256: ExternalOptions.goNetworkHash,
                                    threads: 1, pairs: total, skip: skip, nodes: nil, visits: visits,
                                    skill: nil, nnRandomize: false, scores: [score],
                                    nativeSHA256: native, replaySHA256: native == nil ? nil : ExternalOptions.checksum(log))
        try encoder.encode(report).write(to: folder.appendingPathComponent("scores.json"))
        try log.write(to: folder.appendingPathComponent("replays.jsonl"))
        return folder.path
    }

    private func finish(_ start: GoGame, extra: [GoMove] = []) throws -> GoGame {
        var game = start
        for move in extra + [.pass, .pass, .accept, .accept] {
            XCTAssertTrue(game.play(move, by: try XCTUnwrap(game.turn)))
        }
        return game
    }

    func testGoTargetsCheckCompletePairsAndReferenceSettings() throws {
        let a = try save(.go9, skip: 0, total: 16)
        let b = try save(.go9, skip: 16, total: 16)
        let result = try ExternalReport.checkGo([b, a])
        XCTAssertFalse(result.passed)
        XCTAssertTrue(result.summary.contains("target 75%"))
        XCTAssertThrowsError(try ExternalReport.checkGo([a]))
        XCTAssertThrowsError(try ExternalReport.checkGo([a, a]))
        XCTAssertThrowsError(try ExternalReport.checkGo([a, save(.go9, skip: 17, total: 16)]))
        XCTAssertThrowsError(try ExternalReport.checkGo([a, save(.go9, skip: 16, total: 16, visits: 4)]))
        XCTAssertThrowsError(try ExternalReport.checkGo([a, save(.go13, skip: 16, total: 16)]))
    }

    func testReportsRejectInvalidEngineIdentityEvenForMatchingBatchesAndLegacy() throws {
        for hash in ["", String(repeating: "0", count: 63), String(repeating: "0", count: 65),
                     String(repeating: "z", count: 64), String(repeating: "A", count: 64)] {
            let runs = try [0, 16].map { try save(.go9, skip: $0, total: 16, binary: hash) }
            XCTAssertThrowsError(try ExternalReport.csv(runs))
            XCTAssertThrowsError(try ExternalReport.checkGo(runs))
        }
        let legacy = try save(.go9, skip: 0, total: 32, binary: "", native: nil)
        XCTAssertThrowsError(try ExternalReport.checkGo([legacy], allowLegacy: true))
        XCTAssertThrowsError(try ExternalReport.csv([legacy], allowLegacy: true))
    }

    func testGoEvidenceRequiresMatchingBuildAndReplayBytes() throws {
        let first = try save(.go9, skip: 0, total: 16)
        let second = try save(.go9, skip: 16, total: 16, native: String(repeating: "b", count: 64))
        XCTAssertThrowsError(try ExternalReport.checkGo([first, second])) { error in
            XCTAssertTrue(String(describing: error).contains("different native"))
        }
        // CSV lists independent runs without pooling, identifying both builds.
        let rows = try ExternalReport.csv([first, second])
        XCTAssertTrue(rows.contains(String(repeating: "a", count: 64)))
        XCTAssertTrue(rows.contains(String(repeating: "b", count: 64)))

        // A legal log with the same openings, seats and scores but different plays.
        let other = try save(.go9, skip: 0, total: 16) { start in
            var game = start
            let p = try XCTUnwrap(game.stones.indices.first(where: game.canPlace))
            XCTAssertTrue(game.play(.place(p), by: .black))
            return try self.finish(game)
        }
        _ = try ExternalReport.csv([other])
        let log = "replays.jsonl"
        try Data(contentsOf: URL(fileURLWithPath: other).appendingPathComponent(log))
            .write(to: URL(fileURLWithPath: first).appendingPathComponent(log))
        XCTAssertThrowsError(try ExternalReport.csv([first], allowLegacy: true)) { error in
            XCTAssertTrue(String(describing: error).contains("Replay SHA-256"))
        }
        XCTAssertThrowsError(try ExternalReport.checkGo([first, save(.go9, skip: 16, total: 16)]))
    }

    func testChessReportsRequireNamesMatchingTheEngineEvenForLegacyRuns() throws {
        // No network and integer skill are legal for both UCI opponents.
        // Use a complete pair so only the identity distinguishes these cases.
        try FileManager.default.createDirectory(at: output, withIntermediateDirectories: false)
        var generator = Generator(seed: 1)
        let start = try generator.chess().position
        let end = try playGame(start, context: "Chess report", turn: \.turn,
                               play: { $0.play($1, by: $2) }, choose: { game, _ in game.legalMoves.first })
        let white: Result = end.winner.map { $0 == .white ? .win : .loss } ?? .draw
        let black: Result = end.winner.map { $0 == .black ? .win : .loss } ?? .draw
        let pair = Pair(seed: 1, higherFirst: white, higherSecond: black)
        let score = ExternalScore(level: .hard, pairs: [pair], native: [], engine: [])
        let encoder = JSONEncoder()
        var log = Data()
        for seat in 0...1 {
            let replay = ExternalReplay(game: .chess, seed: 1, level: .hard, nativeSeat: seat,
                                        result: seat == 0 ? white : black, initial: start, final: end)
            log.append(try encoder.encode(replay))
            log.append(10)
        }
        try log.write(to: output.appendingPathComponent("replays.jsonl"))
        for legacy in [false, true] {
            for engine in [ReferenceEngine.stockfish, .fairy] {
                func rows(name: String) throws -> String {
                    let report = ExternalReport(game: .chess, engine: engine, name: name,
                                                binarySHA256: String(repeating: "d", count: 64), networkSHA256: nil,
                                                threads: 1, pairs: 1, skip: 0, nodes: 1000, visits: nil,
                                                skill: 0, nnRandomize: nil, scores: [score],
                                                nativeSHA256: legacy ? nil : String(repeating: "b", count: 64),
                                                replaySHA256: legacy ? nil : ExternalOptions.checksum(log))
                    try encoder.encode(report).write(to: output.appendingPathComponent("scores.json"))
                    return try ExternalReport.csv([output.path], allowLegacy: legacy)
                }
                let stockfish = "Stockfish 19", fairy = "Fairy-Stockfish fixture"
                XCTAssertTrue(try rows(name: engine == .stockfish ? stockfish : fairy).contains("chess,\(engine.rawValue),"))
                XCTAssertThrowsError(try rows(name: engine == .stockfish ? fairy : stockfish))
            }
        }
        XCTAssertFalse(ReferenceEngine.rapfi.accepts(name: "Fairy-Stockfish fixture"))
        XCTAssertFalse(ReferenceEngine.fairy.accepts(name: "Fairy-Stockfish \nStockfish 19"))
    }

    func testGoReportRejectsInvalidSettingsButAllowsHistoricalSymmetryDefaults() throws {
        let run = try save(.go9, skip: 0, total: 32)
        let file = URL(fileURLWithPath: run).appendingPathComponent("scores.json")
        let original = try XCTUnwrap(JSONSerialization.jsonObject(with: Data(contentsOf: file)) as? [String: Any])
        let changes: [[String: Any]] = [
            ["name": "Stockfish 19"], ["name": "KataGo "],
            ["networkSHA256": "old,archive"], ["networkSHA256": NSNull()],
            ["networkSHA256": try XCTUnwrap(ExternalOptions.networkHash(for: .chess))],
            ["threads": 2], ["visits": 0], ["visits": 100_001], ["nodes": 100],
            ["skill": 20], ["nnRandomize": true], ["nnRandomize": NSNull()]
        ]
        for change in changes {
            let altered = original.merging(change) { _, new in new }
            try JSONSerialization.data(withJSONObject: altered).write(to: file)
            XCTAssertThrowsError(try ExternalReport.csv([run]), "\(change)")
            XCTAssertThrowsError(try ExternalReport.checkGo([run]), "\(change)")
        }
        var legacy = original
        for key in ["nnRandomize", "nativeSHA256", "replaySHA256"] { legacy[key] = nil }
        try JSONSerialization.data(withJSONObject: legacy).write(to: file)
        XCTAssertTrue(try ExternalReport.csv([run], allowLegacy: true).contains("legacy-unverified"))
        XCTAssertThrowsError(try ExternalReport.checkGo([run], allowLegacy: true))
    }

    func testLegacyRunsRequireExplicitSingleFolderInspection() throws {
        let old = try save(.go9, skip: 0, total: 32, native: nil)
        let more = try save(.go9, skip: 32, total: 16, native: nil)
        let current = try save(.go9, skip: 32, total: 16)
        XCTAssertThrowsError(try ExternalReport.checkGo([old]))
        XCTAssertThrowsError(try ExternalReport.csv([old]))
        XCTAssertTrue(try ExternalReport.csv([old], allowLegacy: true).contains("legacy-unverified"))
        XCTAssertTrue(try ExternalReport.checkGo([old], allowLegacy: true).summary.contains("legacy-unverified"))
        for other in [more, current] {
            XCTAssertThrowsError(try ExternalReport.checkGo([old, other], allowLegacy: true))
            XCTAssertThrowsError(try ExternalReport.csv([old, other], allowLegacy: true))
        }
    }

    func testReportsVerifyDeclaredRangeEvenWhenAllScoresMatch() throws {
        let a = try save(.go9, skip: 3, total: 16)
        let b = try save(.go9, skip: 19, total: 16)
        let other = try save(.go9, skip: 20, total: 16)
        XCTAssertEqual(try ExternalReport.csv([b, a, b]).split(separator: "\n").count, 4)
        let log = "replays.jsonl"
        try Data(contentsOf: URL(fileURLWithPath: other).appendingPathComponent(log))
            .write(to: URL(fileURLWithPath: b).appendingPathComponent(log))
        XCTAssertThrowsError(try ExternalReport.csv([b]))
        XCTAssertThrowsError(try ExternalReport.checkGo([b, a]))
    }

    func testReportsRejectUnsupportedGoHistoriesWithValidScores() throws {
        let rest = try save(.go9, skip: 1, total: 31)
        func reject(line: UInt = #line, _ final: @escaping (GoGame) throws -> GoGame) throws {
            let first = try save(.go9, skip: 0, total: 1, final: final)
            XCTAssertThrowsError(try ExternalReport.csv([first]), line: line)
            XCTAssertThrowsError(try ExternalReport.checkGo([first, rest]), line: line)
        }
        try reject { start in
            var end = start
            XCTAssertTrue(end.resign(.black))
            return end
        }
        try reject { start in
            var end = start
            XCTAssertTrue(end.play(.pass, by: .black))
            XCTAssertTrue(end.resign(.black))
            return end
        }
        try reject { start in
            try self.finish(GoGame(size: .thirteen), extra: start.moves)
        }
        try reject { start in
            let data = try JSONEncoder().encode(self.finish(start))
            var save = try XCTUnwrap(JSONSerialization.jsonObject(with: data) as? [String: Any])
            save["blackSeat"] = 1
            return try JSONDecoder().decode(GoGame.self, from: JSONSerialization.data(withJSONObject: save))
        }
        try reject { try self.finish($0, extra: [.pass, .pass, .resume]) }
        try reject { start in
            var end = start
            let point = try XCTUnwrap(start.stones.firstIndex(of: .black))
            for move in [GoMove.pass, .pass, .mark(point), .mark(point), .accept, .accept] {
                XCTAssertTrue(end.play(move, by: try XCTUnwrap(end.turn)))
            }
            return end
        }
    }

    func testReportsRejectResignationsAndAgreedDrawsAfterLegalMoves() throws {
        try FileManager.default.createDirectory(at: output, withIntermediateDirectories: false)
        let encoder = JSONEncoder()
        func reject<Game: Codable>(_ mode: Mode, _ start: Game, _ end: Game, draw: Bool = false,
                                   line: UInt = #line) throws {
            let pair = Pair(seed: 1, higherFirst: draw ? .draw : .loss, higherSecond: draw ? .draw : .win)
            let score = ExternalScore(level: .hard, pairs: [pair], native: [], engine: [])
            var log = Data()
            for seat in 0...1 {
                let row = ExternalReplay(game: mode, seed: 1, level: .hard, nativeSeat: seat,
                                         result: seat == 0 ? pair.higherFirst : pair.higherSecond,
                                         initial: start, final: end)
                log.append(try encoder.encode(row))
                log.append(10)
            }
            let name = mode == .gomoku ? #"name="Rapfi", version="fixture""# : "Fairy-Stockfish fixture"
            let report = ExternalReport(game: mode, engine: mode == .gomoku ? .rapfi : .fairy, name: name,
                                        binarySHA256: String(repeating: "d", count: 64), networkSHA256: nil,
                                        threads: 1, pairs: 1, skip: 0,
                                        nodes: 100, visits: nil, skill: mode == .gomoku ? nil : 20,
                                        nnRandomize: nil, scores: [score],
                                        nativeSHA256: String(repeating: "a", count: 64),
                                        replaySHA256: ExternalOptions.checksum(log))
            try encoder.encode(report).write(to: output.appendingPathComponent("scores.json"))
            try log.write(to: output.appendingPathComponent("replays.jsonl"))
            XCTAssertThrowsError(try ExternalReport.csv([output.path]), line: line) { error in
                XCTAssertTrue(String(describing: error).contains("game history"), line: line)
            }
        }
        var generator = Generator(seed: 1)
        let chess = try generator.chess().position
        var c = chess
        XCTAssertTrue(c.play(try XCTUnwrap(c.legalMoves.first), by: .white))
        var cDraw = c
        XCTAssertTrue(cDraw.agreeDraw())
        try reject(.chess, chess, cDraw, draw: true)
        XCTAssertTrue(c.resign(.white))
        try reject(.chess, chess, c)

        generator = Generator(seed: 1)
        let xiangqi = try generator.xiangqi().position
        var x = xiangqi
        XCTAssertTrue(x.play(try XCTUnwrap(x.legalMoves.first), by: .red))
        var xDraw = x
        XCTAssertTrue(xDraw.agreeDraw())
        try reject(.xiangqi, xiangqi, xDraw, draw: true)
        XCTAssertTrue(x.resign(.red))
        try reject(.xiangqi, xiangqi, x)

        generator = Generator(seed: 1)
        let gomoku = try generator.gomoku().position
        var g = gomoku
        XCTAssertTrue(g.place(.init(row: 0, column: 0), by: .black))
        XCTAssertTrue(g.resign(.black))
        try reject(.gomoku, gomoku, g)
    }

    func testGoComparisonsRequireNativeWeightsInTheBenchmarkBundle() throws {
        XCTAssertTrue(GoGame.hasUltimateEvaluator)
        // An empty package and a truncated network must fail even when a
        // working evaluator is cached in the test process.
        XCTAssertThrowsError(try NativeGoModel.require(in: directory))
        let resources = directory.appendingPathComponent("GoCore_GoCore.bundle/Contents/Resources")
        try FileManager.default.createDirectory(at: resources, withIntermediateDirectories: true)
        XCTAssertThrowsError(try NativeGoModel.require(in: directory))
        try Data("truncated".utf8).write(to: resources.appendingPathComponent("g170e-b10c128.bin"))
        XCTAssertThrowsError(try NativeGoModel.require(in: directory))
    }

    func testUnapprovedWeightsFailBeforeLaunch() throws {
        try fixture("touch \"$0.started\"")
        for (engine, game) in [("katago", "go9"), ("fairy", "chess"), ("fairy", "xiangqi")] {
            let config = try options(engine, game, ["--network", script.path, "--level", "expert"])
            XCTAssertThrowsError(try config.run())
        }
        XCTAssertFalse(FileManager.default.fileExists(atPath: script.path + ".started"))
        XCTAssertFalse(FileManager.default.fileExists(atPath: output.path))
    }

    func testRapfiRejectsAutomaticConfiguration() throws {
        try fixture("touch \"$0.started\"")
        try Data().write(to: directory.appendingPathComponent("config.toml"))
        XCTAssertThrowsError(try ReferencePlayer(options("rapfi", "gomoku")))
        XCTAssertFalse(FileManager.default.fileExists(atPath: script.path + ".started"))
    }

    func testCoordinates() throws {
        for (kind, letter) in [(ChessKind.knight, "n"), (.queen, "q"), (.rook, "r"), (.bishop, "b")] {
            let move = ChessMove(from: .init(row: 1, column: 1), to: .init(row: 0, column: 0), promotion: kind)
            XCTAssertEqual(move.uci, "b7a8" + letter)
        }
        XCTAssertEqual(ChessMove(from: .init(row: 7, column: 4), to: .init(row: 7, column: 6)).uci, "e1g1")
        XCTAssertEqual(XiangqiMove(from: .init(row: 0, column: 8), to: .init(row: 9, column: 8)).uci, "i10i1")
        for n in [9, 13, 19] {
            for p in 0..<(n * n) {
                let vertex = try ReferencePlayer.vertex(.place(p), size: n)
                XCTAssertEqual(try ReferencePlayer.goMove(vertex, size: n), .place(p))
            }
        }
        XCTAssertEqual(try ReferencePlayer.vertex(.place(8), size: 9), "J9")
        XCTAssertEqual(try ReferencePlayer.goMove("t1", size: 19), .place(360))
        XCTAssertEqual(try ReferencePlayer.goMove("PASS", size: 9), .pass)
        for bad in ["I1", "K1", "J10", "A0", "resign", ""] {
            XCTAssertThrowsError(try ReferencePlayer.goMove(bad, size: 9))
        }
    }

    func testUCIRejectsIllegalMoveOrMissingEvaluation() throws {
        for response in ["info string classical evaluation enabled\\nbestmove e2e5", "bestmove e2e4"] {
            try fixture("""
            while read -r cmd; do
              case "$cmd" in
                uci) printf 'id name Fairy-Stockfish fixture\\noption name Skill Level type spin\\noption name UCI_Variant var chess\\nuciok\\n' ;;
                isready) echo readyok ;;
                'go nodes 1000') printf '\(response)\\n' ;;
                quit) exit 0 ;;
              esac
            done
            """)
            let player = try ReferencePlayer(options("fairy", "chess"))
            try player.newGame()
            let game = ChessGame()
            XCTAssertThrowsError(try player.choose(history: game.moves, legal: game.legalMoves))
            try player.finish()
        }
    }

    func testGTPForwardsHistoryOnceAndResets() throws {
        try fixture("""
        case "$*" in *nnRandomize=false*nnRandSeed=BoardBenchmark*) ;; *) exit 1 ;; esac
        while read -r cmd; do
          echo "$cmd" >> "$0.commands"
          case "$cmd" in
            name) printf '= KataGo\\n\\n' ;;
            version) printf '= fixture\\n\\n' ;;
            'genmove B') printf '= D4\\n\\n' ;;
            quit) exit 0 ;;
            *) printf '=\\n\\n' ;;
          esac
        done
        """)
        let player = try ReferencePlayer(options("katago", "go9", ["--network", "unused-fixture"]))
        for _ in 0..<2 {
            try player.newGame()
            var game = GoGame()
            let move = try player.choose(game)
            XCTAssertTrue(game.play(move, by: .black))
            XCTAssertTrue(game.play(.pass, by: .white))
            _ = try player.choose(game)
        }
        try player.finish()
        let log = try String(contentsOfFile: script.path + ".commands", encoding: .utf8)
        let commands = log.split(separator: "\n").filter { $0.hasPrefix("play") || $0.hasPrefix("genmove") || $0 == "clear_board" }
        XCTAssertEqual(commands, Array(repeating: ["clear_board", "genmove B", "play W pass", "genmove B"], count: 2).flatMap { $0 })
    }

    func testTransportBoundsAndUnexpectedExit() throws {
        try fixture("while read -r cmd; do [ \"$cmd\" != quit ] || exit 0; done")
        let quiet = try EngineProcess(script, timeoutMs: 100)
        try quiet.send("go")
        XCTAssertThrowsError(try quiet.read { _ in true })
        try quiet.finish()
        try fixture("echo partial; exit 1")
        let crash = try EngineProcess(script)
        XCTAssertThrowsError(try crash.read { $0 == "readyok" })
        XCTAssertThrowsError(try crash.finish())
    }

    func testGomocupUsesEngineRelativeStonesAndValidatesReplies() throws {
        try fixture("""
        while read -r cmd; do
          case "$cmd" in
            ABOUT) echo 'name="Rapfi", version="fixture"' ;;
            START*) echo OK ;;
            YXHASHCLEAR) echo 'MESSAGE Transposition table cleared.' ;;
            BOARD) read -r a; read -r b; read -r c; read -r d
                   [ "$a $b $c $d" = '5,3,2 7,6,1 9,10,2 DONE' ] || exit 1
                   echo '3,8' ;;
            END) exit 0 ;;
          esac
        done
        """)
        let player = try ReferencePlayer(options("rapfi", "gomoku"))
        try player.newGame()
        var game = GomokuGame()
        XCTAssertTrue(game.place(.init(row: 3, column: 5), by: .black))
        XCTAssertTrue(game.place(.init(row: 6, column: 7), by: .white))
        XCTAssertTrue(game.place(.init(row: 10, column: 9), by: .black))
        XCTAssertEqual(try player.choose(game), .init(row: 8, column: 3))
        try player.finish()
    }

    func testPairedRunAndReportRejectInconsistentEvidence() throws {
        // A tiny deterministic Gomocup fixture selects the first empty intersection.
        try fixture("""
        while read -r cmd; do
          case "$cmd" in
            ABOUT) echo 'name="Rapfi", version="fixture"' ;;
            START*) echo OK ;;
            YXHASHCLEAR) echo 'MESSAGE Transposition table cleared.' ;;
            BOARD) used=' '
                   while IFS=, read -r x y color; do
                     [ "$x" != DONE ] || break
                     used="$used$x,$y "
                   done
                   i=0
                   while true; do
                     xy="$((i % 15)),$((i / 15))"
                     case "$used" in *" $xy "*) i=$((i+1)) ;; *) echo "$xy"; break ;; esac
                   done ;;
            END) exit 0 ;;
          esac
        done
        """)
        let config = try options("rapfi", "gomoku", ["--skip", "3"])
        try config.run()
        XCTAssertThrowsError(try config.run())
        let csv = try ExternalReport.csv([output.path])
        XCTAssertEqual(csv.split(separator: "\n").count, config.levels.count + 1)
        for row in csv.split(separator: "\n") {
            XCTAssertEqual(row.split(separator: ",", omittingEmptySubsequences: false).count, 24)
        }
        let report = output.appendingPathComponent("scores.json")
        let saved = try Data(contentsOf: report)
        let original = try XCTUnwrap(JSONSerialization.jsonObject(with: saved) as? [String: Any])
        let changes: [[String: Any]] = [
            ["networkSHA256": "missing,network"], ["networkSHA256": ExternalOptions.goNetworkHash],
            ["threads": 24], ["nodes": 0], ["nodes": 10_000_001], ["nodes": NSNull(), "visits": 10],
            ["skill": 0], ["nnRandomize": false]
        ]
        for change in changes {
            let altered = original.merging(change) { _, new in new }
            try JSONSerialization.data(withJSONObject: altered).write(to: report)
            XCTAssertThrowsError(try ExternalReport.csv([output.path]), "\(change)")
        }
        try saved.write(to: report)
        let url = output.appendingPathComponent("replays.jsonl")
        let log = try String(contentsOf: url, encoding: .utf8)
        let rows = log.split(separator: "\n")
        XCTAssertEqual(rows.count, 2 * config.levels.count)
        for broken in [rows.dropLast().joined(separator: "\n"), log + log,
                       log.replacingOccurrences(of: "\"nativeSeat\":0", with: "\"nativeSeat\":1")] {
            try broken.write(to: url, atomically: true, encoding: .utf8)
            XCTAssertThrowsError(try ExternalReport.csv([output.path]))
        }
    }
}
