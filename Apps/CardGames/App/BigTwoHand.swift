import BigTwoCore
import CardKit
import PlayTogetherUI
import SwiftUI

/// A local gesture, scoped to the same turn and selection it started with.
/// No drag item is exported to other apps or to other players.
struct BigTwoDrag: Equatable {
    let source: PlayingCard
    let cards: [PlayingCard]
    private let position: BigTwoView
    private let selection: [PlayingCard]
    var location: CGPoint
    var armed = false

    init?(source: PlayingCard, hand: CardHand<PlayingCard>, view: BigTwoView, location: CGPoint) {
        guard view.canAct, hand.cards.contains(source), view.hand.contains(source) else { return nil }
        self.source = source
        position = view
        selection = hand.selected
        cards = hand.isSelected(source) ? hand.selected : [source]
        self.location = location
    }

    func legal(in view: BigTwoView, hand: CardHand<PlayingCard>, canPlay: Bool) -> Bool {
        canPlay && view == position && hand.selected == selection && view.canPlay(cards)
    }

    func drop(at point: CGPoint, target: CGRect, view: BigTwoView,
              hand: CardHand<PlayingCard>, canPlay: Bool) -> BigTwoMove? {
        guard target.contains(point), legal(in: view, hand: hand, canPlay: canPlay) else { return nil }
        return .play(cards)
    }
}

struct BigTwoHand: View {
    let view: BigTwoView
    let names: [String]
    let width: CGFloat
    let heightLimit: CGFloat?
    let canPlay: Bool
    let scrolls: Bool
    @Binding var hand: CardHand<PlayingCard>
    @Binding var passHint: Bool
    @Binding var drag: BigTwoDrag?
    let dropFrame: CGRect
    let play: (BigTwoMove) -> Void
    @Environment(\.dynamicTypeSize) private var textSize
    @Environment(\.cardFeedback) private var feedback

    @State private var interaction = HandInteraction()
    private var selected: [PlayingCard] { interaction.draft.map(cards) ?? hand.selected }
    private var legal: Bool { canPlay && view.canPlay(selected) }
    private var selectedIDs: Binding<[Int]> {
        Binding(get: { hand.selected.map(\.id) }, set: { ids in
            var draft = hand
            draft.clearSelection()
            for card in draft.cards where ids.contains(card.id) { draft.toggle(card) }
            passHint = false
            hand = draft
        })
    }

    private func cards(_ ids: [Int]) -> [PlayingCard] {
        hand.cards.filter { ids.contains($0.id) }
    }

    var body: some View {
        VStack(spacing: 8) {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    if let viewer = view.viewer {
                        BigTwoSeat(view: view, names: names, seat: viewer)
                    }
                    Text("第 \(view.handNumber) 局").font(.caption.monospacedDigit()).foregroundStyle(.secondary)
                }
                Spacer(minLength: 4)
                sorting
            }
            .disabled(interaction.isActive)
            HandRack(position: view, cards: hand.cards.map(\.id), width: width,
                     heightLimit: heightLimit, prefix: "bigtwo", label: { PlayingCard.standardDeck[$0].spoken },
                     selection: selectedIDs, interaction: $interaction, canSelect: true, canSwipe: canPlay && !scrolls,
                     accepts: { view.canPlay(cards($0)) }, play: { submit(.play(cards($0))); return true },
                     move: { move(PlayingCard.standardDeck[$0], by: $1) },
                     preview: showPreview, dropFrame: dropFrame, drop: drop)
            ZStack {
                // A shorter preview must not change whether the rack needs to scroll mid-gesture.
                if canPlay {
                    Text("轻点或横滑选牌，上滑或点“出牌”").hidden().accessibilityHidden(true)
                }
                HStack(spacing: 5) {
                    if interaction.rejected != nil {
                        Image(systemName: "exclamationmark.circle.fill").accessibilityHidden(true)
                    } else if legal {
                        Image(systemName: "checkmark.circle.fill").foregroundStyle(.tint).accessibilityHidden(true)
                    }
                    if let message {
                        Text(message).accessibilityIdentifier("bigtwo-selection")
                    } else if canPlay {
                        Text(scrolls ? "横滑选牌，点“出牌”" : "轻点或横滑选牌，上滑或点“出牌”")
                    }
                }
            }
            .font(.subheadline.weight(.medium))
            .foregroundStyle(interaction.rejected != nil ? Color.playWarning : legal ? Color.primary : .secondary)
            .multilineTextAlignment(.center)
            .frame(minHeight: 24)
            let layout = textSize.isAccessibilitySize ? AnyLayout(VStackLayout(spacing: 8))
                                                     : AnyLayout(HStackLayout(spacing: 10))
            layout {
                Button("提示", action: hint)
                    .disabled(!canPlay)
                    .accessibilityIdentifier("bigtwo-hint")
                Button("不出") {
                    guard canPlay, view.canPass else { return }
                    submit(.pass)
                }
                .disabled(!canPlay || !view.canPass)
                .accessibilityIdentifier("bigtwo-pass")
                Button {
                    feedback?.send(.select)
                    passHint = false
                    hand.clearSelection()
                } label: { Image(systemName: "arrow.uturn.backward") }
                .accessibilityLabel("清空选择")
                .disabled(selected.isEmpty && !passHint)
                .accessibilityIdentifier("bigtwo-clear")
                .buttonStyle(TableActionStyle(icon: true))
                Button("出牌") {
                    guard !interaction.isActive, legal else { return }
                    submit(.play(selected))
                }
                .buttonStyle(TableActionStyle(primary: true))
                .disabled(!legal)
                .accessibilityIdentifier("bigtwo-play")
            }
            .buttonStyle(TableActionStyle())
            .disabled(interaction.isActive)
        }
    }

    private func showPreview(_ source: Int?, at location: CGPoint, armed: Bool) {
        guard let source else { drag = nil; return }
        var preview = BigTwoDrag(source: PlayingCard.standardDeck[source], hand: hand, view: view, location: location)
        preview?.armed = armed
        drag = preview
    }

    private func drop(_ id: Int, at location: CGPoint) {
        let attempt = drag ?? BigTwoDrag(source: PlayingCard.standardDeck[id], hand: hand, view: view, location: location)
        if let move = attempt?.drop(at: location, target: dropFrame, view: view, hand: hand, canPlay: canPlay) {
            submit(move)
        }
    }

    private var sorting: some View {
        Menu {
            Button("按大小排序") { sort(bySuit: false) }
            Button("按花色排序") { sort(bySuit: true) }
            if selected.count == 1, let card = selected.first {
                Button("向左移", systemImage: "arrow.left") { move(card, by: -1) }
                    .disabled(hand.cards.first == card)
                Button("向右移", systemImage: "arrow.right") { move(card, by: 1) }
                    .disabled(hand.cards.last == card)
            }
            Divider()
            FeedbackControls()
        } label: {
            Label("理牌", systemImage: "arrow.up.arrow.down").frame(minWidth: 44, minHeight: 44)
        }
        .accessibilityIdentifier("bigtwo-sort")
    }

    private func move(_ card: PlayingCard, by offset: Int) {
        guard let index = hand.cards.firstIndex(of: card) else { return }
        hand.move(from: index, to: index + offset)
    }

    private func sort(bySuit: Bool) {
        let order = BigTwoRules.sorted(hand.cards)
        hand.sort { a, b in
            if bySuit && a.suit != b.suit { return a.suit.rawValue < b.suit.rawValue }
            return (order.firstIndex(of: a) ?? 0) < (order.firstIndex(of: b) ?? 0)
        }
    }

    private var message: LocalizedStringKey? {
        if interaction.ready { return "松开出牌" }
        if let ids = interaction.rejected {
            let attempt = cards(ids)
            if view.isOpening && !attempt.contains(BigTwoRules.openingCard) { return "首手须包含方块 3" }
            if let lead = view.lead, lead.cards.count != attempt.count { return "请出相同张数的牌" }
            if BigTwoRules.kind(of: attempt, lowAce: view.lowAce) == nil { return "请选择有效牌型" }
            return "牌太小，请出更大的牌"
        }
        if passHint && !interaction.isActive { return "没有更大的牌，可以不出" }
        if selected.isEmpty { return nil }
        if view.isOpening && view.canAct && !selected.contains(BigTwoRules.openingCard) {
            return "首手须包含方块 3"
        }
        guard let kind = BigTwoRules.kind(of: selected, lowAce: view.lowAce) else { return "请选择有效牌型" }
        if view.canAct && !view.canPlay(selected) { return "请出相同张数且更大的牌" }
        return kind.name
    }

    private func hint() {
        guard canPlay, let move = view.computerMove() else { return }
        var draft = hand
        draft.clearSelection()
        passHint = move == .pass
        if case .play(let cards) = move {
            for card in cards { draft.toggle(card) }
        }
        if hand.selected != draft.selected { feedback?.send(.select) }
        hand = draft
    }

    private func submit(_ move: BigTwoMove) {
        passHint = false
        hand.clearSelection()
        play(move)
    }
}

extension BigTwoKind {
    var name: LocalizedStringKey {
        switch self {
        case .single: "单张"
        case .pair: "对子"
        case .triple: "三张"
        case .straight: "顺子"
        case .flush: "同花"
        case .fullHouse: "葫芦"
        case .fourOfAKind: "四带一"
        case .straightFlush: "同花顺"
        }
    }
}

extension CardSuit {
    var spoken: String {
        switch self {
        case .diamonds: GameLanguage.text("方块")
        case .clubs: GameLanguage.text("梅花")
        case .hearts: GameLanguage.text("红桃")
        case .spades: GameLanguage.text("黑桃")
        }
    }
}

extension PlayingCard {
    var spoken: String { "\(suit.spoken) \(rank.label)" }
}
