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

    func testGoTargetsCheckCompletePairsAndReferenceSettings() throws {
        // Both players pass in these fixtures. White wins by komi. Switch
        // the score for the tracked player by changing only the native seat.
        func save(_ game: Mode, skip: Int, total: Int, visits: Int = 2) throws -> String {
            let folder = directory.appendingPathComponent(UUID().uuidString)
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: false)
            var log = Data()
            let encoder = JSONEncoder()
            let starts = try game.openings(pairs: total, skip: skip) { try $0.go(game.goSize) }
            var pairs = [Pair]()
            for (seed, start) in starts {
                var end = start
                for move in [GoMove.pass, .pass, .accept, .accept] {
                    XCTAssertTrue(end.play(move, by: try XCTUnwrap(end.turn)))
                }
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
                                        binarySHA256: "fixture", networkSHA256: ExternalOptions.goNetworkHash,
                                        threads: 1, pairs: total, skip: skip, nodes: nil, visits: visits,
                                        skill: nil, nnRandomize: false, scores: [score])
            try encoder.encode(report).write(to: folder.appendingPathComponent("scores.json"))
            try log.write(to: folder.appendingPathComponent("replays.jsonl"))
            return folder.path
        }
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

    func testUnapprovedWeightsFailBeforeLaunch() throws {
        try fixture("touch \"$0.started\"")
        for (engine, game) in [("katago", "go9"), ("fairy", "chess"), ("fairy", "xiangqi")] {
            let config = try options(engine, game, ["--network", script.path])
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
