import CardKit
import ChineseCards
import PlayTogetherUI
import SwiftUI

private let suits = CardSuit.allCases
private let faces = PlayingCard.standardDeck
private let gold = Color(red: 1, green: 0.86, blue: 0.54)

private func label(_ id: Int) -> String {
    let face = id % 54
    if faces.indices.contains(face) { return faces[face].label }
    return face == 52 ? GameLanguage.text("小王") : GameLanguage.text("大王")
}

private func spokenCard(_ id: Int) -> String {
    let face = id % 54
    return faces.indices.contains(face) ? faces[face].spoken : label(id)
}

private func spokenCards(_ cards: [Int]) -> String {
    cards.map(spokenCard).joined(separator: ", ")
}

private func labels(_ cards: [Int]) -> String {
    cards.map(label).joined(separator: "  ")
}

private func guanDanLabel(_ play: Combination, count: Int, level: Int) -> String {
    func rank(_ value: Int) -> String {
        switch value {
        case 1, 14: "A"
        case 11: "J"
        case 12: "Q"
        case 13: "K"
        case 15: "2"
        case 16: (2...14).contains(level) ? rank(level) : "—"
        case 17: GameLanguage.text("小王")
        case 18: GameLanguage.text("大王")
        default: String(value)
        }
    }
    func run(_ length: Int) -> String {
        rank(play.power - length + 1) + "–" + rank(play.power)
    }
    switch play.shape {
    case .set:
        let kind = count == 1 ? GameLanguage.text("单张") : count == 2 ? GameLanguage.text("对子") : GameLanguage.text("三张")
        return kind + " · " + rank(play.power)
    case .straight: return GameLanguage.text("顺子") + " · " + run(5)
    case .pairs: return GameLanguage.text("三连对") + " · " + run(3)
    case .triples: return GameLanguage.text("两连三") + " · " + run(2)
    case .attached: return GameLanguage.text("三带对") + " · " + rank(play.power)
    case .bomb where play.tier == 21: return GameLanguage.text("四王")
    case .bomb where play.tier == 11: return GameLanguage.text("同花顺") + " · " + run(5)
    case .bomb: return GameLanguage.text("炸弹") + " · \(count) × " + rank(play.power)
    case .plane, .four: return "" // Not Guan Dan shapes.
    }
}

extension Combination.Shape {
    /// Name the resolved play. Run Fast allows two unrelated cards with a triple.
    func selectionName(in variant: Variant, count: Int) -> LocalizedStringKey {
        switch self {
        case .set: count == 1 ? "单张" : count == 2 ? "对子" : "三张"
        case .straight: "顺子"
        case .bomb where count == 2 && variant == .redTen: "双红十"
        case .bomb where count == 2 && (variant == .landlord || variant == .shangyou): "王炸"
        case .bomb: "炸弹"
        case .pairs: "连对"
        case .triples: "连三"
        case .plane: "飞机"
        case .attached where count == 4: "三带一"
        case .attached: variant == .runFast ? "跑得快三带二" : "三带二"
        case .four where count == 8: "四带两对"
        case .four where count == 7: "四带三"
        case .four: "四带二"
        }
    }
}

private extension PlayRejection {
    var message: LocalizedStringKey {
        switch self {
        case .openingSpadeThree: "首手须包含黑桃 3"
        case .highestSingle: "须出手中最大的单张"
        case .tooLow: "牌太小，请出更大的牌"
        case .unbeatable: "没有更大的牌，可以不出"
        case .wrongShape: "请用相同牌型或炸弹"
        case .beatPair: "请出更大的对子或炸弹"
        case .trickLead: "请领出单张、对子或拖拉机"
        case .matchCount: "请出相同张数的牌"
        case .followSuit: "请先跟足同门的牌"
        case .followPair: "请跟同门对子"
        case .followTrain: "请跟同门拖拉机"
        case .usePairs: "请跟足同门对子"
        case .invalid: "请选择有效牌型"
        }
    }
}

struct FamilyTable: View {
    let player: PlayerView
    let names: [String]
    let ready: Bool
    let priorTable: ChineseCards.Table?
    private var landing: Bool { priorTable != nil }
    let submit: (CardAction) -> Void
    @State private var selection = [Int]()
    @State private var passHint = false
    @State private var interaction = HandInteraction()
    @State private var handScroll = HandScroll()
    @State private var choosingPlay = false
    @Environment(\.scenePhase) private var phase
    @Environment(\.dynamicTypeSize) private var textSize
    @Environment(\.cardFeedback) private var feedback
    @ScaledMetric(relativeTo: .subheadline) private var seatWidth: CGFloat = 92
    @ScaledMetric(relativeTo: .subheadline) private var summaryHeight: CGFloat = 38
    private var showingResults: Bool { t.finished && !landing }
    private var t: ChineseCards.Table { player.table }
    private var active: Bool { ready && player.canAct }
    private var arranging: Bool { t.stage == .arrange }
    private var selected: [Int] { interaction.draft ?? selection }
    private var choice: CardAction {
        switch t.stage {
        case .arrange: .arrange(selected)
        case .bury: .bury(selected)
        default: .play(selected)
        }
    }

    var body: some View {
        GeometryReader { proxy in
            #if canImport(SwiftUI, _version: 8.0.85)
            if #available(iOS 27.1, *),
               proxy.reservedRegions(kind: .division, layoutDirectionBehavior: .fixed)
                .contains(where: { $0.isActive && !$0.frame.intersection(CGRect(origin: .zero, size: proxy.size)).isEmpty }) {
                ArrangementView {
                    shared().clipped()
                } secondary: {
                    if !t.finished { personal().clipped() }
                }.arrangementViewStyle(.split)
            } else { layout(proxy.size) }
            #else
            layout(proxy.size)
            #endif
        }
        .foregroundStyle(.white)
        .onChange(of: player.hand) { reset() }
        .onChange(of: t.number) { reset() }
        .onChange(of: t.step) { if !player.canAct { reset() } }
    }

    private var playStage: Bool { t.stage == .climb || t.stage == .trick || landing }
    private var hasHandHeader: Bool { playStage || t.stage == .trump || t.stage == .bury }
    private var places: TableSeats {
        TableSeats(count: t.counts.count, viewer: t.counts.indices.contains(player.seat) ? player.seat : 0)
    }

    // HandRows preserves row membership as cards leave. Reserve the original
    // number of rows until the rack itself coalesces the last five cards.
    var padDealSize: Int {
        let counts = (priorTable ?? t).counts
        if counts.indices.contains(player.seat), counts[player.seat] <= 5 { return 5 }
        return openingDealSize
    }

    private var openingDealSize: Int {
        switch t.variant {
        case .tractor: return 33
        case .guandan, .fiftyK: return 27
        case .landlord: return t.landlord == player.seat ? 20 : 17
        case .runFast: return 16
        case .shangyou:
            // Deal distributes the remainder to the first seats.
            let seats = max(1, t.counts.count)
            return 54 / seats + (player.seat < 54 % seats ? 1 : 0)
        case .thirteen: return 13
        case .redTen: return t.counts.count == 5 ? 10 : 13
        case .goldenFlower: return 3
        }
    }

    private var padControls: CGFloat {
        switch t.stage {
        case .arrange: PadTableLayout.controls + 84
        case .compare: PadTableLayout.controls + 62
        case .trump: Self.trumpControls
        default: PadTableLayout.controls
        }
    }

    private static let trumpControls = PadTableLayout.controls + 30

    @ViewBuilder private func layout(_ size: CGSize) -> some View {
        let pad = PadTableLayout(size: size, isPad: UIDevice.current.userInterfaceIdiom == .pad,
                                 textSize: textSize, tallHand: [.guandan, .tractor, .fiftyK, .thirteen].contains(t.variant))
        // Keep the same panes from choosing trump through burying the bottom eight.
        let controls = t.variant == .tractor ? Self.trumpControls : padControls
        let split = !showingResults && pad?.needsCompactSplit(cards: openingDealSize, controls: controls) == true
        if let pad, !showingResults, !split {
            let hand = pad.handHeight(cards: padDealSize, controls: padControls)
            let inline = t.counts.indices.contains(player.seat)
            let axis = pad.sideBySide ? AnyLayout(HStackLayout(spacing: 0)) : AnyLayout(VStackLayout(spacing: 0))
            axis {
                shared(tableWidth: pad.tableWidth, inline: inline, pad: pad)
                if !t.finished {
                    personal(inline: inline, pad: pad).frame(width: pad.width + 28, height: hand)
                } else if landing {
                    Color.clear.frame(width: pad.width + 28, height: hand).accessibilityHidden(true)
                }
            }
            .frame(width: pad.sideBySide ? size.width : pad.width + 28)
            .frame(maxWidth: .infinity)
            .environment(\.padTable, pad)
        } else {
            standardLayout(size, compactSplit: split)
        }
    }

    private func standardLayout(_ size: CGSize, compactSplit: Bool) -> some View {
        let wide = compactSplit || (size.width > 620 && size.width > size.height * 1.12)
        let grouped = !wide && size.width >= 700 && size.height > 900 && !showingResults && textSize <= .xLarge
        let longHand = [.guandan, .tractor, .fiftyK].contains(t.variant) || arranging
        let height: CGFloat = grouped ? (longHand ? 850 : 720) : size.height
        let inline = !wide && hasHandHeader && t.counts.indices.contains(player.seat) && size.width >= 350 && textSize <= .xLarge
        let shortHand = (t.variant == .shangyou && t.counts.count == 6) || (t.variant == .redTen && t.counts.count == 5)
        let tableHeight: CGFloat
        if longHand {
            tableHeight = height * 0.4
        } else if t.variant == .goldenFlower || shortHand {
            tableHeight = min(height * 0.66, height - 244)
        } else {
            tableHeight = max(height * 0.4, min(height * 0.5, height - 348))
        }
        let axis = wide ? AnyLayout(HStackLayout(spacing: 0)) : AnyLayout(VStackLayout(spacing: 0))
        return axis {
            shared(tableWidth: grouped ? 800 : 660, inline: inline)
                // Keep 305 pt plus the two 12 pt margins for Tractor's eleven ranks.
                .frame(width: compactSplit ? min(size.width / 2, size.width - 329) : nil,
                       height: wide || showingResults ? nil : max(148, tableHeight))
            if !t.finished { personal(inline: inline) }
            else if landing { Color.clear.accessibilityHidden(true) }
        }
        .frame(maxWidth: grouped ? 920 : .infinity, maxHeight: height)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private func name(_ seat: Int) -> String { names.indices.contains(seat) ? names[seat] : "—" }

    private func shared(tableWidth: CGFloat = 660, inline: Bool = false, pad: PadTableLayout? = nil) -> some View {
        GeometryReader { pane in
            // A retained play and its caption can push the prompt out of the
            // scroll viewport after the other players pass.
            let pinTurn = (pad != nil && (pane.size.height < 380 || textSize > .large)) ||
                (t.variant == .tractor && landing) || t.stage == .trick || (t.variant == .guandan && !showingResults &&
                (pane.size.height < 300 || textSize > .large))
            VStack(spacing: 0) {
                tableScroll(tableWidth: tableWidth, inline: inline, pinTurn: pinTurn, pad: pad)
                if pinTurn {
                    HStack(spacing: 12) {
                        if let opening = t.trick.first {
                            trickLead(opening)
                            Spacer(minLength: 0)
                        }
                        turnPrompt
                    }
                    .font(.subheadline.bold())
                    .lineLimit(2).minimumScaleFactor(0.8)
                    .padding(.vertical, 5).padding(.horizontal, 14)
                    .frame(maxWidth: tableWidth)
                }
            }
        }
    }

    private var turnPrompt: some View {
        let prompt = t.turn == player.seat ? GameLanguage.text("轮到你") : GameLanguage.text("轮到 \(name(t.turn))")
        return Text(verbatim: landing ? GameLanguage.text("本局结束") : prompt)
            .foregroundStyle(gold)
            .accessibilityIdentifier("family-turn")
    }

    /// Pin the opener independently of the scrollable play history and the last arrival.
    private func trickLead(_ play: Play) -> some View {
        let title = GameLanguage.text("领牌")
        let cards = play.cards
        let trump = GameLanguage.text("主牌")
        let prefix = t.trickLeadIsTrump ? "\(title) · \(trump)" : title
        let detail: String
        if cards.count <= 2 {
            detail = labels(cards)
        } else {
            let face = cards[0] % 54
            let suit = !t.trickLeadIsTrump && faces.indices.contains(face) ? faces[face].suit.symbol + " " : ""
            detail = suit + GameLanguage.text("连对") + " × \(cards.count / 2)"
        }
        return Text(verbatim: "\(prefix)  \(detail)")
            .layoutPriority(1)
            .accessibilityLabel(Text(verbatim: "\(prefix), \(spokenCards(cards))"))
            .accessibilityIdentifier("tractor-lead")
    }

    private func tableScroll(tableWidth: CGFloat, inline: Bool, pinTurn: Bool, pad: PadTableLayout?) -> some View {
        GeometryReader { proxy in
            ScrollView {
                VStack(spacing: 7) {
                    if showingResults {
                        Text("本局结束").font(.headline).foregroundStyle(gold)
                            .accessibilityIdentifier("family-turn")
                        LazyVGrid(columns: [GridItem(.adaptive(minimum: max(96, seatWidth)))], spacing: 8) {
                            ForEach(t.counts.indices, id: \.self) { seat in
                                VStack {
                                    seatName(seat).font(.subheadline.bold())
                                    seatStatus(seat)
                                }
                                .frame(maxWidth: .infinity, minHeight: 52).padding(4)
                                .background(.black.opacity(0.19), in: RoundedRectangle(cornerRadius: 12))
                                .accessibilityElement(children: .combine)
                                .accessibilityIdentifier("family-seat-\(seat)")
                            }
                        }
                    }
                    tableInfo(priorTable ?? t, large: pad != nil).font(pad == nil ? .subheadline : .headline)
                    if !showingResults {
                        let infoHeight: CGFloat = switch t.variant {
                        case .landlord: pad == nil ? 25 : 52
                        case .guandan, .fiftyK, .goldenFlower: 25
                        case .tractor: 50
                        default: 0
                        }
                        let padding: CGFloat = pad == nil ? (pinTurn ? 10 : 18) : 38
                        let limit = pad == nil ? CGFloat(510) : proxy.size.height
                        let height = max(140, min(limit, proxy.size.height - infoHeight - padding - (inline ? 0 : 34)))
                        let positions = TableSeats(count: t.counts.count, viewer: places.bottom, flankPair: pad != nil)
                        CardTable(places: positions, width: max(1, min(tableWidth, proxy.size.width - 20)),
                                  height: height, turn: t.finished ? nil : t.turn, showLocal: !inline) { seat in
                            seatBadge(seat, showRole: pad != nil && seat != places.bottom)
                        } center: { width in
                            latestPlay(width: width, compact: height < 296, positions: positions)
                        } prompt: {
                            if !pinTurn { turnPrompt }
                        }
                        .id(t.number)
                    }
                    if !landing { publicPlays }
                    if showingResults { latestPlay(width: min(600, proxy.size.width - 20), compact: true) }
                }
                .padding(.vertical, pinTurn ? 5 : 9).padding(.horizontal, 10)
                .frame(maxWidth: tableWidth + 20).frame(maxWidth: .infinity)
            }.scrollBounceBehavior(.basedOnSize)
        }
    }

    private func seatBadge(_ seat: Int, showRole: Bool = false) -> some View {
        SeatBadge(count: t.counts[seat], active: !t.finished && seat == t.turn, local: seat == places.bottom) {
            seatName(seat, crown: !showRole)
        } status: {
            if showRole && seat == t.landlord {
                Label("地主", systemImage: "crown.fill").foregroundStyle(gold)
            }
            seatStatus(seat)
        }
        .accessibilityIdentifier("family-seat-\(seat)")
    }

    private func seatName(_ seat: Int, crown: Bool = true) -> some View {
        HStack(spacing: 3) {
            if t.redHolders?.contains(seat) == true {
                Image(systemName: "10.circle.fill").foregroundStyle(gold).accessibilityLabel("持有红十")
            }
            if crown && seat == t.landlord { Image(systemName: "crown.fill").foregroundStyle(gold).accessibilityLabel("地主") }
            if [.guandan, .tractor, .fiftyK].contains(t.variant) {
                TeamMark(seat: seat)
            }
            Text(verbatim: name(seat)).multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    @ViewBuilder private func seatStatus(_ seat: Int) -> some View {
        if showingResults && t.changes.indices.contains(seat) && t.scores.indices.contains(seat) {
            Text(verbatim: String(format: "%+d  ·  Σ %d", t.changes[seat], t.scores[seat]))
                .font(.headline.monospacedDigit()).foregroundStyle(t.changes[seat] > 0 ? gold : .white)
        } else if t.folded.contains(seat) { Text("弃牌") }
        else if t.variant == .goldenFlower && t.contributions.indices.contains(seat) {
            Text(verbatim: "\(t.seen.contains(seat) ? "◉" : "◌")  ·  \(t.contributions[seat])")
        } else if t.passed.contains(seat) { PassedLabel() }
        else if !arranging, let rank = (priorTable ?? t).order.firstIndex(of: seat) {
            Text(verbatim: "#\(rank + 1)")
        } else if arranging && t.order.contains(seat) {
            Image(systemName: "checkmark.circle.fill").accessibilityLabel("已摆好")
        }
    }

    @ViewBuilder private func tableInfo(_ t: ChineseCards.Table, large: Bool) -> some View {
        if t.variant == .landlord {
            if let landlord = t.landlord {
                if large {
                    HStack(spacing: 8) {
                        Text("地主底牌")
                        ForEach(t.bottom, id: \.self) { id in
                            Text(verbatim: label(id))
                                .font(.title3.bold())
                                .foregroundStyle((faces.indices.contains(id) ? faces[id].suit.isRed : id == 53)
                                                 ? Color(red: 0.73, green: 0.08, blue: 0.16) : .black)
                                .padding(.horizontal, 8).frame(minHeight: 34)
                                .background(.white, in: RoundedRectangle(cornerRadius: 6))
                        }
                        Text(verbatim: "×\(t.stake)").foregroundStyle(gold)
                    }
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel(Text(verbatim: GameLanguage.text("地主") + " \(name(landlord)), \(spokenCards(t.bottom)), ×\(t.stake)"))
                } else {
                    Text(verbatim: "♛ \(name(landlord))  ·  \(labels(t.bottom))  ·  ×\(t.stake)")
                        .accessibilityLabel(Text(verbatim: GameLanguage.text("地主") + " \(name(landlord)), \(spokenCards(t.bottom)), ×\(t.stake)"))
                }
            } else {
                Text("叫分")
                ForEach(t.bids.indices, id: \.self) { i in
                    Text(verbatim: "\(name((t.dealer + i) % 3))  ·  \(t.bids[i])")
                }
            }
        }
        if [.guandan, .tractor].contains(t.variant) {
            let level = t.levels.map { $0 == 14 ? "A" : ($0 == 13 ? "K" : ($0 == 12 ? "Q" : ($0 == 11 ? "J" : String($0)))) }
            let teams = Text(verbatim: "A · \(level[0])    B · \(level[1])    ♛ \(name(t.dealer))")
            if t.variant == .guandan && !t.finished {
                let activeRank = level[t.dealer % 2]
                let wild = Text("级牌 \(activeRank) · 百搭 ♥\(activeRank)")
                    .font(.subheadline.bold()).foregroundStyle(gold)
                    .accessibilityIdentifier("guandan-active-level")
                ViewThatFits(in: .horizontal) {
                    HStack(spacing: 14) { teams; wild }
                    VStack(spacing: 4) { teams; wild }
                }
            } else if t.variant == .tractor && t.stage != .trump && suits.indices.contains(t.trump) {
                let title = GameLanguage.text("主牌") + " "
                let trump = Text(verbatim: title + suits[t.trump].symbol)
                    .accessibilityLabel(Text(verbatim: title + suits[t.trump].spoken))
                ViewThatFits(in: .horizontal) {
                    HStack(spacing: 14) { teams; trump }
                    VStack(spacing: 4) { teams; trump }
                }
            } else { teams }
        }
        if [.tractor, .fiftyK].contains(t.variant) {
            Text(verbatim: "A  \(t.captured[0])  ·  B  \(t.captured[1])").monospacedDigit()
                .accessibilityIdentifier("family-captured")
        }
        if t.variant == .goldenFlower {
            Text(verbatim: GameLanguage.text("总分池") + "  \(t.pool)   ·   ×\(t.stake)")
        }
    }

    @ViewBuilder private var publicPlays: some View {
        ForEach(t.trick, id: \.seat) { item in line(item) }
        if !t.previousTrick.isEmpty {
            DisclosureGroup("上一轮") {
                ForEach(t.previousTrick, id: \.seat) { item in line(item) }
            }.tint(gold)
        }
        if !t.tribute.isEmpty {
            DisclosureGroup("进贡与还贡") {
                ForEach(t.tribute, id: \.seat) { item in line(item) }
            }.tint(gold)
        }
        if !t.bottom.isEmpty && t.variant == .tractor {
            Text(verbatim: GameLanguage.text("底牌") + "  " + labels(t.bottom))
                .accessibilityLabel(Text(verbatim: GameLanguage.text("底牌") + " " + spokenCards(t.bottom)))
        }
        ForEach(t.revealed, id: \.seat) { item in
            if t.variant == .thirteen {
                VStack {
                    Text(verbatim: name(item.seat)).foregroundStyle(gold)
                    rows(item.cards)
                }
            } else { line(item) }
        }
    }

    private func latestPlay(width: CGFloat, compact: Bool, positions: TableSeats? = nil) -> some View {
        let play = t.publicPlay
        let stale = t.variant == .tractor ? t.trick.isEmpty : t.lead == nil
        return VStack(spacing: 4) {
            PlayedCards(play: play.map { TablePlay(seat: $0.seat, cards: $0.cards) },
                        places: positions ?? places, available: max(1, width), compact: compact)
                .opacity(stale && !t.finished ? 0.55 : 1)
                .accessibilityHidden(true)
            if let play {
                ViewThatFits(in: .horizontal) {
                    HStack(spacing: 6) { caption(play, inline: true) }
                    VStack(spacing: 2) { caption(play) }
                }
                .font(.subheadline.weight(.medium))
                .fixedSize(horizontal: false, vertical: true)
                .opacity(landing ? 0 : 1)
                if stale && !t.finished { Text("重新领出").font(.footnote).foregroundStyle(gold) }
            } else {
                HStack(spacing: 9) {
                    ForEach(["club", "diamond", "heart", "spade"], id: \.self) { suit in
                        Image(systemName: "suit.\(suit).fill")
                    }
                }
                .font(.title3).foregroundStyle(.white.opacity(0.19)).accessibilityHidden(true)
            }
        }
    }

    @ViewBuilder private func caption(_ play: Play, inline: Bool = false) -> some View {
        Text(verbatim: name(play.seat)).fontWeight(.semibold)
            .accessibilityLabel(Text(verbatim: "\(name(play.seat)), \(spokenCards(play.cards))"))
            .accessibilityIdentifier("family-last")
        if let combination = t.leadCombination {
            if inline { Text(verbatim: "·").accessibilityHidden(true) }
            // Older hosts only supply a reliable level during a live hand.
            if t.variant == .guandan {
                if let level = t.leadLevel ?? (t.finished ? nil : t.level) {
                    Text(verbatim: guanDanLabel(combination, count: play.cards.count, level: level))
                        .foregroundStyle(gold)
                        .accessibilityIdentifier("family-lead-shape")
                }
            } else {
                Text(combination.shape.selectionName(in: t.variant, count: play.cards.count))
                    .foregroundStyle(.white.opacity(0.83))
            }
        }
    }

    private func line(_ play: Play) -> some View {
        Text(verbatim: "\(name(play.seat))   \(labels(play.cards))").fontWeight(.semibold)
            .accessibilityLabel(Text(verbatim: "\(name(play.seat)), \(spokenCards(play.cards))"))
    }

    private func personal(inline: Bool = false, pad: PadTableLayout? = nil) -> some View {
        GeometryReader { proxy in
            let width = proxy.size.width
            VStack(spacing: 0) {
                if inline {
                    HStack(spacing: 8) {
                        seatBadge(places.bottom)
                            .frame(maxWidth: playStage ? width * 0.41 : nil, alignment: .leading)
                        Spacer(minLength: 0)
                        if playStage {
                            summary(width: width, inline: true)
                                .opacity(active && phase == .active ? 1 : 0)
                                .accessibilityHidden(!active || phase != .active)
                        }
                    }
                    .frame(minHeight: 24)
                    .padding(.horizontal, 14)
                    // A top-row swipe can travel beyond the hand's scroll bounds.
                    .zIndex(1)
                    .allowsHitTesting(false)
                }
                HandScrollView(sizes: $handScroll) {
                    VStack(spacing: 10) {
                        if arranging && phase == .active { rows(selected) }
                        if phase == .active {
                            if player.hand.isEmpty && t.stage == .compare {
                                HStack {
                                    let width = pad.map { min($0.preferredFace, max(60, (proxy.size.height - 210) / 1.4)) } ?? 60
                                    ForEach(0..<3, id: \.self) { _ in CardBack(label: "").frame(width: width, height: width * 1.4) }
                                }
                            } else {
                                rack(size: proxy.size, pad: pad)
                            }
                        }
                        if active && arranging && selected.count == 13 && !player.accepts(choice) { Text("后一道不能弱于前一道。") }
                    }.padding(.horizontal, 12).padding(.vertical, inline ? 6 : 12).frame(maxWidth: pad == nil ? 920 : .infinity).frame(maxWidth: .infinity)
                }
                .defaultScrollAnchor(.bottom)
                .privacySensitive()
                if active || playStage {
                    VStack(spacing: 0) {
                        if !inline && phase == .active && playStage {
                            summary(width: width).padding(.horizontal, 8).opacity(active ? 1 : 0)
                        }
                        controls
                            .disabled(!active || interaction.isActive)
                            .buttonStyle(TableActionStyle())
                            .tint(gold)
                            .padding(.horizontal, 12).padding(.vertical, 9)
                            .frame(maxWidth: .infinity)
                    }
                    .allowsHitTesting(active)
                    .accessibilityHidden(!active)
                }
            }
        }
    }

    private func summary(width: CGFloat, inline: Bool = false) -> some View {
        // Never change the scroll budget during a sweep or rejection.
        let lines = inline || textSize >= .xxLarge || width < 350 ? 2 : 1
        return selectionSummary(inline: inline)
            .font(.subheadline.weight(.medium))
            .foregroundStyle(interaction.rejected != nil ? Color.playWarning : selected.isEmpty ? .white.opacity(0.82) : gold)
            .multilineTextAlignment(inline ? .trailing : .center)
            .lineLimit(lines, reservesSpace: !inline).minimumScaleFactor(0.75)
            .frame(minHeight: inline ? summaryHeight : nil, alignment: .trailing)
            .background {
                if inline && (interaction.rejected != nil || interaction.ready) {
                    RoundedRectangle(cornerRadius: 10).fill(Color(red: 0.02, green: 0.17, blue: 0.16))
                        .padding(.horizontal, -6)
                }
            }
            .privacySensitive()
            .accessibilityIdentifier("family-selection")
    }

    private func rows(_ cards: [Int]) -> some View {
        VStack(spacing: 5) {
            ForEach(0..<3, id: \.self) { row in
                let slice = Array(cards.dropFirst([0,3,8][row]).prefix(row == 0 ? 3 : 5))
                Text(verbatim: "\(row + 1)   " + labels(slice) + String(repeating: "  ·", count: (row == 0 ? 3 : 5) - slice.count))
                    .font(.subheadline.weight(.semibold))
                    .accessibilityLabel(Text(verbatim: "\(row + 1), \(spokenCards(slice))"))
            }
        }
    }

    private func selectionSummary(inline: Bool) -> Text {
        if interaction.ready { return Text("松开出牌") }
        if let cards = interaction.rejected, let reason = player.playRejection(for: cards) {
            return Text("\(Image(systemName: "exclamationmark.circle.fill")) \(Text(reason.message))")
        }
        if passHint && !interaction.isActive { return Text("不出") }
        let selection = selected
        if selection.isEmpty {
            if handScroll.overflows { return Text("横滑选牌，点“出牌”") }
            return inline ? Text("轻点选牌，上滑出牌") : Text("轻点或横滑选牌，上滑或点“出牌”")
        }
        if t.stage == .trick {
            return player.accepts(choice) ? Text.cardCount(selection.count) : Text("不能这样出牌")
        }
        guard let play = player.playableCombination(for: selection) else { return Text("不能这样出牌") }
        if t.variant == .guandan {
            if player.declarations(for: selection).count > 1 { return Text("选择牌型") }
            return Text(verbatim: guanDanLabel(play, count: selection.count, level: t.level))
        }
        let kind = Text(play.shape.selectionName(in: t.variant, count: selection.count))
        if play.shape == .set, let id = selection.first, faces.indices.contains(id % 54) {
            let rank = faces[id % 54].rank.label
            return Text("\(kind) · \(Text(verbatim: rank))")
        }
        return kind
    }

    private func rack(size: CGSize, pad: PadTableLayout?) -> some View {
        // Keep the engine's suit grouping for tricks and the player's order for arrangements.
        let order = t.stage == .climb || t.stage == .bid ? Array(player.hand.reversed()) : player.hand
        // Reserve the same control space on every turn so the cards keep their size.
        let limit = pad != nil ? size.height - padControls
            : size.height - 24 - 64 - (arranging ? 84 : 0) - (hasHandHeader ? 32 : 0)
        return HandRack(position: player, cards: order, width: min(pad?.width ?? 896, max(1, size.width - 24)),
                        heightLimit: limit, prefix: "family", label: spokenCard,
                        selection: Binding(get: { selection }, set: { selection = $0; passHint = false }),
                        interaction: $interaction,
                        canSelect: active && [.climb, .trick, .arrange, .bury].contains(t.stage),
                        canSwipe: active && playStage && !handScroll.overflows,
                        accepts: { player.accepts(.play($0)) }, play: playCards)
            .id(t.number)
    }

    @ViewBuilder private var controls: some View {
        switch t.stage {
        case .bid:
            HStack {
                ForEach(0...3, id: \.self) { value in
                    Button(value == 0 ? GameLanguage.text("不叫") : "+\(value)") { send(.bid(value)) }
                        .disabled(!player.accepts(.bid(value))).accessibilityIdentifier("bid-\(value)")
                }
            }
        case .trump:
            VStack {
                Text("选择主牌").foregroundStyle(.white)
                HStack {
                    ForEach(suits, id: \.self) { suit in
                        Button(suit.symbol) { send(.chooseTrump(suit.rawValue)) }
                            .accessibilityLabel(Text(verbatim: suit.spoken))
                            .accessibilityIdentifier("trump-\(suit.rawValue)")
                    }
                }
            }
        case .compare: flowerControls
        case .finished: EmptyView()
        default:
            HStack {
                Button("提示") { hint() }.accessibilityIdentifier("family-hint")
                if t.stage == .climb {
                    Button("不出") { send(.pass) }.disabled(!player.accepts(.pass)).accessibilityIdentifier("family-pass")
                }
                Button { feedback?.send(.select); reset() } label: { Image(systemName: "arrow.uturn.backward") }
                    .accessibilityLabel("清空选择")
                    .accessibilityIdentifier("family-clear")
                    .buttonStyle(TableActionStyle(icon: true))
                    .disabled(selection.isEmpty && !passHint)
                playButton.buttonStyle(TableActionStyle(primary: true))
            }
        }
    }

    private var playButton: some View {
        let options = player.declarations(for: selection)
        return Button {
            guard !interaction.isActive else { return }
            if case .play(let cards) = choice { playCards(cards) }
            else { send(choice) }
        } label: {
            if arranging { Text("确认摆牌") }
            else if t.stage == .bury { Text("扣底 \(selected.count)/8") }
            else { Text("出牌") }
        }
        .disabled(!player.accepts(choice))
        .accessibilityIdentifier("family-play")
        .confirmationDialog("选择牌型", isPresented: $choosingPlay, titleVisibility: .visible) {
            ForEach(options, id: \.self) { option in
                Button(guanDanLabel(option, count: selection.count, level: t.level)) {
                    send(.declare(selection, option))
                }
            }
            Button("取消", role: .cancel) {}
        }
    }

    private var flowerControls: some View {
        VStack {
            HStack {
                if player.hand.isEmpty { Button("看牌") { send(.peek) }.accessibilityIdentifier("flower-peek") }
                Button("跟分 \(t.stake * (player.hand.isEmpty ? 1 : 2))") { send(.follow) }
                Button("加分") { send(.raise) }.disabled(!player.accepts(.raise))
            }
            HStack {
                Button("弃牌") { send(.fold) }
                Menu("比牌") {
                    ForEach(t.counts.indices, id: \.self) { seat in
                        if player.accepts(.compare(seat)) {
                            Button(name(seat)) { send(.compare(seat)) }
                        }
                    }
                }
            }
        }
    }

    @discardableResult
    private func playCards(_ cards: [Int]) -> Bool {
        guard active, player.accepts(.play(cards)) else { return false }
        if player.declarations(for: cards).count > 1 {
            selection = cards
            choosingPlay = true
            return false
        }
        send(.play(cards))
        return true
    }

    private func reset() {
        interaction = HandInteraction()
        choosingPlay = false
        selection.removeAll()
        passHint = false
    }

    private func send(_ move: CardAction) {
        guard active && player.accepts(move) else { return }
        reset()
        submit(move)
    }

    private func hint() {
        let previous = selection
        reset()
        switch player.suggestion() {
        case .play(let cards), .arrange(let cards), .bury(let cards): selection = cards
        case .pass: passHint = true
        default: break
        }
        if previous != selection { feedback?.send(.select) }
    }
}

struct TableActionStyle: ButtonStyle {
    var primary = false
    var icon = false
    @Environment(\.isEnabled) private var enabled
    @Environment(\.accessibilityReduceMotion) private var reduced

    @Environment(\.padTable) private var pad

    func makeBody(configuration: Configuration) -> some View {
        let highlighted = enabled && primary
        let width: CGFloat = pad == nil ? (icon ? 46 : primary ? 128 : 96) : (icon ? 88 : primary ? 248 : 184)
        configuration.label
            .font(pad == nil ? .subheadline.bold() : .headline)
            .multilineTextAlignment(.center)
            .foregroundStyle(highlighted ? Color(red: 0.03, green: 0.17, blue: 0.18) : .white.opacity(enabled ? 1 : 0.55))
            .padding(.horizontal, 5)
            .frame(minWidth: 44, maxWidth: width, minHeight: pad == nil ? 46 : 56)
            .background {
                let shape = RoundedRectangle(cornerRadius: 15, style: .continuous)
                if highlighted {
                    shape.fill(LinearGradient(colors: [Color.tableGold, Color(red: 0.96, green: 0.79, blue: 0.45)],
                                              startPoint: .top, endPoint: .bottom))
                } else {
                    shape.fill(.white.opacity(enabled ? 0.14 : 0.075))
                }
            }
            .opacity(configuration.isPressed ? 0.8 : 1)
            .scaleEffect(configuration.isPressed && !reduced ? 0.96 : 1)
            .animation(reduced ? nil : .easeOut(duration: 0.12), value: configuration.isPressed)
    }
}
