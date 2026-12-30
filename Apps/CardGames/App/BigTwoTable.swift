import BigTwoCore
import CardKit
import PlayTogetherUI
import SwiftUI

/// This surface never needs the deal, the host or another player's hand.
struct BigTwoTable: View {
    let view: BigTwoView
    let priorScores: [Int]?
    let names: [String]
    let canPlay: Bool
    let pending: BigTwoMove?
    let play: (BigTwoMove) -> Void

    var body: some View {
        BigTwoSurface(view: view, priorScores: priorScores, names: names,
                      canPlay: canPlay && pending == nil, pending: pending, play: play)
            .id(DealIdentity(number: view.handNumber, viewer: view.viewer))
    }

    private struct DealIdentity: Hashable {
        let number: Int
        let viewer: Int?
    }
}

private struct BigTwoSurface: View {
    let view: BigTwoView
    let priorScores: [Int]?
    let names: [String]
    let canPlay: Bool
    let pending: BigTwoMove?
    let play: (BigTwoMove) -> Void
    @State private var order = CardHand<PlayingCard>()
    @State private var drag: BigTwoDrag?
    @State private var dropFrame = CGRect.zero
    @State private var handScroll = HandScroll()
    @State private var passHint = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.scenePhase) private var phase
    @Environment(\.dynamicTypeSize) private var textSize

    /// Filter immediately, including the first render of an arriving snapshot.
    private var hand: CardHand<PlayingCard> {
        var copy = order
        copy.update(view.hand)
        return copy
    }

    var body: some View {
        GeometryReader { proxy in
            #if canImport(SwiftUI, _version: 8.0.85)
            if #available(iOS 27.1, *),
               proxy.reservedRegions(kind: .division, layoutDirectionBehavior: .fixed).contains(where: { region in
                   let bounds = CGRect(origin: .zero, size: proxy.size)
                   let split = region.frame.intersection(bounds)
                   guard region.isActive, !split.isEmpty else { return false }
                   return split.width > split.height
                       ? min(split.minY, bounds.maxY - split.maxY) >= 44
                       : min(split.minX, bounds.maxX - split.maxX) >= 44
               }) {
                // Clip each preview to its own pane. No part of a face can cross the hinge.
                ArrangementView {
                    pane { publicArea(size: $0) }
                        .overlay { dragPreview(faceDown: true).clipped() }
                } secondary: {
                    pane(containsHand: true) { personalArea(width: $0.width) }.clipped()
                        .overlay { dragPreview().clipped() }
                }
                .arrangementViewStyle(.split)
            } else {
                layout(proxy.size)
            }
            #else
            layout(proxy.size)
            #endif
        }
        .onChange(of: canPlay) { drag = nil }
        .onChange(of: phase) { drag = nil }
        .onChange(of: view.hand, initial: true) { _, cards in
            drag = nil
            order.update(cards)
        }
        .onChange(of: view.moveCount) { old, new in
            drag = nil
            passHint = false
            if new < old { order = CardHand(view.hand) }
        }
    }

    @ViewBuilder private func dragPreview(faceDown: Bool = false) -> some View {
        if let drag, dropFrame.contains(drag.location), !reduceMotion, phase == .active, canPlay, view.canAct {
            DraggedCards(drag: drag, faceDown: faceDown)
                .allowsHitTesting(false)
                .accessibilityHidden(true)
                .privacySensitive()
        }
    }

    @ViewBuilder private func layout(_ size: CGSize) -> some View {
        let pad = PadTableLayout(size: size, isPad: UIDevice.current.userInterfaceIdiom == .pad,
                                 textSize: textSize, tallHand: true)
        if let pad, !pad.needsCompactSplit(cards: 13, controls: PadTableLayout.bigTwoControls,
                                           tableHeight: PadTableLayout.bigTwoTable + PadTableLayout.bigTwoInsets) {
            let hand = pad.handHeight(cards: 13, controls: PadTableLayout.bigTwoControls)
            let axis = pad.sideBySide ? AnyLayout(HStackLayout(spacing: 28)) : AnyLayout(VStackLayout(spacing: 16))
            HandScrollView(sizes: $handScroll) {
                axis {
                    let available = size.height - PadTableLayout.bigTwoInsets
                    let area = pad.sideBySide ? available : max(PadTableLayout.bigTwoTable, available - hand)
                    publicArea(size: CGSize(width: pad.tableWidth, height: area), large: true)
                    personalArea(width: pad.width, handLimit: hand - PadTableLayout.bigTwoControls)
                        .frame(width: pad.width)
                }
                .frame(width: pad.sideBySide ? size.width - 28 : pad.width)
                .frame(maxWidth: .infinity, minHeight: size.height - 20)
                .padding(.vertical, 10)
            }
            .overlay { dragPreview() }
            .environment(\.padTable, pad)
        } else if pad != nil || (size.width >= 640 && size.width > size.height * 1.18) {
            HStack(spacing: 0) {
                pane { publicArea(size: $0) }
                pane(containsHand: true) { personalArea(width: $0.width) }
            }
            .overlay { dragPreview() }
        } else {
            pane(containsHand: true) { size in
                VStack(spacing: 12) {
                    publicArea(size: size)
                    personalArea(width: size.width)
                }
            }
            .overlay { dragPreview() }
        }
    }

    private func pane<Content: View>(containsHand: Bool = false,
                                     @ViewBuilder content: @escaping (CGSize) -> Content) -> some View {
        GeometryReader { geometry in
            let width = max(1, min(800, geometry.size.width - 24))
            let height = max(0, geometry.size.height - 12)
            HandScrollView(sizes: containsHand ? $handScroll : .constant(HandScroll())) {
                content(CGSize(width: width, height: height))
                    .frame(width: width)
                    .frame(maxWidth: .infinity, minHeight: height)
                    .padding(.vertical, 6)
            }
        }
    }

    private func publicArea(size: CGSize, large: Bool = false) -> some View {
        PublicTrick(view: view, priorScores: priorScores, names: names, width: size.width,
                    height: large ? size.height : min(size.height, size.width > 500 ? 344 : 286),
                    drop: drop, dropFrame: $dropFrame)
            .accessibilityElement(children: .contain)
            .accessibilityIdentifier("bigtwo-table")
    }

    private var drop: DropStatus {
        guard canPlay && view.canAct && phase == .active && !handScroll.overflows else { return .inactive }
        guard let drag, drag.armed || dropFrame.contains(drag.location) else { return .available }
        guard drag.legal(in: view, hand: hand, canPlay: canPlay) else { return .invalid }
        return .targeted
    }

    @ViewBuilder private func personalArea(width: CGFloat, handLimit: CGFloat? = nil) -> some View {
        if priorScores == nil && (view.winner != nil || view.viewer == nil) {
            BigTwoScores(view: view, names: names)
        } else if phase == .active {
            VStack(spacing: 6) {
                if let pending {
                    switch pending {
                    case .play(let cards):
                        if view.canPlay(cards) {
                            Text("即将出牌 \(cards.map(\.label).joined(separator: " "))")
                                .font(.headline.monospacedDigit())
                                .accessibilityIdentifier("bigtwo-pending")
                        }
                    case .pass:
                        if view.canPass { Text("即将过牌") }
                    }
                }
                BigTwoHand(view: view, names: names, width: width, heightLimit: handLimit, canPlay: canPlay && view.canAct,
                           scrolls: handScroll.overflows,
                           hand: Binding(get: { hand }, set: { order = $0 }),
                           passHint: $passHint, drag: $drag, dropFrame: dropFrame, play: play)
            }
            .privacySensitive()
            .opacity(priorScores == nil ? 1 : 0)
            .accessibilityHidden(priorScores != nil)
            .allowsHitTesting(priorScores == nil)
        } else {
            Image(systemName: "hand.raised.fill")
                .font(.largeTitle)
                .frame(maxWidth: .infinity, minHeight: 180)
                .accessibilityHidden(true)
        }
    }
}

private struct DraggedCards: View {
    let drag: BigTwoDrag
    let faceDown: Bool

    var body: some View {
        GeometryReader { geometry in
            let bounds = geometry.frame(in: .global)
            let width = min(60, bounds.width / (1 + 0.6 * CGFloat(drag.cards.count - 1)))
            HStack(spacing: -width * 0.4) {
                ForEach(drag.cards) { card in
                    Group {
                        if faceDown { CardBack(label: "") }
                        else {
                            HandFace(id: card.id, width: width, exposed: card == drag.cards.last ? width : width * 0.6,
                                     selected: true, armed: drag.armed, rejected: !drag.armed)
                        }
                    }
                    .frame(width: width, height: width * 1.4)
                    .shadow(color: .black.opacity(0.32), radius: 5, y: 4)
                }
            }
            .environment(\.layoutDirection, .leftToRight)
            .position(x: drag.location.x - bounds.minX, y: drag.location.y - bounds.minY - width * 0.7)
        }
    }
}

private enum DropStatus {
    case inactive, available, targeted, invalid

    var message: LocalizedStringKey {
        switch self {
        case .inactive, .available: "拖到这里出牌"
        case .targeted: "松开出牌"
        case .invalid: "不能这样出牌"
        }
    }

    var color: Color {
        switch self {
        case .inactive: .clear
        case .available: .tableGold
        case .targeted: Color(red: 0.62, green: 1, blue: 0.83)
        case .invalid: Color(red: 1, green: 0.76, blue: 0.68)
        }
    }
}

struct BigTwoSeat: View {
    let view: BigTwoView
    let names: [String]
    let seat: Int
    var priorScores: [Int]?

    var body: some View {
        SeatBadge(count: view.counts[seat], active: view.turn == seat, local: seat == (view.viewer ?? 0)) {
            Text(verbatim: names.display(seat))
        } status: {
            if let last = view.lastPassedSeat, (last - seat + 4) % 4 < view.passes {
                PassedLabel()
            } else {
                Text("\((priorScores ?? view.scores)[seat]) 分")
            }
        }
        .accessibilityIdentifier("bigtwo-seat-\(seat)")
    }
}

private struct PublicTrick: View {
    let view: BigTwoView
    let priorScores: [Int]?
    let names: [String]
    let width: CGFloat
    let height: CGFloat
    @Environment(\.padTable) private var pad
    let drop: DropStatus
    @Binding var dropFrame: CGRect
    private var places: TableSeats { TableSeats(count: view.counts.count, viewer: view.viewer ?? 0) }

    var body: some View {
        CardTable(places: places, width: width, height: height,
                  turn: view.turn, showLocal: priorScores == nil && (view.winner != nil || view.viewer == nil)) { seat in
            BigTwoSeat(view: view, names: names, seat: seat, priorScores: priorScores)
        } center: { available in
            dropZone(width: available)
        } prompt: {
            if priorScores != nil {
                Text("本局结束").font(.headline).foregroundStyle(Color.tableGold)
            } else if let winner = view.winner {
                HStack {
                    Image(systemName: "trophy.fill").accessibilityHidden(true)
                    Text("\(names.display(winner)) 获胜")
                }
                .font(.title2.bold()).foregroundStyle(Color.tableGold)
                .accessibilityElement(children: .combine)
                .accessibilityIdentifier("bigtwo-winner")
            } else if let turn = view.turn {
                Group {
                    if view.canAct { Text("轮到你出牌") }
                    else { Text("轮到\(names.display(turn))出牌") }
                }
                .font(.headline).minimumScaleFactor(0.8)
                .foregroundStyle(view.canAct ? Color.tableGold : .white)
                .accessibilityIdentifier("bigtwo-turn")
            }
        }
    }

    private func dropZone(width: CGFloat) -> some View {
        let cardWidth = max(18, min(pad == nil ? 46 : min(height * 0.19, 88), width * 0.26))
        let play = view.lastPlay.map { TablePlay(seat: $0.seat, cards: $0.cards.map(\.id)) }
        return VStack(spacing: 5) {
            PlayedCards(play: play, places: places, available: max(1, width - 12),
                        compact: width < 225 || (pad != nil && height < 400))
                .opacity(view.lead == nil ? 0.55 : 1)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(Text(verbatim: view.lastPlay?.cards.map(\.spoken).joined(separator: ", ") ?? ""))
                .accessibilityIdentifier("bigtwo-pile")
                .accessibilityHidden(play == nil)
            if let last = view.lastPlay {
                VStack(spacing: 4) {
                    HStack(spacing: 5) {
                        Text(verbatim: names.display(last.seat)).lineLimit(1)
                        Text("·")
                        Text(last.kind.name)
                    }.accessibilityElement(children: .combine)
                    if let seat = view.lastPassedSeat {
                        if view.lead == nil { Text("三家都过，新一轮可自由出牌") }
                        else { Text("\(names.display(seat)) 不出，已过 \(view.passes) 家") }
                    }
                }
                .font(.subheadline.weight(.medium))
                .fixedSize(horizontal: false, vertical: true)
            } else {
                ZStack {
                    ForEach([-1, 1], id: \.self) { side in
                        CardBack(label: "").rotationEffect(.degrees(Double(side * 13)))
                            .offset(x: CGFloat(side) * cardWidth * 0.64, y: 4)
                            .accessibilityHidden(true)
                    }
                    let card = BigTwoRules.openingCard
                    CardFace(card, label: card.spoken).shadow(color: .black.opacity(0.32), radius: 4, y: 2)
                }
                .frame(width: cardWidth, height: cardWidth * 1.4)
                Text("首手须包含方块 3").font(.subheadline.weight(.medium))
            }
            if view.winner == nil || priorScores != nil {
                HStack(spacing: 6) {
                    Image(systemName: drop == .invalid ? "exclamationmark.circle" :
                          drop == .targeted ? "checkmark.circle.fill" : "hand.draw")
                        .accessibilityHidden(true)
                    Text(drop.message).accessibilityIdentifier("bigtwo-drop-zone")
                }
                .font(.subheadline.bold())
                .foregroundStyle(drop.color)
                .accessibilityHidden(drop == .inactive)
            }
        }
        .padding(6)
        .frame(maxWidth: .infinity)
        .background {
            let shape = RoundedRectangle(cornerRadius: 18)
            shape.fill(drop.color.opacity(drop == .targeted ? 0.16 : 0))
            shape.strokeBorder(drop.color.opacity(drop == .available ? 0.22 : 1),
                               style: StrokeStyle(lineWidth: drop == .available ? 1.5 : 2.5,
                                                  dash: drop == .available ? [7, 5] : []))
        }
        .onGeometryChange(for: CGRect.self) { $0.frame(in: .global) } action: { dropFrame = $0 }
    }
}

private extension Array where Element == String {
    func display(_ seat: Int) -> String {
        if indices.contains(seat), !self[seat].isEmpty { return self[seat] }
        return GameLanguage.text("玩家 \(seat + 1)")
    }
}

private struct BigTwoScores: View {
    let view: BigTwoView
    let names: [String]

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("第 \(view.handNumber) 局").font(.headline)
            ForEach(view.counts.indices, id: \.self) { seat in
                HStack {
                    Text(verbatim: names.display(seat)).lineLimit(2).fontWeight(.medium)
                    if seat == view.winner { Image(systemName: "crown.fill").foregroundStyle(.orange) }
                    Spacer()
                    Text.cardCount(view.counts[seat]).foregroundStyle(.secondary)
                    if view.winner != nil {
                        Text(verbatim: view.scoreChanges[seat].formatted(.number.sign(strategy: .always())))
                            .fontWeight(.semibold)
                    }
                    Text("\(view.scores[seat]) 分").bold()
                }
                .monospacedDigit()
                .accessibilityElement(children: .combine)
                .accessibilityIdentifier("bigtwo-score-\(seat)")
                if seat < view.counts.count - 1 { Divider() }
            }
        }
        .padding(16)
        .background(Color(uiColor: .secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 20))
    }
}
