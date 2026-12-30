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

    init(rows: HandRows, available: CGFloat, heightLimit: CGFloat?, accessibility: Bool, pad: PadTableLayout? = nil) {
        let room = max(1, available)
        let count = CGFloat(max(1, rows.rows.count))
        let columns = CGFloat(max(1, rows.rows.map(\.count).max() ?? 0))
        let normal = pad?.preferredFace ?? min(90, room * 0.186)
        let preferred = accessibility ? min(100, room * 0.32) : normal
        let allowance: CGFloat = pad == nil ? 26 : 33
        let limit = heightLimit.map { ($0 / count - allowance) / 1.4 } ?? preferred
        width = min(preferred, max(accessibility ? 78 : 55, limit))
        height = width * 1.4
        lift = min(pad == nil ? 19 : 26, width * 0.27)
        step = min(width * 1.1, (room - width) / max(1, columns - 1))
    }

    /// Resolve the topmost painted card, including the exposed corners above
    /// and below its neighbours. The point is relative to the row's lift area.
    func hit(_ point: CGPoint, row: [Int], selected: [Int]) -> Int? {
        row.indices.reversed().first { index in
            let y = selected.contains(row[index]) ? 0 : lift
            let frame = CGRect(x: CGFloat(index) * step, y: y, width: width, height: height)
            return frame.contains(point)
        }
    }
}

/// Both sizes come from the actual scroll pane, including padding, text and controls.
struct HandScroll: Equatable {
    var content: CGFloat = 0
    var viewport: CGFloat = 0
    var overflows: Bool { viewport <= 0 || content <= 0 || content > viewport + 0.5 }
}

/// The rack, status and actions all read the same provisional selection.
/// A direct drop uses the original card or group, even after crossing a row.
struct HandInteraction: Equatable {
    var draft: [Int]?
    var ready = false
    var rejected: [Int]?
    var targetingTable = false
    var isActive: Bool { draft != nil }

    // During a sweep the raised cards must match the live count, even on reversal.
    func animatesLift(reduceMotion: Bool) -> Bool { !reduceMotion && !isActive }

    init() {}

    init(stroke: HandStroke, targetingTable: Bool, accepts: ([Int]) -> Bool) {
        self.targetingTable = targetingTable
        if targetingTable || (stroke.mode == .play && stroke.startedOnPlay) {
            draft = stroke.play
            if targetingTable || stroke.reachedRelease {
                ready = accepts(stroke.play)
                if !ready { rejected = stroke.play }
            }
        } else {
            draft = stroke.selection
        }
    }
}

/// The axis is fixed until release. Big Two also has an explicit drop target.
struct HandStroke: Equatable {
    enum Mode { case select, play, ignore }
    static let minimumDistance: CGFloat = 12
    let row: [Int]
    let index: Int
    let original: [Int]
    let startedOnPlay: Bool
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
        startedOnPlay = original.isEmpty || original.contains(row[index])
        if allowsPlay && startedOnPlay && Self.isUpward(translation, index: index, count: row.count) {
            mode = .play
        } else {
            mode = abs(translation.width) > abs(translation.height) ? .select : .ignore
        }
    }

    // Allow the same inward thumb arcs as Mahjong, but only for play gestures.
    private static func isUpward(_ delta: CGSize, index: Int, count: Int) -> Bool {
        let dx = delta.width
        let inward = count > 1 && ((index == 0 && dx > 0) || (index == count - 1 && dx < 0))
        return -delta.height > abs(dx) * (inward ? 0.55 : 1.2)
    }

    var source: Int { row[index] }
    /// Measure from the resting face. Already raised cards start at their selection height.
    func travel(lift: CGFloat, reduceMotion: Bool) -> CGFloat {
        guard mode == .play, !reduceMotion else { return lift }
        let rise = min(110, max(0, -translation.height))
        return original.isEmpty ? max(lift, rise) : lift + rise
    }

    var reachedRelease: Bool {
        // A stroke that starts upward can finish almost horizontally across the hand.
        mode == .play && startedOnPlay && -translation.height >= 48
            && Self.isUpward(translation, index: index, count: row.count)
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
