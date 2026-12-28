import Foundation
import FrozenJunqi

/// Generate observations with the frozen host. Only the acting projection
/// reaches the model. Keep sampling randomness separate from game generation.
struct InformationRun {
    let mode: FrozenJunqi.JunqiVariant
    let firstSeed: Int
    private var construction = [UInt64]()
    private var sampling = [UInt64]()
    private var distinct = 0
    private var varied = 0
    private var seats = Set<Int>()
    private var late = 0

    init(_ mode: FrozenJunqi.JunqiVariant, firstSeed: Int) {
        self.mode = mode
        self.firstSeed = firstSeed
    }

    mutating func check() throws {
        for i in 0..<64 {
            let seed = firstSeed + i
            var rng = Stream(seed: UInt64(seed))
            var game = FrozenJunqi.JunqiGame(variant: mode, startingSeat: i % mode.seatCount, using: &rng)
            let board = FrozenJunqi.JunqiBoard(variant: mode)
            var moves = [FrozenJunqi.JunqiMove]()
            while let seat = game.turn {
                let move: FrozenJunqi.JunqiMove
                if game.deploying {
                    move = .deploy(board.deployment(for: seat, using: &rng))
                } else {
                    let actor = game.view(for: seat)
                    if moves.count.isMultiple(of: 13) {
                        do {
                            try verify(actor, moves: moves)
                        } catch {
                            throw Failure("\(mode) seed \(seed) start \(game.startingSeat) ply \(moves.count) \(error)")
                        }
                    }
                    var legal = [FrozenJunqi.JunqiMove]()
                    var captures = [FrozenJunqi.JunqiMove]()
                    for p in board.points {
                        for t in actor.targets(from: p) {
                            let choice = FrozenJunqi.JunqiMove.move(from: p, to: t)
                            legal.append(choice)
                            if actor.pieces[t] != nil { captures.append(choice) }
                        }
                    }
                    let pool = i % 2 == 0 && !captures.isEmpty ? captures : legal
                    guard let chosen = pool.randomElement(using: &rng) else { throw Failure("No legal play") }
                    move = chosen
                    moves.append(move)
                }
                guard game.play(move, by: seat) else { throw Failure("Illegal reference play") }
            }
        }
        guard seats.count == mode.seatCount, late > 0 else { throw Failure("Missing seat or endgame") }
        construction.sort()
        sampling.sort()
        print(mode.rawValue, "views", construction.count, "late", late,
              "samples", sampling.count, "distinct deals summed over views", distinct,
              "views with multiple live layouts", varied, "construction ns p95", construction[construction.count * 95 / 100],
              "sample ns p50", sampling[sampling.count / 2], "p95", sampling[sampling.count * 95 / 100])
    }

    private mutating func verify(_ actor: FrozenJunqi.JunqiView, moves: [FrozenJunqi.JunqiMove]) throws {
        let view = try JSONDecoder().decode(JunqiView.self, from: JSONEncoder().encode(actor))
        let start = DispatchTime.now().uptimeNanoseconds
        guard let model = HiddenInformation(view: view), let seat = actor.turn else { throw Failure("No model") }
        construction.append(DispatchTime.now().uptimeNanoseconds - start)
        seats.insert(seat)
        if moves.count >= mode.seatCount * 90 { late += 1 }
        let seed = UInt64(2_000_000 + construction.count)
        var rng = Stream(seed: seed)
        var worlds = [JunqiSimulator]()
        for _ in 0..<4 {
            let begin = DispatchTime.now().uptimeNanoseconds
            guard let world = model.sample(using: &rng) else { throw Failure("No complete deal") }
            sampling.append(DispatchTime.now().uptimeNanoseconds - begin)
            guard world.view(for: seat) == view else { throw Failure("Projection changed") }
            try replay(world, actor: actor, moves: moves)
            if !worlds.contains(world) { worlds.append(world) }
        }
        guard !moves.isEmpty || worlds.count == 4 else { throw Failure("Duplicate opening deal") }
        distinct += worlds.count
        // Different captured ranks can yield identical live boards. Count
        // a position as varied only when a surviving piece differs.
        let live = worlds.map { world in
            (0..<mode.seatCount).flatMap { owner in
                world.view(for: owner).pieces.compactMap { $0?.owner == owner ? $0?.rank : nil }
            }
        }
        if Set(live).count > 1 { varied += 1 }
        var repeatRNG = Stream(seed: seed)
        guard model.sample(using: &repeatRNG) == worlds.first else { throw Failure("Seed replay changed") }
    }

    /// Independently reconstruct the proposed opening from each synthetic
    /// owner's view, then apply only the observed actions to the old rules.
    private func replay(_ world: JunqiSimulator, actor: FrozenJunqi.JunqiView,
                        moves: [FrozenJunqi.JunqiMove]) throws {
        var check = FrozenJunqi.JunqiGame(variant: mode, startingSeat: actor.startingSeat)
        let board = actor.board
        while check.deploying, let s = check.turn {
            guard let opening = world.view(for: s).replay(at: 0) else { throw Failure("No opening") }
            let ranks = board.home(for: s).compactMap { p in
                opening.pieces[p]?.rank.flatMap { FrozenJunqi.JunqiRank(rawValue: $0.rawValue) }
            }
            guard check.play(.deploy(ranks), by: s) else { throw Failure("Invalid inventory for \(s)") }
        }
        for move in moves {
            guard let turn = check.turn, check.play(move, by: turn) else {
                throw Failure("Incompatible play at \(check.moveCount)")
            }
        }
        guard check.view(for: actor.viewer) == actor else { throw Failure("Frozen history changed") }
        for viewer in [nil] + (0..<mode.seatCount).map({ Optional($0) }) {
            guard agrees(world.view(for: viewer), check.view(for: viewer)) else {
                throw Failure("Synthetic view disagrees for \(String(describing: viewer))")
            }
        }
    }
}
