import BoardKit
import Foundation
import FrozenJunqi

// Same SplitMix64 and layout generation as BoardBenchmark. Seeds are
// one-based. Each opponent gets exactly the same deals in both seats.
struct DealGenerator: RandomNumberGenerator {
    var seed: UInt64

    static func searchSeed(ply: Int) -> UInt64 { 0x5445_414D_0000_0000 + UInt64(ply) }

    mutating func next() -> UInt64 {
        seed &+= 0x9e3779b97f4a7c15
        var z = seed
        z = (z ^ (z >> 30)) &* 0xbf58476d1ce4e5b9
        z = (z ^ (z >> 27)) &* 0x94d049bb133111eb
        return z ^ (z >> 31)
    }
}

/// Present only in the prototype build. Track every candidate decision,
/// including incomplete searches, without passing host state to the AI.
struct SearchLog: Encodable {
    let reference = MatchBuild.reference
    var completedDeals = [Int]()
    var transitions = [Int]()
    var flagCaptures = 0
    var fallbacks = 0

    mutating func record(_ choice: TeamUltimate.Decision, in view: JunqiView) {
        completedDeals.append(choice.completedDeals)
        transitions.append(choice.transitions)
        if choice.completedDeals == 0 {
            if case let .move(_, to) = choice.move, let owner = view.pieces[to]?.owner,
               view.flagCandidates()[owner] == [to] {
                flagCaptures += 1
            } else {
                fallbacks += 1
            }
        }
    }
}

struct Match: Encodable {
    let seed, seat: Int
    let opponent: BoardDifficulty
    let game: JunqiGame
    let points: Double
    let nanos: [UInt64]
    let prototype: SearchLog?

    init(seed: Int, seat: Int, opponent: BoardDifficulty, variant: JunqiVariant) throws {
        self.seed = seed
        self.seat = seat
        self.opponent = opponent
        var random = DealGenerator(seed: UInt64(seed))
        var host = JunqiGame(variant: variant, using: &random)
        let board = JunqiBoard(variant: variant)
        while host.deploying, let s = host.turn {
            let ranks = board.deployment(for: s, using: &random)
            guard host.play(.deploy(ranks), by: s) else { throw Problem("Illegal layout") }
        }
        // Keep an independent copy under the pinned rules. Only translate
        // coordinates after deployment. Neither engine receives the host.
        var old = try JSONDecoder().decode(FrozenJunqi.JunqiGame.self, from: JSONEncoder().encode(host))
        var times = [UInt64]()
        var log = SearchLog()
        while let s = host.turn {
            guard old.turn == s else { throw Problem("Turn disagreement") }
            let action: JunqiMove
            let reference: FrozenJunqi.JunqiMove
            if s % 2 == seat {
                let start = DispatchTime.now().uptimeNanoseconds
                let actor = host.view(for: s)
                if MatchBuild.prototype {
                    // A separate stream per public ply, identical against
                    // both opponents and independent of the deal generator.
                    var search = DealGenerator(seed: DealGenerator.searchSeed(ply: actor.moveCount))
                    guard let policy = TeamUltimate(view: actor),
                          let choice = policy.choose(using: &search) else {
                        throw Problem("No prototype move at seed \(seed), side \(seat), ply \(actor.moveCount)")
                    }
                    times.append(DispatchTime.now().uptimeNanoseconds - start)
                    action = choice.move
                    log.record(choice, in: actor)
                } else {
                    guard let choice = actor.computerMove(difficulty: .ultimate) else {
                        throw Problem("No candidate move")
                    }
                    times.append(DispatchTime.now().uptimeNanoseconds - start)
                    action = choice
                }
                if host.seatCount == 4 { try checkTeamEvidence(host, action: action) }
                switch action {
                case let .move(a, b): reference = .move(from: a, to: b)
                case let .flip(p): reference = .flip(p)
                default: throw Problem("Unexpected candidate action")
                }
            } else {
                guard let choice = old.view(for: s).computerMove(difficulty: opponent) else {
                    throw Problem("No reference move")
                }
                reference = choice
                switch reference {
                case let .move(a, b): action = .move(from: a, to: b)
                case let .flip(p): action = .flip(p)
                default: throw Problem("Unexpected reference action")
                }
            }
            guard host.play(action, by: s), old.play(reference, by: s) else { throw Problem("Illegal move") }
        }
        switch (host.result, old.result) {
        case (.draw, .draw): points = 0.5
        case let (.win(a), .win(b)) where a == b: points = a % 2 == seat ? 1 : 0
        default: throw Problem("Result disagreement")
        }
        self.game = host
        self.nanos = times
        self.prototype = MatchBuild.prototype ? log : nil
    }
}

// Test-only oracle. Obtain the engine's masked evidence first, then inspect
// each owner's true ranks. No oracle data reaches a decision or its timer.
func checkTeamEvidence(_ host: JunqiGame, action: JunqiMove) throws {
    guard let seat = host.turn, case let .move(a, b) = action else { throw Problem("Missing team move") }
    let view = host.view(for: seat)
    guard let armies = view.teamArmies(), let rank = view.pieces[a]?.rank else {
        throw Problem("Missing team evidence")
    }
    for owner in 0..<4 where owner != seat {
        let truth = host.view(for: owner)
        let army = armies[owner]
        var conditioned = army
        if truth.pieces[b]?.owner == owner, let other = truth.pieces[b]?.rank {
            conditioned = army.after(.resolve(rank, against: other), attacking: b, with: rank)
        }
        for p in view.board.points where truth.pieces[p]?.owner == owner {
            guard let actual = truth.pieces[p]?.rank,
                  army.options[p].contains(actual), conditioned.options[p].contains(actual) else {
                throw Problem("Excluded a real rank at \(p) on turn \(host.moveCount)")
            }
        }
    }
}
