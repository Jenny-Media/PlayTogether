import AVFoundation
import ChineseCards
import XCTest
@testable import CardGames

final class CardFeedbackTests: XCTestCase {
    func testShortEffectsDecodeAndAreDistinct() throws {
        let samples = CardSound.allCases.map { $0.sample() }
        XCTAssertEqual(Set(samples).count, samples.count)
        for sample in samples {
            let player = try AVAudioPlayer(data: sample)
            XCTAssertTrue((0.03...0.25).contains(player.duration))
            XCTAssertEqual(player.numberOfChannels, 1)
        }
    }

    func testComputerAndSweepLimitsAreIndependentOfTurnAndRejection() {
        var limiter = CueLimiter()
        XCTAssertTrue(limiter.admit(.sweep, at: .zero))
        XCTAssertFalse(limiter.admit(.sweep, at: .milliseconds(30)))
        XCTAssertTrue(limiter.admit(.sweep, at: .milliseconds(75)))
        XCTAssertTrue(limiter.admit(.pass(local: false), at: .milliseconds(100)))
        XCTAssertFalse(limiter.admit(.land(local: false, bomb: false), at: .milliseconds(540)))
        XCTAssertTrue(limiter.admit(.turn, at: .milliseconds(540)))
        XCTAssertTrue(limiter.admit(.rejected, at: .milliseconds(550)))
        XCTAssertTrue(limiter.admit(.land(local: false, bomb: false), at: .milliseconds(980)))
        XCTAssertNil(CardCue.land(local: false, bomb: true).pulse)
        XCTAssertNil(CardCue.pass(local: true).pulse)
        XCTAssertNil(CardCue.ready.sound)
        XCTAssertEqual(CardCue.land(local: true, bomb: true).pulse, .medium)
        XCTAssertEqual(CardCue.land(local: true, bomb: true).sound, .heavy)
    }
}

extension CardFeedbackTests {
    func testPublicFeedbackThroughAllTenGames() throws {
        for game in CardTitle.all {
            var match = try game.variant.map { CardMatch(practice: try Deal($0, seats: game.seats, seed: 0)) }
                ?? CardMatch(practiceSeed: 6)
            for _ in 0..<500 {
                guard let actor = match.view(for: 0).seat else { break }
                let before = (0..<match.seatCount).map { match.view(for: $0) }
                let move = try XCTUnwrap(before[actor].computerMove(), game.id)
                try match.apply(move, by: actor)
                for (viewer, state) in before.enumerated() {
                    let next = match.view(for: viewer)
                    let old = FeedbackFrame(state), new = FeedbackFrame(next)
                    let cues = new.cues(after: old)
                    XCTAssertTrue(new.cues(after: new).isEmpty)
                    XCTAssertFalse(cues.contains(.land(local: viewer != actor, bomb: new.bomb)))
                    switch move {
                    case .play, .action(.play), .action(.declare):
                        XCTAssertEqual(cues.first, .land(local: viewer == actor, bomb: new.bomb), game.id)
                    case .pass, .action(.pass):
                        XCTAssertEqual(cues.first, .pass(local: viewer == actor), game.id)
                    case .action(.peek): XCTAssertTrue(cues.isEmpty)
                    default: break
                    }
                    if new.step != 0 {
                        XCTAssertEqual(cues.contains(.turn), next.canAct && viewer != actor, game.id)
                    }
                    if let t = state.player?.table, let result = next.player?.table {
                        let closing = result.finished && (t.stage == .climb || t.stage == .trick)
                        let live = FeedbackState.playing(nil, old)
                        let end = FeedbackState.playing(nil, new)
                        XCTAssertEqual(end.landsFinalPlay(after: live, reduced: false), closing)
                        XCTAssertFalse(end.landsFinalPlay(after: live, reduced: true))
                        XCTAssertFalse(end.landsFinalPlay(after: .silent, reduced: false))
                    }
                    if next.seat == nil {
                        let winner: Bool
                        if let t = next.player?.table {
                            switch t.variant {
                            case .runFast, .shangyou, .goldenFlower: winner = t.order.first == viewer
                            default: winner = t.changes[viewer] > 0
                            }
                        } else { winner = next.visible?.winner == viewer }
                        XCTAssertEqual(cues.contains(.win), winner, game.id)
                    } else { XCTAssertFalse(cues.contains(.win)) }
                }
            }
            let final = FeedbackFrame(match.view(for: 0))
            XCTAssertNil(final.turn, game.id)
            let next = FeedbackFrame(try match.nextRound().view(for: 0))
            XCTAssertEqual(next.cues(after: final), [.deal], game.id)
        }
    }

    func testNoReplayOnResumeSeatChangeOrSkippedMoves() throws {
        var match = CardMatch(practiceSeed: 6)
        let room = UUID()
        let first = FeedbackFrame(match.view(for: 0))
        let opened = FeedbackState.playing(room, first)
        XCTAssertEqual(opened.cues(after: .lobby(room)), [.deal])
        XCTAssertTrue(opened.cues(after: .silent).isEmpty)
        XCTAssertTrue(opened.cues(after: .lobby(UUID())).isEmpty)
        let seat = try XCTUnwrap(first.turn)
        try match.apply(XCTUnwrap(match.view(for: seat).computerMove()), by: seat)
        let second = FeedbackFrame(match.view(for: 0))
        XCTAssertTrue(FeedbackState.playing(UUID(), second).cues(after: opened).isEmpty)
        XCTAssertTrue(FeedbackFrame(match.view(for: 1)).cues(after: first).isEmpty)
        let next = try XCTUnwrap(second.turn)
        try match.apply(XCTUnwrap(match.view(for: next).computerMove()), by: next)
        XCTAssertTrue(FeedbackFrame(match.view(for: 0)).cues(after: first).isEmpty)
    }

    func testThreePassesRedealOnlyOnceAndAReplayStaysQuiet() throws {
        var match = CardMatch(practice: try Deal(.landlord, seats: 3, seed: 1))
        for i in 0...2 {
            let old = FeedbackFrame(match.view(for: 0))
            try match.apply(.action(.bid(0)), by: try XCTUnwrap(old.turn))
            let new = FeedbackFrame(match.view(for: 0))
            XCTAssertEqual(new.cues(after: old), i == 2 ? [.deal] : [])
            XCTAssertTrue(new.cues(after: new).isEmpty)
        }
    }
}
