import Foundation

/// Keep surviving cards on their original row. A new deal, sort or pane capacity
/// change can repartition the hand. Empty rows may disappear.
struct HandRows: Equatable {
    let capacity: Int
    let rows: [[Int]]

    init(_ cards: [Int], capacity: Int, previous: HandRows? = nil) {
        self.capacity = max(1, capacity)
        if cards.isEmpty { rows = []; return }
        if cards.count > 5, let previous, previous.capacity == self.capacity {
            let remaining = Set(cards)
            let kept = previous.rows.map { $0.filter(remaining.contains) }.filter { !$0.isEmpty }
            if kept.flatMap({ $0 }) == cards {
                rows = kept
                return
            }
        }
        let columns = self.capacity
        let count = (cards.count + columns - 1) / columns
        var start = 0
        rows = (0..<count).map { row in
            let end = start + cards.count / count + (row < cards.count % count ? 1 : 0)
            defer { start = end }
            return Array(cards[start..<end])
        }
    }
}

struct HandLayout: Equatable {
    let width: CGFloat
    let height: CGFloat
    let lift: CGFloat
    let step: CGFloat

    static func capacity(width: CGFloat, count: Int, accessibility: Bool) -> Int {
        if accessibility { return max(1, 1 + Int((width - min(100, width * 0.32)) / 44)) }
        // Tractor can have 33 cards before burying the bottom eight.
        let minimum = count > 30 && width >= 305 ? 11 : 10
        return max(minimum, 1 + Int((width - 90) / 44))
    }

    init(rows: HandRows, available: CGFloat, heightLimit: CGFloat?, accessibility: Bool) {
        let room = max(1, available)
        let count = CGFloat(max(1, rows.rows.count))
        let columns = CGFloat(max(1, rows.rows.map(\.count).max() ?? 0))
        let normal = min(90, room * 0.186)
        let preferred = accessibility ? min(100, room * 0.32) : normal
        let limit = heightLimit.map { ($0 / count - 26) / 1.4 } ?? preferred
        width = min(preferred, max(accessibility ? 78 : 55, limit))
        height = width * 1.4
        lift = min(19, width * 0.27)
        step = min(width * 1.1, (room - width) / max(1, columns - 1))
    }
}

/// A swipe is committed only on release. Once a drag starts selecting,
/// bending it upwards cannot turn it into a play.
struct HandStroke: Equatable {
    enum Mode { case select, play, ignore }
    static let minimumDistance: CGFloat = 12
    let row: [Int]
    let index: Int
    let original: [Int]
    let mode: Mode
    let step: CGFloat
    let startX: CGFloat
    var translation: CGSize

    init(row: [Int], index: Int, original: [Int], step: CGFloat, startX: CGFloat,
         translation: CGSize, allowsPlay: Bool) {
        self.row = row
        self.index = index
        self.original = original
        self.step = max(1, step)
        self.startX = startX
        self.translation = translation
        // Match Mahjong's RackTile.DiscardSwipe, including inward thumb arcs.
        let dx = translation.width
        let inward = row.count > 1 && ((index == 0 && dx > 0) || (index == row.count - 1 && dx < 0))
        if -translation.height > abs(dx) * (inward ? 0.55 : 1.2) {
            mode = allowsPlay ? .play : .ignore
        } else {
            mode = abs(dx) > abs(translation.height) ? .select : .ignore
        }
    }

    var source: Int { row[index] }
    var reachedRelease: Bool {
        mode == .play && -translation.height >= 48 && (original.isEmpty || original.contains(source))
    }
    var play: [Int] { original.contains(source) ? original : [source] }
    var selection: [Int] {
        guard mode == .select else { return original }
        let end = min(row.count - 1, max(0, index + Int(floor((startX + translation.width) / step))))
        let range = row[min(index, end)...max(index, end)]
        if original.contains(source) { return original.filter { !range.contains($0) } }
        // Chinese Poker uses the order in which the player crosses the cards.
        let path = end < index ? Array(range.reversed()) : Array(range)
        return original + path.filter { !original.contains($0) }
    }
}
