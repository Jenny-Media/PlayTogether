import BoardKit
import Foundation
import FrozenFlip
import FrozenJunqi

// The reference is a separately compiled, unmodified host. Never give the
// current simulator access to its state when choosing the next transition.
struct Stream: RandomNumberGenerator {
    var seed: UInt64

    mutating func next() -> UInt64 {
        seed &+= 0x9e3779b97f4a7c15
        var z = seed
        z = (z ^ (z >> 30)) &* 0xbf58476d1ce4e5b9
        z = (z ^ (z >> 27)) &* 0x94d049bb133111eb
        return z ^ (z >> 31)
    }
}

func convert(_ move: FrozenJunqi.JunqiMove) -> JunqiMove {
    switch move {
    case .deploy(let ranks): return .deploy(ranks.map { JunqiRank(rawValue: $0.rawValue)! })
    case .flip(let point): return .flip(point)
    case .move(let from, let to): return .move(from: from, to: to)
    case .resign: return .resign
    }
}

func convert(_ result: FrozenJunqi.JunqiResult?) -> JunqiResult? {
    switch result {
    case nil: return nil
    case .win(let seat): return .win(seat)
    case .draw: return .draw
    }
}

func convert(_ event: FrozenJunqi.JunqiEvent?) -> JunqiEvent? {
    switch event {
    case nil: return nil
    case .deployed: return .deployed
    case .flipped(let p): return .flipped(p)
    case .resigned(let seat): return .resigned(seat)
    case .moved(let p, let t, let battle):
        return .moved(from: p, to: t, battle: battle.map { JunqiBattle(rawValue: $0.rawValue)! })
    }
}

func agrees(_ current: JunqiView, _ old: FrozenJunqi.JunqiView) -> Bool {
    guard current.variant.rawValue == old.variant.rawValue, current.viewer == old.viewer,
          current.startingSeat == old.startingSeat, current.deploying == old.deploying,
          current.turn == old.turn, current.result == convert(old.result),
          current.moveCount == old.moveCount, current.lastMove == convert(old.lastMove) else { return false }
    let pieces = old.pieces
    guard current.pieces.count == pieces.count else { return false }
    for i in pieces.indices {
        switch (current.pieces[i], pieces[i]) {
        case (nil, nil): continue
        case let (a?, b?) where a.owner == b.owner && a.rank?.rawValue == b.rank?.rawValue: continue
        default: return false
        }
    }
    return true
}

struct Failure: Error, CustomStringConvertible {
    let description: String
    init(_ message: String) { description = message }
}

struct Run {
    let mode: JunqiVariant
    var games = 0, plays = 0, battles = 0, flips = 0, flags = 0, draws = 0, decisions = 0
    var exactDecisions = 0
    var nanos = [UInt64]()

    mutating func game(seed: UInt64) throws {
        let start = games % mode.seatCount
        let reference = FrozenJunqi.JunqiVariant(rawValue: mode.rawValue)!
        let board = FrozenJunqi.JunqiBoard(variant: reference)
        var rng = Stream(seed: seed)
        var old = FrozenJunqi.JunqiGame(variant: reference, startingSeat: start, using: &rng)
        var repeatRNG = Stream(seed: seed)
        let deck = mode == .flip ? JunqiSimulator.flipArmy.shuffled(using: &repeatRNG) : []
        var sim = JunqiSimulator(variant: mode, startingSeat: start, deck: deck)!
        var host = JunqiGame(variant: mode, startingSeat: start, deck: deck)
        var armies = [[JunqiRank]]()
        let viewers: [Int?] = [nil] + (0..<mode.seatCount).map { $0 }
        func fail(_ message: String) -> Failure {
            Failure("\(mode) seed \(seed) start \(start) ply \(old.moveCount) \(message)")
        }
        func verify() throws {
            guard old.turn == sim.turn, old.moveCount == sim.moveCount, convert(old.result) == sim.result,
                  old.deploying == sim.deploying, host.turn == sim.turn, host.moveCount == sim.moveCount,
                  host.deploying == sim.deploying, host.result == sim.result else { throw fail("turn/result") }
            for viewer in viewers {
                let projection = sim.view(for: viewer)
                guard agrees(projection, old.view(for: viewer)), host.view(for: viewer) == projection else {
                    throw fail("projection \(String(describing: viewer))")
                }
            }
        }
        try verify()
        // Rotate the actor as well as the opener. Retry a probe on the next
        // deal if the current game finishes before its scheduled turn.
        let probe = decisions / BoardDifficulty.allCases.count
        let round = (6 * probe / mode.seatCount) * mode.seatCount
        let probePly = round + (probe + mode.seatCount - start) % mode.seatCount

        // Check a live save and guest records before terminal results can
        // hide a turn error, along with each complete record below.
        func verifyRecords() throws {
            let encode = JSONEncoder(), decode = JSONDecoder()
            func check<A: Encodable, B: Decodable & Equatable>(_ source: A, against expected: B,
                                                               _ record: String) throws {
                let copy: B
                do {
                    copy = try decode.decode(B.self, from: encode.encode(source))
                } catch {
                    throw fail("\(record) \(error)")
                }
                guard copy == expected else { throw fail("\(record) mismatch") }
            }
            try check(old, against: host, "save frozen to current")
            try check(host, against: old, "save current to frozen")
            for viewer in viewers {
                let who = viewer.map { "seat \($0)" } ?? "spectator"
                let v = sim.view(for: viewer), previous = old.view(for: viewer)
                try check(previous, against: v, "view \(who) frozen to current")
                try check(v, against: previous, "view \(who) current to frozen")
            }
        }
        while let s = old.turn {
            let action: FrozenJunqi.JunqiMove
            if old.deploying {
                guard sim.legalPlays.isEmpty else { throw fail("board move during deployment") }
                action = .deploy(board.deployment(for: s, using: &rng))
                if case .deploy(let ranks) = convert(action) { armies.append(ranks) }
            } else {
                let v = old.view(for: s)
                let current = host.view(for: s)
                var legal = [FrozenJunqi.JunqiMove]()
                var captures = [FrozenJunqi.JunqiMove]()
                for p in board.points {
                    let targets = v.targets(from: p)
                    guard current.canFlip(p) == v.canFlip(p), current.targets(from: p) == targets else {
                        throw fail("player actions at \(p)")
                    }
                    if v.canFlip(p) { legal.append(.flip(p)) }
                    for t in targets {
                        let m = FrozenJunqi.JunqiMove.move(from: p, to: t)
                        legal.append(m)
                        if v.pieces[t] != nil { captures.append(m) }
                    }
                }
                guard !legal.isEmpty, sim.legalPlays == legal.map(convert) else { throw fail("legal plays") }
                // Include both long, quiet games and capture-heavy endgames.
                let pool = games % 2 == 0 && !captures.isEmpty && rng.next() % 3 != 0 ? captures : legal
                action = pool.randomElement(using: &rng)!
                if probe < 20 && old.moveCount == probePly {
                    try verifyRecords()
                    let actor = sim.view(for: s)
                    guard actor.simulation(armies: armies, deck: deck) == sim else { throw fail("reconstruction") }
                    for level in BoardDifficulty.allCases {
                        // All five policies must return a legal move through the
                        // same player view as the host. Only unchanged policies
                        // are expected to choose the historical move.
                        guard let action = actor.computerMove(difficulty: level),
                              legal.contains(where: { convert($0) == action }) else {
                            throw fail("missing or illegal decision \(level)")
                        }
                        decisions += 1
                        guard level == .easy || level == .ultimate || (mode == .flip && level == .expert) else {
                            continue
                        }
                        guard let original = v.computerMove(difficulty: level) else {
                            throw fail("missing reference decision \(level)")
                        }
                        var expected = convert(original)
                        if mode == .flip && level == .ultimate {
                            // Give the corrected policy the same frozen projection, never the deck.
                            let data = try JSONEncoder().encode(v)
                            let view = try JSONDecoder().decode(FrozenFlip.JunqiView.self, from: data)
                            guard let decision = view.computerMove(difficulty: level) else {
                                throw fail("missing Flip Ultimate reference decision")
                            }
                            let corrected = try JSONDecoder().decode(JunqiMove.self, from: JSONEncoder().encode(decision))
                            if corrected != expected {
                                print("Flip Ultimate seed \(seed) ply \(probePly) changed from \(expected) to \(corrected)")
                            }
                            expected = corrected
                        }
                        guard action == expected else {
                            throw fail("decision \(level), expected \(expected)")
                        }
                        exactDecisions += 1
                    }
                }
            }
            let move = convert(action)
            guard old.play(action, by: s) else { throw fail("frozen host rejected \(move)") }
            // Time a copied child, including copy-on-write, excluding move generation and checks.
            var child = sim
            let begin = DispatchTime.now().uptimeNanoseconds
            let accepted = child.play(move, by: s)
            let elapsed = DispatchTime.now().uptimeNanoseconds - begin
            guard accepted, host.play(move, by: s), sim.turn == s else { throw fail("apply \(move)") }
            sim = child
            try verify()
            switch sim.view(for: nil).lastMove {
            case .deployed: continue
            case .flipped: flips += 1
            case .moved(_, _, let battle):
                if battle != nil { battles += 1 }
                if battle == .flagCaptured { flags += 1 }
            default: throw fail("unexpected event")
            }
            nanos.append(elapsed)
            plays += 1
        }
        guard sim.legalPlays.isEmpty, sim.result != nil else { throw fail("termination") }
        if sim.result == .draw { draws += 1 }

        try verifyRecords()
        games += 1
    }

    mutating func check() throws {
        let firstSeed: Int
        switch mode {
        case .flip: firstSeed = 100_001
        case .hidden: firstSeed = 110_001
        case .open: firstSeed = 120_001
        case .teamHidden: firstSeed = 130_001
        case .teamOpen: firstSeed = 140_001
        }
        while plays < 100_000 { try game(seed: UInt64(firstSeed + games)) }
        guard battles > 0, flags > 0, draws > 0, games > flags + draws,
              decisions == 20 * BoardDifficulty.allCases.count, exactDecisions == (mode == .flip ? 60 : 40),
              mode != .flip || flips > 0 else {
            throw Failure("Missing coverage for \(mode)")
        }
        nanos.sort()
        print(mode.rawValue, "games", games, "plays", plays, "battles", battles, "flips", flips,
              "flags", flags, "immobilizations", games - flags - draws, "draws", draws, "decisions", decisions,
              "frozen matches", exactDecisions,
              "branch ns p50", nanos[nanos.count / 2], "p95", nanos[nanos.count * 95 / 100])
    }
}

do {
    let args = CommandLine.arguments
    if args.count == 2 && args[1] == "--information" {
        var runs = [InformationRun(.hidden, firstSeed: 150_001),
                    InformationRun(.teamHidden, firstSeed: 160_001),
                    InformationRun(.teamOpen, firstSeed: 170_001)]
        for i in runs.indices { try runs[i].check() }
        exit(0)
    }
    guard args.count == 2, let mode = JunqiVariant(rawValue: args[1]) else {
        throw Failure("Usage: check --information|flip|hidden|open|teamHidden|teamOpen")
    }
    var run = Run(mode: mode)
    try run.check()
} catch {
    print(error)
    exit(1)
}
