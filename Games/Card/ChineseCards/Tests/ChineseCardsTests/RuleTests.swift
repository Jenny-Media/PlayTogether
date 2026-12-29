import CardKit
import XCTest
@testable import ChineseCards

final class RuleTests: XCTestCase {
    func testLandlordBidsKittyAndBombs() throws {
        var deal = try Deal(.landlord, seats: 3, seed: 8)
        let kitty = deal.kitty
        XCTAssertEqual(deal.table.counts, [17, 17, 17])
        try deal.apply(.bid(1), by: 0)
        XCTAssertThrowsError(try deal.apply(.bid(1), by: 1))
        try deal.apply(.bid(2), by: 1)
        XCTAssertEqual(deal.view(for: 1).table.bottom, [])
        try deal.apply(.bid(0), by: 2)
        XCTAssertEqual(deal.table.landlord, 1)
        XCTAssertEqual(deal.table.stake, 2)
        XCTAssertEqual(deal.table.bottom, kitty)
        XCTAssertEqual(deal.table.counts, [17, 20, 17])
        XCTAssertTrue(Set(kitty).isSubset(of: deal.view(for: 1).hand))
        let t = deal.table
        let rocket = try XCTUnwrap(t.combination([52, 53], goingOut: false))
        let bomb = try XCTUnwrap(t.combination([2, 15, 28, 41], goingOut: false))
        XCTAssertTrue(rocket.beats(bomb, sameLength: false))
        XCTAssertNil(t.combination([10,11,12,0,1], goingOut: false))
        XCTAssertNotNil(t.combination([2,15,28,3,16,29,4,17,5,18], goingOut: false))
        XCTAssertNotNil(t.combination([2,15,28,41,4,17,5,18], goingOut: false))
    }

    func testFarmerFinishesBeforeYieldingToTeammate() throws {
        for rules in Variant.landlord.rulesets {
            var deal = try Deal(.landlord, seats: 3, seed: 651, rules: rules)
            for _ in 0..<44 {
                let seat = deal.table.turn
                try deal.apply(XCTUnwrap(deal.view(for: seat).suggestion()), by: seat)
            }
            let view = deal.view(for: 0)
            XCTAssertEqual(view.hand, [11])
            XCTAssertEqual(view.table.lead?.seat, 2)
            XCTAssertEqual(view.table.landlord, 1)
            XCTAssertEqual(view.suggestion(), .play([11]))
            try deal.apply(.play([11]), by: 0)
            XCTAssertEqual(deal.table.scores, [2, -4, 2])
            XCTAssertEqual(PlayerView(table: view.table, seat: 0, hand: [11, 12]).suggestion(), .pass)
        }
    }

    func testGuanDanHintsCompleteSetsWithWilds() throws {
        for rules in Variant.guandan.rulesets {
            var table = try Deal(.guandan, seats: 4, rules: rules).table
            table.turn = 2
            table.lead = Play(seat: 1, cards: [5, 59])
            for (hand, expected) in [([41, 87, 48, 38, 27], [87, 27]), ([2, 105, 81], [105, 81])] {
                let player = PlayerView(table: table, seat: 2, hand: hand)
                XCTAssertEqual(player.suggestion(), .play(expected))
                XCTAssertTrue(player.accepts(.play(expected)))
            }
            XCTAssertEqual(table.suggestion([87, 33, 27, 48]), [87, 33])
            XCTAssertNil(table.suggestion([2, 52, 27])) // A wild cannot match a joker.
            table.lead = Play(seat: 1, cards: [5, 59, 18])
            XCTAssertEqual(table.suggestion([2, 105, 27, 81]), [105, 27, 81])
        }
    }

    func testGuanDanFindsWildcardBombAgainstASingleBeforePassing() throws {
        for rules in Variant.guandan.rulesets {
            var table = try Deal(.guandan, seats: 4, rules: rules).table
            // Seed 169, move 80. Passing lets seat 1 lead their last card.
            table.counts = [5, 1, 5, 1]
            table.lead = Play(seat: 1, cards: [1])
            table.passed = [2, 3]
            let player = PlayerView(table: table, seat: 0, hand: [2, 69, 28, 14, 27])
            let bomb = [2, 69, 28, 27]
            XCTAssertEqual(player.suggestion(), .play(bomb))
            XCTAssertEqual(player.declarations(for: bomb), [Combination(.bomb, 3, 8)])
            XCTAssertTrue(player.accepts(.play(bomb)))
            XCTAssertEqual(table.suggestion([2, 69, 14, 27, 81]), [2, 69, 27, 81])
        }
    }

    func testGuanDanCompletesRunsAndFullHousesWithWilds() throws {
        let cases: [(lead: [Int], hand: [Int], shape: Combination.Shape)] = [
            ([12, 66, 79], [32, 90, 103, 104, 105, 39, 81, 52, 107], .bomb),
            ([34, 35, 49, 91, 79], [84, 46, 102, 78, 38, 26, 80, 14, 81, 40], .straight),
            ([5, 44, 98, 4, 17], [97, 99, 74, 87, 62, 21, 23, 80, 1, 27], .attached),
            ([2, 15, 3, 16, 4, 17], [5, 18, 6, 19, 27, 81, 52], .pairs),
            ([2, 15, 28, 3, 16, 29], [4, 17, 5, 18, 27, 81, 52], .triples)
        ]
        for rules in Variant.guandan.rulesets {
            var table = try Deal(.guandan, seats: 4, rules: rules).table
            for example in cases {
                table.lead = Play(seat: 3, cards: example.lead)
                let player = PlayerView(table: table, seat: 0, hand: example.hand)
                guard case .play(let cards) = player.suggestion() else {
                    XCTFail("Missed reply to \(example.lead)")
                    continue
                }
                XCTAssertTrue(player.accepts(.play(cards)))
                XCTAssertEqual(table.resolve(cards, goingOut: false)?.shape, example.shape)
            }
        }
    }

    func testAllPassDealsAgainWithoutScoring() throws {
        var deal = try Deal(.landlord, seats: 3, seed: 4)
        let first = deal.hands
        for seat in 0..<3 { try deal.apply(.bid(0), by: seat) }
        XCTAssertEqual(deal.table.turn, 1)
        XCTAssertEqual(deal.table.bids, [])
        XCTAssertEqual(deal.table.number, 1)
        XCTAssertNotEqual(deal.hands, first)
        XCTAssertEqual(try JSONDecoder().decode(Deal.self, from: JSONEncoder().encode(deal)), deal)
    }

    func testRunFastRequiredOpeningAndResponses() throws {
        var deal = try Deal(.runFast, seats: 3, seed: 1)
        let first = deal.table.turn
        let hand = deal.view(for: first).hand
        XCTAssertEqual(hand.count, 16)
        XCTAssertEqual(deal.hands.joined().filter { $0.rank == 15 }, [40])
        XCTAssertFalse(deal.hands.joined().contains(39))
        let old = deal
        XCTAssertThrowsError(try deal.apply(.play([hand.first { $0 != 41 }!]), by: first))
        XCTAssertEqual(old, deal)
        try deal.apply(.play([41]), by: first)
        let next = deal.table.turn
        XCTAssertThrowsError(try deal.apply(.pass, by: next))
        var t = deal.table
        t.counts[(next + 1) % 3] = 1
        XCTAssertFalse(t.legalClimb([4], in: [4,5,6]))
        XCTAssertTrue(t.legalClimb([6], in: [4,5,6]))
        XCTAssertNil(t.suggestion([2,15]))
    }

    func testPlayFeedbackDistinguishesRanksAndShapesWithoutDisallowingBombs() throws {
        for variant in [Variant.landlord, .runFast, .guandan, .redTen, .shangyou, .fiftyK] {
            var t = try Deal(variant, seats: variant.seats.lowerBound, seed: 1).table
            t.stage = .climb
            t.step = 2
            t.turn = 1
            t.lead = Play(seat: 0, cards: [6, 19])
            let hand = [2, 15, 28, 41, 7, 20]
            let view = PlayerView(table: t, seat: 1, hand: hand)
            XCTAssertEqual(view.playRejection(for: [2, 15]), .tooLow)
            XCTAssertEqual(view.playRejection(for: [7]), .beatPair)
            XCTAssertEqual(view.playRejection(for: [7, 7]), .invalid)
            XCTAssertNil(view.playRejection(for: [7, 20]))
            XCTAssertNil(view.playRejection(for: [2, 15, 28, 41]))
            t.lead = Play(seat: 0, cards: [6])
            XCTAssertEqual(t.climbRejection([7, 20], in: hand), .wrongShape)
        }
    }

    func testRunFastPairTakesPriorityOverHighestSingleAdvice() throws {
        var deal = try Deal(.runFast, seats: 3, seed: 4)
        for _ in 0..<22 {
            let seat = deal.table.turn
            try deal.apply(XCTUnwrap(deal.view(for: seat).suggestion()), by: seat)
        }
        let view = deal.view(for: 1)
        XCTAssertEqual(view.table.counts, [6, 10, 1])
        XCTAssertEqual(view.table.lead?.cards.map(\.rank), [6, 6])
        for rank in [3, 14] {
            let card = try XCTUnwrap(view.hand.first { $0.rank == rank })
            XCTAssertEqual(view.playRejection(for: [card]), .beatPair)
        }
        XCTAssertFalse(view.accepts(.pass))
        XCTAssertTrue(view.accepts(.play(view.hand.filter { $0.rank == 7 })))
    }

    func testUnbeatableLeadSuggestsPassEvenAgainstABomb() throws {
        var deal = try Deal(.landlord, seats: 3, seed: 72)
        try deal.apply(.bid(3), by: 0)
        try deal.apply(.play([52, 53]), by: 0)
        let view = deal.view(for: 1)
        let bomb = view.hand.filter { $0.rank == 8 }
        XCTAssertEqual(bomb.count, 4)
        XCTAssertEqual(view.playRejection(for: bomb), .unbeatable)
        XCTAssertFalse(view.accepts(.play(bomb)))
        XCTAssertTrue(view.accepts(.pass))
        XCTAssertEqual(view.suggestion(), .pass)
    }

    func testTractorPlayFeedbackUsesRequiredSuitAndAvailablePairs() throws {
        var t = try Deal(.tractor, seats: 4, seed: 43).table
        t.stage = .trick
        t.trump = 3
        let hand = [3, 57, 4, 58, 5, 59, 17]
        func rejection(_ cards: [Int]) -> PlayRejection? {
            PlayerView(table: t, seat: t.turn, hand: hand).playRejection(for: cards)
        }
        XCTAssertEqual(rejection([3, 4]), .trickLead)
        t.trick = [Play(seat: 1, cards: [6, 60])]
        XCTAssertFalse(t.trickLeadIsTrump)
        XCTAssertEqual(rejection([3]), .matchCount)
        XCTAssertEqual(rejection([3, 17]), .followSuit)
        XCTAssertEqual(rejection([3, 4]), .followPair)
        XCTAssertNil(rejection([3, 57]))
        t.trick = [Play(seat: 1, cards: [6, 60, 7, 61])]
        XCTAssertEqual(rejection([3, 57, 5, 59]), .followTrain)
        XCTAssertEqual(t.trickRejection([3, 4, 5, 8], in: [3, 57, 4, 5, 8]), .usePairs)
        XCTAssertNil(rejection([3, 57, 4, 58]))
        for first in [1, 41, 52] { // Off-suit level, trump suit, joker.
            t.trick = [Play(seat: 1, cards: [first]), Play(seat: 2, cards: [3])]
            XCTAssertTrue(t.trickLeadIsTrump)
        }
    }

    func testSelectionSummaryRequiresLegalOwnedCardsOnThisTurn() throws {
        var deal = try Deal(.runFast, seats: 3, seed: 1)
        let first = deal.table.turn
        let player = deal.view(for: first)
        XCTAssertEqual(player.playableCombination(for: [41]), Combination(.set, 3))
        XCTAssertEqual(player.playRejection(for: [try XCTUnwrap(player.hand.first { $0 != 41 })]), .openingSpadeThree)
        XCTAssertNil(player.playableCombination(for: [try XCTUnwrap(player.hand.first { $0 != 41 })]))
        XCTAssertNil(player.playableCombination(for: [41, 41]))
        try deal.apply(.play([41]), by: first)
        let other = deal.view(for: deal.table.turn)
        XCTAssertNil(other.playableCombination(for: [41]))
        XCTAssertNil(deal.view(for: first).playableCombination(for: [player.hand.last!]))
    }

    func testGuandanLevelAndBombHierarchy() throws {
        let t = try Deal(.guandan, seats: 4).table
        XCTAssertTrue(t.strength(1) > t.strength(0))
        XCTAssertNotNil(t.combination([27, 2, 3, 4, 6], goingOut: false))
        let five = try XCTUnwrap(t.combination([2,15,28,41,56], goingOut: false))
        let straightFlush = try XCTUnwrap(t.combination([3,4,5,6,7], goingOut: false))
        XCTAssertTrue(straightFlush.beats(five, sameLength: true))
        let six = try XCTUnwrap(t.combination([2,15,28,41,56,69], goingOut: false))
        XCTAssertTrue(six.beats(straightFlush, sameLength: false))
        XCTAssertNotNil(t.combination([0,1,2,3,4], goingOut: false))
    }

    func testGuanDanLastLevelCardKeepsItsRankAfterPromotion() throws {
        var game = try Deal(.guandan, seats: 4, seed: 37, rules: .higherTribute)
        while !game.table.finished {
            let seat = game.table.turn
            try game.apply(XCTUnwrap(game.view(for: seat).suggestion()), by: seat)
        }
        let restored = try JSONDecoder().decode(Deal.self, from: JSONEncoder().encode(game))
        let view = try JSONDecoder().decode(PlayerView.self, from: JSONEncoder().encode(restored.view(for: 0)))
        XCTAssertEqual(view.table.lead?.cards, [1]) // 2♦
        XCTAssertEqual(view.table.leadCombination?.power, 16)
        XCTAssertEqual(view.table.leadLevel, 2)
        XCTAssertEqual(view.table.level, 4)
        let next = try restored.nextRound()
        XCTAssertEqual(next.table.level, 4)
        XCTAssertNil(next.table.leadLevel)
    }

    func testTractorResultShowsTheCompletedHandAndRematchAdvances() throws {
        for rules in Variant.tractor.rulesets {
            for seed in [UInt64(3), 4] {
                var game = try Deal(.tractor, seats: 4, seed: seed, rules: rules)
                let opening = game.table
                while !game.table.finished {
                    let seat = game.table.turn
                    try game.apply(XCTUnwrap(game.view(for: seat).suggestion()), by: seat)
                }
                let restored = try JSONDecoder().decode(Deal.self, from: JSONEncoder().encode(game))
                let next = try restored.nextRound()
                XCTAssertNotEqual(next.table.dealer, opening.dealer)
                XCTAssertEqual(next.table.dealer, game.table.dealer)
                XCTAssertEqual(next.table.levels, game.table.levels)
                if seed == 4 { XCTAssertNotEqual(next.table.levels, opening.levels) }
                for seat in 0..<4 {
                    let result = restored.view(for: seat).table
                    XCTAssertEqual(result.dealer, opening.dealer)
                    XCTAssertEqual(result.levels, opening.levels)
                    XCTAssertEqual(result.trump, game.table.trump)
                    XCTAssertEqual(result.captured, game.table.captured)
                    XCTAssertEqual(result.scores, next.table.scores)
                }
            }
        }
    }

    func testTractorLevelCardsAndJokersFollowTrumpInsteadOfPrintedSuit() throws {
        for rules in Variant.tractor.rulesets {
            var game = try Deal(.tractor, seats: 4, seed: 1, rules: rules)
            try game.apply(.chooseTrump(3), by: 0)
            try game.apply(XCTUnwrap(game.view(for: 0).suggestion()), by: 0)
            try game.apply(.play([4]), by: 0) // 5♦
            let follower = game.view(for: 1)
            XCTAssertTrue(follower.hand.contains(1))
            XCTAssertFalse(follower.accepts(.play([1]))) // 2♦ is trump
            XCTAssertTrue(follower.accepts(.play([58]))) // second 5♦
            let table = game.table
            let trump = [39, 1, 40, 52, 53] // A♠, 2♦, 2♠, small and big jokers
            XCTAssertTrue(trump.allSatisfy { table.family($0) == 4 })
            XCTAssertEqual(trump.map(table.weight), [13, 14, 15, 16, 17])
            XCTAssertEqual(table.weight(1), table.weight(14))
        }
    }

    func testTractorEnforcesPairsSuitAndPrivateKitty() throws {
        var game = try Deal(.tractor, seats: 4, seed: 7)
        try game.apply(.chooseTrump(3), by: 0)
        let buried = Array(game.hands[0].prefix(8))
        XCTAssertThrowsError(try game.apply(.bury(Array(buried.prefix(7))), by: 0))
        try game.apply(.bury(buried), by: 0)
        XCTAssertTrue(game.view(for: 1).table.bottom.isEmpty)
        var t = game.table
        t.trick = [Play(seat: 0, cards: [2,56,3,57])]
        let hand = [4,58,5,59,6,7,8,9,47]
        XCTAssertTrue(t.legalTrick([4,58,5,59], in: hand))
        XCTAssertFalse(t.legalTrick([4,58,6,7], in: hand))
        XCTAssertFalse(t.legalTrick([4,58,5,47], in: hand))
        XCTAssertTrue(t.legalTrick([4,58,5,47], in: [4,58,5,47]))
    }

    func testChinesePokerLocksRowsUntilEveryoneCommits() throws {
        var game = try Deal(.thirteen, seats: 2, seed: 3)
        let first = game.view(for: 0)
        let layout = Poker.arrange(first.hand)
        XCTAssertFalse(Poker.valid([2,15,28,3,17,6,7,8,9,10,11,12,0]))
        try game.apply(.arrange(layout), by: 0)
        XCTAssertEqual(game.view(for: 1).table.revealed, [])
        XCTAssertTrue(game.view(for: 1).accepts(.arrange(Poker.arrange(game.hands[1]))))
        try game.apply(.arrange(Poker.arrange(game.hands[1])), by: 1)
        XCTAssertEqual(game.table.revealed.count, 2)
        XCTAssertTrue(game.table.finished)
    }

    func testGoldenFlowerFaceDownCostsAndComparisons() throws {
        var game = try Deal(.goldenFlower, seats: 2, seed: 7)
        XCTAssertTrue(game.view(for: 0).hand.isEmpty)
        try game.apply(.peek, by: 0)
        XCTAssertEqual(game.view(for: 0).hand.count, 3)
        XCTAssertTrue(game.view(for: 1).hand.isEmpty)
        XCTAssertThrowsError(try game.apply(.compare(0), by: 0))
        try game.apply(.raise, by: 0)
        XCTAssertEqual(game.table.contributions, [5,1])
        try game.apply(.compare(0), by: 1)
        XCTAssertTrue(game.table.finished)
        XCTAssertEqual(game.table.pool, 10)
        XCTAssertEqual(game.table.scores.sorted(), [-5,5])
        XCTAssertTrue(game.table.revealed.isEmpty)
    }

    func testSecretPartnersAndScoringBombs() throws {
        let red = try Deal(.redTen, seats: 5, seed: 4)
        XCTAssertTrue(red.view(for: 0).table.revealed.isEmpty)
        let bomb = try XCTUnwrap(red.table.combination([9,35], goingOut: false))
        XCTAssertGreaterThan(bomb.tier, 0)
        let t = try Deal(.fiftyK, seats: 4).table
        let suited = try XCTUnwrap(t.combination([4,9,12], goingOut: false))
        let mixed = try XCTUnwrap(t.combination([4,22,12], goingOut: false))
        XCTAssertTrue(suited.beats(mixed, sameLength: true))
        XCTAssertEqual([4,9,12].map(\.points).reduce(0,+), 25)
    }

    func testAllGuestViewsExcludeHostStateAndOtherHands() throws {
        for kind in Variant.allCases {
            var game = try Deal(kind, seats: kind.seats.upperBound, seed: 5)
            let viewer = game.view(for: 0)
            let data = try JSONEncoder().encode(viewer)
            let text = String(decoding: data, as: UTF8.self)
            for key in ["hands", "kitty", "redTeam", "deck", "actions", "layouts"] {
                XCTAssertFalse(text.contains("\"\(key)\""))
            }
            XCTAssertTrue(game.view(for: -1).hand.isEmpty)
            let seat = game.table.turn
            let foreign = game.hands[(seat + 1) % game.hands.count][0]
            let before = game
            XCTAssertThrowsError(try game.apply(.play([foreign]), by: seat))
            XCTAssertThrowsError(try game.apply(.play([Int.max]), by: seat))
            XCTAssertEqual(before, game)
        }
    }

    func testLandlordConsecutiveTriplesAndJokerWings() throws {
        let triples = [3, 16, 29, 4, 17, 30] // 444 555
        for rules in Variant.landlord.rulesets {
            let table = try Deal(.landlord, seats: 3, seed: 17, rules: rules).table
            XCTAssertEqual(table.combination(triples, goingOut: false)?.shape, .triples)
            XCTAssertEqual(table.combination(triples + [2, 53], goingOut: false)?.shape, .plane)
            XCTAssertEqual(table.combination(triples + [2, 15, 5, 18], goingOut: false)?.shape, .plane)
            XCTAssertNil(table.combination(triples + [52, 53], goingOut: false))
        }
    }

    func testLandlordRespondsWithAPlaneWhenFourTriplesAreAmbiguous() throws {
        // 333 444 555 + J Q K, then 777 888 999 + TTT.
        let first = [2,15,28, 3,16,29, 4,17,30, 10,11,12]
        let reply = [6,19,32, 7,20,33, 8,21,34, 9,22,35]
        let remaining = Variant.landlord.deck(3).filter { !first.contains($0) && !reply.contains($0) }
        let a = first + remaining.prefix(5)
        let b = reply + remaining.dropFirst(5).prefix(5)
        let deck = (0..<17).flatMap { [a[$0], b[$0], remaining[10 + $0]] } + remaining.suffix(3)
        var game = try Deal(start: .init(variant: .landlord, deck: deck, scores: [0,0,0],
                                         number: 1, levels: [2,2], dealer: 0, previous: []))
        try game.apply(.bid(3), by: 0)
        XCTAssertEqual(game.table.combination(reply, goingOut: false)?.shape, .triples)
        try game.apply(.play(first), by: 0)
        try game.apply(.play(reply), by: 1)
        XCTAssertEqual(game.table.leadCombination?.shape, .plane)
        XCTAssertEqual(try JSONDecoder().decode(Deal.self, from: JSONEncoder().encode(game)), game)
        try game.apply(.pass, by: 2)
        try game.apply(.pass, by: 0)
        XCTAssertNil(game.table.leadCombination)
    }

    func testRunFastHighestSingleAppliesToLeadsAndReplies() throws {
        var table = try Deal(.runFast, seats: 3, seed: 1).table
        table.step = 39
        table.turn = 2
        table.counts = [1, 1, 2]
        for lead in [nil, Play(seat: 1, cards: [8])] { // Free lead or reply to a nine
            table.lead = lead
            let view = PlayerView(table: table, seat: 2, hand: [10, 0]) // Jack and ace
            XCTAssertFalse(view.accepts(.play([10])))
            XCTAssertEqual(view.playRejection(for: [10]), .highestSingle)
            XCTAssertTrue(view.accepts(.play([0])))
        }
        table.counts[0] = 2
        XCTAssertTrue(PlayerView(table: table, seat: 2, hand: [10, 0]).accepts(.play([10])))
    }

    func testRunFastMustRespondEvenWhenWingsMakeAnotherRun() throws {
        // 333 444 555 QQ KK AA (keeping the spade two) against 666 777 888 999 TTT J.
        let lead = [2,15,41, 3,16,29, 4,17,30, 11,24,12,25,0,13]
        let a = lead + [40]
        let b = [5,18,31, 6,19,32, 7,20,33, 8,21,34, 9,22,35, 10]
        let c = Variant.runFast.deck(3).filter { !a.contains($0) && !b.contains($0) }
        let deck = a.indices.flatMap { [a[$0], b[$0], c[$0]] }
        var game = try Deal(start: .init(variant: .runFast, deck: deck, scores: [0,0,0],
                                         number: 1, levels: [2,2], dealer: 0, previous: []))
        try game.apply(.play(lead), by: 0)
        let view = game.view(for: 1)
        XCTAssertTrue(view.accepts(.play(b.filter { $0 != 35 })))
        XCTAssertFalse(view.accepts(.pass))
        XCTAssertThrowsError(try game.apply(.pass, by: 1))
        let move = try XCTUnwrap(view.suggestion())
        XCTAssertNotEqual(move, .pass)
        try game.apply(move, by: 1)
    }

    func testWildcardDeclarationIsValidatedAndReplayed() throws {
        let cards = [48,102,36,90,27,81] // TT JJ and both wilds
        let pairs = Combination(.pairs, 12)
        let triples = Combination(.triples, 11)
        for rules in Variant.guandan.rulesets {
            let deal = try Deal(.guandan, seats: 4, seed: 2738, rules: rules)
            let view = deal.view(for: 0)
            let choices = view.declarations(for: cards)
            XCTAssertEqual(Set(choices), [pairs, Combination(.pairs, 11), triples])
            XCTAssertEqual(choices.count, 3)
            XCTAssertTrue(view.declarations(for: cards + [cards[0]]).isEmpty)
            XCTAssertTrue(deal.view(for: 1).declarations(for: cards).isEmpty)
            var game = deal
            XCTAssertThrowsError(try game.apply(.declare(cards, Combination(.bomb, 0, 21)), by: 0))
            XCTAssertEqual(game, deal)
            for play in choices {
                game = deal
                try game.apply(.declare(cards, play), by: 0)
                let reply = game.view(for: 1).table
                XCTAssertEqual(reply.leadCombination, play)
                XCTAssertEqual(reply.legalClimb([11,24,37,12,25,38], in: []), play == triples)
                XCTAssertEqual(reply.legalClimb([11,24,12,25,0,13], in: []), play.shape == .pairs)
                XCTAssertEqual(try JSONDecoder().decode(Deal.self, from: JSONEncoder().encode(game)), game)
                for seat in 1...3 { try game.apply(.pass, by: seat) }
                XCTAssertNil(game.table.leadCombination)
            }
        }
    }

    func testWildcardCanMakeAnOrdinaryStraightOrStraightFlush() throws {
        var table = try Deal(.guandan, seats: 4, seed: 7).table
        let cards = [2,3,4,5,27] // Four diamonds and the wild heart two
        let ordinary = Combination(.straight, 7)
        let flush = Combination(.bomb, 7, 11)
        XCTAssertEqual(Set(table.declarations(cards, goingOut: false)), [ordinary, flush])
        XCTAssertEqual(table.resolve(cards, goingOut: false), flush)
        table.lead = Play(seat: 1, cards: [10,23,36,49])
        XCTAssertEqual(table.declarations(cards, goingOut: false), [flush])
    }

    func testGuanDanWildsFollowTheLeadAndPersistTheirShape() throws {
        var game = try Deal(.guandan, seats: 4, seed: 6)
        try game.apply(.play([87,7,46,8,34,47]), by: 0) // 888 999
        let cards = [9,89,103,10,27,81] // TT JJ and two heart twos
        XCTAssertEqual(game.view(for: 1).declarations(for: cards), [Combination(.triples, 11)])
        XCTAssertEqual(game.view(for: 1).playableCombination(for: cards), Combination(.triples, 11))
        XCTAssertThrowsError(try game.apply(.declare(cards, Combination(.pairs, 12)), by: 1))
        try game.apply(.play(cards), by: 1)
        XCTAssertEqual(game.table.leadCombination, Combination(.triples, 11))
        let view = game.view(for: 2)
        let copy = try JSONDecoder().decode(PlayerView.self, from: JSONEncoder().encode(view))
        XCTAssertEqual(copy.table.leadCombination, Combination(.triples, 11))
        XCTAssertTrue(copy.table.legalClimb([11,24,37,12,25,38], in: copy.hand)) // QQQ KKK
        XCTAssertFalse(copy.table.legalClimb([11,24,12,25,0,13], in: copy.hand)) // QQ KK AA
        XCTAssertEqual(try JSONDecoder().decode(Deal.self, from: JSONEncoder().encode(game)), game)
    }

    func testGuanDanFourJokersAlwaysBeatTenCardBomb() throws {
        let t = try Deal(.guandan, seats: 4, seed: 1).table
        let ten = try XCTUnwrap(t.combination([2,15,28,41,56,69,82,95,27,81], goingOut: false))
        let rocket = try XCTUnwrap(t.combination([52,53,106,107], goingOut: false))
        XCTAssertTrue(rocket.beats(ten, sameLength: false))
        XCTAssertFalse(ten.beats(rocket, sameLength: false))
    }

    func testTractorConnectsOrdinaryTrumpToSideLevel() throws {
        var game = try Deal(.tractor, seats: 4, seed: 43)
        try game.apply(.chooseTrump(3), by: 0)
        try game.apply(.bury([61,19,88,73,35,85,52,54]), by: 0)
        let train = [39,93,14,68] // Spade aces and club twos
        try game.apply(.play(train), by: 0)
        var t = game.table
        let lower = [50,104,51,105]
        t.trick = [Play(seat: 1, cards: lower)]
        XCTAssertGreaterThan(t.trickStrength(train), t.trickStrength(lower))
        XCTAssertFalse(t.legalTrick([39,93,52,106], in: train + [52,106]))
        XCTAssertTrue(t.trickShape(train + [40,94,52,106,53,107]))
        t.levels = [14,14]
        XCTAssertTrue(t.trickShape([51,105,0,54])) // King is highest ordinary at level ace.
    }

    func testRedTenBombIsIndependentOfSelectionOrder() throws {
        var game = try Deal(.redTen, seats: 4, seed: 8600)
        try game.apply(.play([37,11,50,24]), by: 0) // Four queens
        let view = game.view(for: 1)
        let tens = [9,22,35,48]
        for first in tens {
            let cards = [first] + tens.filter { $0 != first }
            XCTAssertFalse(view.accepts(.play(cards)))
            XCTAssertEqual(view.table.combination(cards, goingOut: false), Combination(.bomb, 10, 8))
        }
        XCTAssertTrue(view.accepts(.play([9,35])))
    }

    func testStrictLandlordAndRedeal() throws {
        var game = try Deal(.landlord, seats: 3, seed: 1, rules: .distinctKickers)
        let quad = [5, 18, 31, 44]
        let standard = try Deal(.landlord, seats: 3).table
        for extra in [[7, 20], [52, 53]] {
            XCTAssertNotNil(standard.combination(quad + extra, goingOut: false))
            XCTAssertNil(game.table.combination(quad + extra, goingOut: false))
        }
        for extra in [[7, 8], [7, 53], [7, 20, 8, 21]] {
            XCTAssertNotNil(game.table.combination(quad + extra, goingOut: false))
        }
        for seat in 0..<3 { try game.apply(.bid(0), by: seat) }
        XCTAssertEqual(game.table.rules, .distinctKickers)
        XCTAssertEqual(game.table.turn, 1)
        XCTAssertThrowsError(try Deal(.tractor, seats: 4, rules: .distinctKickers))
        let data = try JSONEncoder().encode(game)
        let broken = String(decoding: data, as: UTF8.self).replacingOccurrences(of: "customStart", with: "start")
        XCTAssertThrowsError(try JSONDecoder().decode(Deal.self, from: Data(broken.utf8)))
    }

    func testRunFastIndependentChoices() throws {
        for rules in Variant.runFast.rulesets {
            var game = try Deal(.runFast, seats: 3, seed: 2, rules: rules)
            let full = rules == .fullWings || rules == .fullWingsCountLast
            let last = rules == .countLast || rules == .fullWingsCountLast
            let triples = [2, 15, 41, 3, 16, 29] // 333444
            let plane = triples + [4, 5, 6, 7] // 333444 + 5678
            XCTAssertEqual(game.table.combination(triples, goingOut: false)?.shape, .triples)
            XCTAssertEqual(game.table.combination(plane, goingOut: false)?.shape, .plane)
            for play in [[2, 15, 28, 3], [2, 15, 28, 3, 16, 29, 7, 8]] {
                XCTAssertEqual(game.table.combination(play, goingOut: true) == nil, full)
                XCTAssertNil(game.table.combination(play, goingOut: false))
            }
            XCTAssertNotNil(game.table.combination([2, 15, 28, 3, 4], goingOut: true))
            game.hands = [[], [5], [6, 7]]
            game.climb([2], by: 0)
            XCTAssertEqual(game.table.changes, last ? [3, -1, -2] : [2, 0, -2])
        }
    }

    func testShangyouLastPlaceLeadsWithOrWithoutTribute() throws {
        for rules in Variant.shangyou.rulesets {
            var game = try Deal(.shangyou, seats: 4, seed: 0, rules: rules)
            XCTAssertEqual(game.table.turn, 0)
            while !game.table.finished {
                let seat = game.table.turn
                try game.apply(XCTUnwrap(game.view(for: seat).suggestion()), by: seat)
            }
            XCTAssertEqual(game.table.order, [0, 1, 2, 3])
            var next = try game.nextRound()
            XCTAssertEqual(next.table.turn, 3)
            XCTAssertEqual(next.table.tribute.isEmpty, rules == .noTribute)
            try next.apply(XCTUnwrap(next.view(for: 3).suggestion()), by: 3)
            XCTAssertEqual(try JSONDecoder().decode(Deal.self, from: JSONEncoder().encode(next)), next)
        }
    }

    func testShangyouJokersAndGoldenFlowerLowAce() throws {
        let table = try Deal(.shangyou, seats: 4).table
        let jokers = try XCTUnwrap(table.combination([52, 53], goingOut: false))
        let twos = try XCTUnwrap(table.combination([1, 14, 27, 40], goingOut: false))
        XCTAssertTrue(jokers.beats(twos, sameLength: false))
        XCTAssertEqual(Poker.rank([0, 14, 28], flower: true), [2, 3])
        XCTAssertEqual(Poker.rank([0, 1, 2], flower: true), [4, 3])
    }

    func testTributeOrderResistanceAndOptOut() throws {
        func guan(_ deck: [Int], _ rules: CardRuleset?) throws -> Deal {
            try Deal(start: .init(variant: .guandan, deck: deck, scores: [3,-3,3,-3],
                                  number: 2, levels: [5,2], dealer: 0, previous: [0,2,1,3], customRules: rules))
        }
        var deck = Array(0..<108)
        deck.swapAt(106, 107)
        XCTAssertEqual(try guan(deck, nil).table.turn, 3)
        let higher = try guan(deck, .higherTribute)
        XCTAssertEqual(higher.table.turn, 1)
        XCTAssertEqual(higher.table.tribute.map(\.seat), [1,0,3,2])
        XCTAssertEqual(higher.table.tribute.first?.cards, [53])
        deck.swapAt(53, 52) // Both losers now have a small joker.
        XCTAssertEqual(try guan(deck, .higherTribute).table.turn, 3)
        deck.swapAt(52, 53)
        deck.swapAt(106, 3)
        XCTAssertTrue(try guan(deck, .higherTribute).table.tribute.isEmpty)
        for rules in Variant.shangyou.rulesets {
            let game = try Deal(start: .init(variant: .shangyou, deck: Array(0..<54), scores: [2,0,-2],
                                           number: 2, levels: [2,2], dealer: 1, previous: [0,1,2],
                                           customRules: rules == .standard ? nil : rules))
            XCTAssertEqual(game.table.tribute.isEmpty, rules == .noTribute)
        }
    }

    func testBottomMultiplierAndSweepPoints() throws {
        for rules in Variant.tractor.rulesets {
            var game = try Deal(.tractor, seats: 4, seed: 1, rules: rules)
            game.kitty = [4, 2, 3, 5, 6, 7, 8, 10] // Five points buried.
            game.hands = [[], [], [], []]
            for (seat, id) in [15, 21, 16, 18].enumerated() {
                game.playTrick([id, id + 54], by: seat)
            }
            XCTAssertEqual(game.table.captured, [0, rules == .flatBottom ? 10 : 20])
        }
        for rules in Variant.thirteen.rulesets {
            var game = try Deal(.thirteen, seats: 2, seed: 1, rules: rules)
            game.layouts = [Play(seat: 0, cards: [38,51,1, 3,4,5,6,7, 9,10,11,12,0]),
                            Play(seat: 1, cards: [14,27,2, 15,16,17,18,19, 20,21,22,23,24])]
            game.scoreLayouts()
            XCTAssertEqual(game.table.changes, rules == .noSweepBonus ? [3,-3] : [6,-6])
        }
    }

    func testSuitedBombsPublicTeamsAndShortRounds() throws {
        for rules in Variant.fiftyK.rulesets {
            let t = try Deal(.fiftyK, seats: 4, rules: rules).table
            let diamonds = try XCTUnwrap(t.combination([4,9,12], goingOut: false))
            let clubs = try XCTUnwrap(t.combination([17,22,25], goingOut: false))
            let mixed = try XCTUnwrap(t.combination([17,9,12], goingOut: false))
            XCTAssertEqual(clubs.beats(diamonds, sameLength: true), rules == .standard)
            XCTAssertTrue(diamonds.beats(mixed, sameLength: true))
        }
        for rules in Variant.redTen.rulesets {
            let game = try Deal(.redTen, seats: 5, seed: 15, rules: rules)
            for seat in 0..<5 {
                let view = game.view(for: seat)
                XCTAssertEqual(view.table.redHolders, rules == .openTeams ? game.redTeam : nil)
                XCTAssertEqual(Set(view.hand), Set(game.hands[seat]))
                XCTAssertTrue(view.table.revealed.isEmpty)
            }
        }
        for rules in Variant.goldenFlower.rulesets {
            var game = try Deal(.goldenFlower, seats: 3, seed: 9, rules: rules)
            try game.apply(.peek, by: game.table.turn)
            for _ in 1...(rules == .shortGame ? 9 : 18) {
                XCTAssertFalse(game.table.finished)
                try game.apply(.follow, by: game.table.turn)
            }
            XCTAssertTrue(game.table.finished)
            XCTAssertEqual(game.table.scores.reduce(0,+), 0)
        }
    }
}
