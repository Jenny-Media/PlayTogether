import CardKit
import SwiftUI

/// Only committed public cards identify a play. A pass, a pending move or an
/// updated connection status must not replay its arrival.
struct TablePlay: Equatable {
    let seat: Int
    let cards: [Int]
}

struct PlayedLayout {
    let columns: Int
    let width: CGFloat
    let pitch: CGFloat

    init(count: Int, available: CGFloat, compact: Bool, large: Bool = false) {
        let room = max(1, available)
        let fan = count <= 3
        let stride: CGFloat = fan ? 0.79 : 0.72
        columns = min(max(1, count), max(1, 1 + Int((room - 30) / (30 * stride))))
        let span = 1 + CGFloat(columns - 1) * stride
        width = min(large ? (compact ? 64 : 106) : (compact ? 39 : 67), room / (span + (fan && count > 1 ? 0.2 : 0)))
        pitch = width * stride
    }
}

/// Keep this view mounted even before the first play. A restored deal appears
/// at rest. Subsequent plays glide from the acting seat inside the public pane.
struct PlayedCards: View {
    nonisolated static let arrivalDuration = 0.26
    nonisolated static let scoreDelay = Duration.seconds(arrivalDuration) + .milliseconds(90)

    nonisolated static func waitForScoreboard() async throws {
        try await Task.sleep(for: scoreDelay)
        try Task.checkCancellation()
    }
    @Environment(\.padTable) private var pad
    @Environment(\.shallowTable) private var shallow
    let play: TablePlay?
    let places: TableSeats
    let available: CGFloat
    let compact: Bool
    @Environment(\.accessibilityReduceMotion) private var reduced
    @Environment(\.scenePhase) private var phase

    var body: some View {
        let cards = play?.cards ?? []
        let layout = PlayedLayout(count: cards.count, available: available, compact: compact, large: pad != nil && !shallow)
        let origin = play.map { places.origin(of: $0.seat) } ?? .zero
        let animate = !reduced && phase == .active
        let travel = min(available * 0.46, compact ? 64 : 110)
        VStack(spacing: 3) {
            ForEach(0..<(cards.count + layout.columns - 1) / layout.columns, id: \.self) { row in
                let ids = cards.dropFirst(row * layout.columns).prefix(layout.columns)
                HStack(spacing: layout.pitch - layout.width) {
                    ForEach(Array(ids.enumerated()), id: \.element) { offset, id in
                        let angle = cards.count <= 3 ? (Double(offset) - Double(ids.count - 1) / 2) * 11 : 0
                        face(id, width: layout.width, fan: cards.count <= 3, last: offset == ids.count - 1)
                            .rotationEffect(.degrees(angle))
                    }
                }
            }
        }
        .padding(.vertical, (2...3).contains(cards.count) ? 4 : 0)
        .environment(\.layoutDirection, .leftToRight)
        .keyframeAnimator(initialValue: CGFloat.zero, trigger: play) { content, remaining in
            let amount = animate ? remaining : 0
            content
                .scaleEffect(1 - 0.26 * amount)
                .offset(x: origin.width * travel * amount, y: origin.height * travel * amount)
                .opacity(1 - Double(amount))
        } keyframes: { _ in
            MoveKeyframe(1)
            CubicKeyframe(0, duration: Self.arrivalDuration)
        }
        .allowsHitTesting(false)
    }

    @ViewBuilder private func face(_ id: Int, width: CGFloat, fan: Bool, last: Bool) -> some View {
        let index = id % 54
        if fan, PlayingCard.standardDeck.indices.contains(index) {
            let card = PlayingCard.standardDeck[index]
            CardFace(card, label: card.spoken)
                .frame(width: width, height: width * 1.4)
                .compositingGroup()
                .shadow(color: .black.opacity(0.36), radius: 3, y: 3)
        } else {
            HandFace(id: id, width: width, exposed: last ? width : width * 0.72, selected: false)
        }
    }
}

struct TeamMark: View {
    let seat: Int

    var body: some View {
        let first = seat.isMultiple(of: 2)
        let tint = first ? Color.tableGold : .mint
        Text(verbatim: first ? "A" : "B")
            .font(.caption2.bold())
            .foregroundStyle(tint)
            .padding(3)
            .background(tint.opacity(0.12), in: Circle())
            .overlay(Circle().stroke(tint.opacity(0.55), lineWidth: 0.6))
    }
}
