import SwiftUI

/// Size from the current window, including after rotation and Stage Manager resizing.
/// Compact windows, accessibility text and divided displays keep the scrolling layout.
struct PadTableLayout: Equatable {
    let size: CGSize
    var landscape: Bool { size.width > size.height }
    var width: CGFloat { min(landscape ? 1320 : 1080, size.width * 0.91) }
    var capacity: Int {
        guard landscape else { return 11 }
        // Even in a resized landscape window each exposed rank needs a usable target.
        return min(20, 1 + Int((width - preferredFace) / 44))
    }
    var preferredFace: CGFloat { min(156, width * (landscape ? 0.125 : 0.16)) }

    init?(size: CGSize, isPad: Bool, textSize: DynamicTypeSize) {
        guard isPad, size.width >= 650, size.height >= 520, !textSize.isAccessibilitySize else { return nil }
        self.size = size
    }

    static let controls: CGFloat = 132
    static let bigTwoControls: CGFloat = 202

    /// Budget for an entire deal, independent of selection and whose turn it is.
    /// Leave enough space for lifts and both the pinned header and the action row.
    func handHeight(cards: Int, controls: CGFloat = PadTableLayout.controls) -> CGFloat {
        let rows = CGFloat(max(1, (cards + capacity - 1) / capacity))
        let ideal = rows * (preferredFace * 1.4 + 33) + controls
        let fraction: CGFloat = rows >= 3 ? 0.60 : rows == 2 ? 0.54 : 0.47
        return min(ideal, max(size.height * fraction, size.height - 400))
    }
}

extension EnvironmentValues {
    @Entry var padTable: PadTableLayout?
    @Entry var horizontalSeat = false
}

/// The same stitched edge frames both the invitation and the live table.
struct PadTableRail: View {
    let active: Bool
    @Environment(\.accessibilityReduceMotion) private var reduced

    var body: some View {
        GeometryReader { geometry in
            let short = min(geometry.size.width, geometry.size.height)
            let rim = RoundedRectangle(cornerRadius: short * 0.32, style: .continuous)
            rim.fill(RadialGradient(colors: [Color(red: 0.10, green: 0.49, blue: 0.36),
                                             Color(red: 0.02, green: 0.24, blue: 0.20)],
                                    center: .center, startRadius: 0, endRadius: geometry.size.width * 0.56))
                .shadow(color: .black.opacity(0.28), radius: 11, y: 6)
                .overlay(rim.stroke(.black.opacity(0.19), lineWidth: 8))
                .overlay(rim.stroke(Color.tableGold.opacity(0.64), lineWidth: 1.2))
                .overlay(rim.inset(by: 9).stroke(Color.tableGold.opacity(0.4),
                                                 style: StrokeStyle(lineWidth: 0.9, dash: [2, 4])))
                .overlay(alignment: .bottom) {
                    ZStack {
                        LinearGradient(colors: [.clear, .tableGold, .clear], startPoint: .leading, endPoint: .trailing)
                            .frame(width: 230, height: 3)
                        Rectangle().fill(Color.tableGold).frame(width: 11, height: 11).rotationEffect(.degrees(45))
                    }
                    .offset(y: 5).shadow(color: Color.tableGold, radius: 6)
                    .opacity(active ? 1 : 0)
                    .animation(reduced ? nil : .easeOut(duration: 0.2), value: active)
                }
        }
        .accessibilityHidden(true)
    }
}
