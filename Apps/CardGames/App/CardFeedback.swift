import ChineseCards
import SwiftUI

extension ChineseCards.Table {
    // The closing card of a Tractor trick moves directly into previousTrick.
    var publicPlay: Play? {
        variant == .tractor ? trick.last ?? previousTrick.last : lead ?? last
    }
}

/// Only the public pile, turn and settled outcome are relevant. Never infer a play
/// from a private hand, unconfirmed submission, timer, or a revision alone.
struct FeedbackFrame: Equatable {
    let game: CardTitle
    let number: Int
    let step: Int
    let viewer: Int?
    let turn: Int?
    let play: TablePlay?
    let bomb: Bool
    let won: Bool
    // Keep only public information for the outgoing scoreboard. A player's
    // hand never needs to survive the move in the presentation state.
    let table: ChineseCards.Table?
    let bigTwoScores: [Int]?
    var stage: Stage? { table?.stage }

    init(_ position: CardPosition) {
        game = position.game
        number = position.handNumber
        step = position.moveCount
        turn = position.seat
        if let player = position.player {
            let t = player.table
            viewer = player.seat
            play = t.publicPlay.map { TablePlay(seat: $0.seat, cards: $0.cards) }
            bomb = t.leadCombination?.shape == .bomb
            table = t
            bigTwoScores = nil
            if t.variant == .shangyou || t.variant == .runFast || t.variant == .goldenFlower {
                won = t.finished && t.order.first == player.seat
            } else {
                won = t.finished && t.changes.indices.contains(player.seat) && t.changes[player.seat] > 0
            }
        } else {
            let view = position.visible
            viewer = view?.viewer
            play = view?.lastPlay.map { TablePlay(seat: $0.seat, cards: $0.cards.map(\.id)) }
            bomb = false
            table = nil
            bigTwoScores = view?.scores
            won = viewer != nil && viewer == view?.winner
        }
    }

    func cues(after old: Self) -> [CardCue] {
        guard game == old.game, viewer == old.viewer, let viewer else { return [] }
        if step == 0 && turn != nil && (old.turn == nil || (game.variant == .landlord && old.step == 2 && old.stage == .bid)) {
            return [.deal] // Rematch or a fresh deal after three zero bids.
        }
        guard number == old.number, step == old.step + 1, let actor = old.turn else { return [] }
        let local = actor == viewer
        var cues = [CardCue]()
        if let play, play != old.play, play.seat == actor {
            cues.append(.land(local: local, bomb: bomb))
        } else if (old.stage == .climb || old.stage == nil) && old.play != nil {
            cues.append(.pass(local: local))
        } else if old.stage == .arrange || old.stage == .bury {
            cues.append(.land(local: local, bomb: false))
        }
        if won { cues.append(.win) }
        else if turn == viewer && !local { cues.append(.turn) }
        return cues
    }
}

enum CardCue: Equatable, Sendable {
    case deal, select, sweep, ready, rejected, turn, win
    case land(local: Bool, bomb: Bool), pass(local: Bool)

    enum Pulse { case selection, light, soft, medium, warning, success }

    var pulse: Pulse? {
        switch self {
        case .select, .sweep: .selection
        case .ready, .turn, .deal: .light
        case .rejected: .warning
        case .land(true, let bomb): bomb ? .medium : .soft
        case .win: .success
        default: nil
        }
    }

    var sound: CardSound? {
        switch self {
        case .select: .tick
        case .sweep: .brush
        case .ready: nil
        case .rejected: .muted
        case .deal: .deal
        case .land(_, let bomb): bomb ? .heavy : .land
        case .pass: .pass
        case .turn: .turn
        case .win: .win
        }
    }
}

/// One cue per gesture milestone. Rapid computer turns share a quieter cadence.
struct CueLimiter {
    private var sweep: Duration?
    private var opponent: Duration?

    mutating func admit(_ cue: CardCue, at now: Duration) -> Bool {
        switch cue {
        case .sweep:
            if let sweep, now - sweep < .milliseconds(75) { return false }
            sweep = now
        case .land(false, _), .pass(false):
            if let opponent, now - opponent < .milliseconds(700) { return false }
            opponent = now
        case .deal: sweep = nil; opponent = nil
        default: break
        }
        return true
    }
}

extension EnvironmentValues {
    @Entry var cardFeedback: CardFeedback?
}

struct FeedbackControls: View {
    // Reuse the original preference, including a previous explicit opt-out.
    @AppStorage(CardFeedback.soundKey, store: CardTestRun.defaults) private var sounds = true
    @AppStorage(CardFeedback.hapticKey, store: CardTestRun.defaults) private var haptics = true

    var body: some View {
        Toggle("游戏音效", isOn: $sounds).accessibilityIdentifier("card-sounds")
        Toggle("触感反馈", isOn: $haptics).accessibilityIdentifier("card-haptics")
    }
}

@MainActor
final class CardFeedback {
    static let soundKey = "bigTwo.sounds"
    static let hapticKey = "card.haptics"
    private let audio = CardAudio()
    private let start = ContinuousClock.now
    private var limiter = CueLimiter()
    private let selection = UISelectionFeedbackGenerator()
    private let light = UIImpactFeedbackGenerator(style: .light)
    private let soft = UIImpactFeedbackGenerator(style: .soft)
    private let medium = UIImpactFeedbackGenerator(style: .medium)
    private let notification = UINotificationFeedbackGenerator()

    private var pending: Task<Void, Never>?
    private var dealTap: Task<Void, Never>?

    func stop() {
        pending?.cancel()
        dealTap?.cancel()
    }

    func transition(_ cues: [CardCue]) {
        pending?.cancel()
        pending = nil
        guard let first = cues.first else { return }
        send(first)
        guard cues.count > 1, let followUp = cues.last else { return }
        pending = Task { [weak self] in
            do { try await Task.sleep(for: .milliseconds(265)) } catch { return }
            self?.send(followUp)
        }
    }

    func send(_ cue: CardCue) {
        guard limiter.admit(cue, at: start.duration(to: .now)) else { return }
        let defaults = CardTestRun.defaults
        if let sound = cue.sound, defaults.object(forKey: Self.soundKey) as? Bool != false {
            Task { await audio.play(sound) }
        }
        if cue == .deal {
            dealTap?.cancel()
            dealTap = Task { [weak self] in
                do { try await Task.sleep(for: .milliseconds(210)) } catch { return }
                self?.pulse(.light)
            }
        } else {
            dealTap?.cancel()
            pulse(cue.pulse)
        }
    }

    private func pulse(_ pulse: CardCue.Pulse?) {
        guard CardTestRun.defaults.object(forKey: Self.hapticKey) as? Bool != false else { return }
        switch pulse {
        case .selection: selection.selectionChanged()
        case .light: light.impactOccurred()
        case .soft: soft.impactOccurred()
        case .medium: medium.impactOccurred()
        case .warning: notification.notificationOccurred(.warning)
        case .success: notification.notificationOccurred(.success)
        case nil: break
        }
    }
}

/// A missing frame is a break in continuity, including a reconnect or time
/// spent in the background. Returning to a saved table establishes a baseline.
enum FeedbackState: Equatable {
    case silent
    case lobby(UUID)
    case playing(UUID?, FeedbackFrame)

    /// Keep the preceding scoreboard only for a continuous, public closing play.
    /// A resume, a showdown or a reduced-motion transition goes straight to results.
    func landing(after old: Self, reduced: Bool) -> FeedbackFrame? {
        guard !reduced, case .playing(_, let previous) = old, case .playing(_, let frame) = self,
              frame.turn == nil, frame.play != nil, case .land = cues(after: old).first else { return nil }
        return previous
    }

    func cues(after old: Self) -> [CardCue] {
        guard case let .playing(room, frame) = self else { return [] }
        switch old {
        case .lobby(let id) where id == room && frame.step == 0: return [.deal]
        case .playing(let id, let before) where id == room: return frame.cues(after: before)
        default: return []
        }
    }
}
