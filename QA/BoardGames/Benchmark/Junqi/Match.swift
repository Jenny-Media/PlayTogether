import BoardKit
import Foundation
import FrozenJunqi

// Same SplitMix64 and layout generation as BoardBenchmark. Seeds are
// one-based. Each opponent gets exactly the same deals in both seats.
struct DealGenerator: RandomNumberGenerator {
    var seed: UInt64

    static func searchSeed(ply: Int) -> UInt64 { 0x5445_414D_0000_0000 + UInt64(ply) }

    static func duelSeed(ply: Int) -> UInt64 { 0x4455_454C_0000_0000 + UInt64(ply) }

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
    var usedComparison = [Bool]()
    var flagCaptures = 0
    var fallbacks = 0

    mutating func record(_ choice: TeamUltimate.Decision, in view: JunqiView) {
        record(choice.move, deals: choice.completedDeals, work: choice.transitions,
               compared: choice.usedComparison, in: view)
    }

    mutating func record(_ choice: HiddenUltimate.Decision, in view: JunqiView) {
        // Two-player Hidden only publishes the deal count after comparing the full batch.
        record(choice.move, deals: choice.completedDeals, work: choice.transitions,
               compared: choice.completedDeals > 0, in: view)
    }

    private mutating func record(_ move: JunqiMove, deals: Int, work: Int, compared: Bool, in view: JunqiView) {
        completedDeals.append(deals)
        transitions.append(work)
        usedComparison.append(compared)
        if !compared {
            if case let .move(_, to) = move, let owner = view.pieces[to]?.owner,
               view.flagCandidates()[owner] == [to] {
                flagCaptures += 1
            } else {
                fallbacks += 1
            }
        }
    }
}

struct OpenLog: Encodable {
    let reference = MatchBuild.reference
    var completedDepth = [Int]()
    var transitions = [Int]()
    var checkedSafety = [Bool]()
}

struct FlipLog: Encodable {
    let reference = MatchBuild.reference
    var completedDepth = [Int]()
    var transitions = [Int]()
    var revealBranches = [Int]()
}

struct Match: Encodable {
    let seed, seat: Int
    let opponent: BoardDifficulty
    let game: JunqiGame
    let points: Double
    let nanos: [UInt64]
    let prototype: SearchLog?
    let openSearch: OpenLog?
    let flipSearch: FlipLog?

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
        var openLog = OpenLog()
        var flipLog = FlipLog()
        while let s = host.turn {
            guard old.turn == s else { throw Problem("Turn disagreement") }
            let action: JunqiMove
            let reference: FrozenJunqi.JunqiMove
            if s % 2 == seat {
                let start = DispatchTime.now().uptimeNanoseconds
                let actor = host.view(for: s)
                if MatchBuild.duel && variant == .flip {
                    guard let policy = FlipUltimate(view: actor), let choice = policy.choose() else {
                        throw Problem("No Flip move at seed \(seed), side \(seat), ply \(actor.moveCount)")
                    }
                    times.append(DispatchTime.now().uptimeNanoseconds - start)
                    action = choice.move
                    flipLog.completedDepth.append(choice.completedDepth)
                    flipLog.transitions.append(choice.transitions)
                    flipLog.revealBranches.append(choice.revealBranches)
                } else if MatchBuild.duel && variant == .hidden {
                    var search = DealGenerator(seed: DealGenerator.duelSeed(ply: actor.moveCount))
                    guard let policy = HiddenUltimate(view: actor), let choice = policy.choose(using: &search) else {
                        throw Problem("No Hidden move at seed \(seed), side \(seat), ply \(actor.moveCount)")
                    }
                    times.append(DispatchTime.now().uptimeNanoseconds - start)
                    action = choice.move
                    log.record(choice, in: actor)
                    try checkHiddenEvidence(host, view: actor)
                } else if MatchBuild.duel {
                    guard let policy = OpenUltimate(view: actor), let choice = policy.choose() else {
                        throw Problem("No Open move at seed \(seed), side \(seat), ply \(actor.moveCount)")
                    }
                    times.append(DispatchTime.now().uptimeNanoseconds - start)
                    action = choice.move
                    openLog.completedDepth.append(choice.completedDepth)
                    openLog.transitions.append(choice.transitions)
                    openLog.checkedSafety.append(choice.checkedSafety)
                } else if MatchBuild.prototype {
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
        self.prototype = MatchBuild.prototype && variant != .open && variant != .flip ? log : nil
        self.openSearch = MatchBuild.duel && variant == .open ? openLog : nil
        self.flipSearch = MatchBuild.duel && variant == .flip ? flipLog : nil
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

/// Only for QA, after the move is fixed. Check the model used for
/// sampling against every surviving opposing piece.
func checkHiddenEvidence(_ host: JunqiGame, view: JunqiView) throws {
    guard let seat = host.turn, seat == view.viewer, let evidence = view.deploymentEvidence() else {
        throw Problem("Missing Hidden evidence")
    }
    let enemy = 1 - seat
    let army = evidence.armies[enemy]
    let truth = host.view(for: enemy)
    for p in view.board.points where truth.pieces[p]?.owner == enemy {
        guard let actual = truth.pieces[p]?.rank, army.options[p].contains(actual) else {
            throw Problem("Excluded a real rank at \(p) on turn \(host.moveCount)")
        }
    }
}
