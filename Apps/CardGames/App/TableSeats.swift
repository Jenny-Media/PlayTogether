import SwiftUI

extension Color {
    static let playWarning = Color(red: 1, green: 0.69, blue: 0.62)
    static let tableGold = Color(red: 1, green: 0.87, blue: 0.56)
}

extension Text {
    static func cardCount(_ count: Int) -> Text {
        count == 1 ? Text("1 张") : Text("\(count) 张")
    }
}

/// In play order the next seat is to the viewer's right, as in the original Big Two table.
/// Side columns are listed from top to bottom, including the two seats on each side at six.
struct TableSeats: Equatable {
    let bottom: Int
    let top: [Int]
    let left: [Int]
    let right: [Int]

    init(count: Int, viewer: Int) {
        bottom = viewer
        func seat(_ offset: Int) -> Int { (viewer + offset) % count }
        switch count {
        case 2, 3:
            top = (1..<count).reversed().map(seat)
            left = []
            right = []
        case 4, 5:
            top = (2..<(count - 1)).reversed().map(seat)
            left = [seat(count - 1)]
            right = [seat(1)]
        case 6:
            top = [seat(3)]
            left = [seat(4), seat(5)]
            right = [seat(2), seat(1)]
        default:
            top = []
            left = []
            right = []
        }
    }
}

/// Only public information belongs on this surface. Keep every label facing the reader.
struct CardTable<Seat: View, Center: View>: View {
    let count: Int
    let viewer: Int
    let width: CGFloat
    @ViewBuilder let seat: (Int, Bool) -> Seat
    @ViewBuilder let center: (CGFloat) -> Center
    @Environment(\.dynamicTypeSize) private var textSize

    var body: some View {
        let places = TableSeats(count: count, viewer: viewer)
        let room = max(1, width - 20)
        let side = min(138, room * 0.26)
        VStack(spacing: 6) {
            if textSize.isAccessibilitySize || width < 310 {
                // At the largest sizes the middle column cannot fit even one name.
                ForEach(Array(places.left.reversed()) + places.top + places.right, id: \.self) { seat($0, false) }
                center(room)
            } else {
                HStack(spacing: 8) {
                    ForEach(places.top, id: \.self) { index in
                        seat(index, places.top.count == 2 && room < 510)
                            .frame(maxWidth: places.top.count == 1 ? 330 : .infinity)
                    }
                }
                if places.left.isEmpty {
                    center(room)
                } else {
                    HStack(spacing: 6) {
                        column(places.left).frame(width: side)
                        center(room - 2 * side - 12).frame(maxWidth: .infinity)
                        column(places.right).frame(width: side)
                    }
                }
            }
            seat(places.bottom, false).frame(maxWidth: textSize.isAccessibilitySize ? .infinity : 330)
        }
        .padding(10)
        .frame(width: width)
        .foregroundStyle(.white)
        .multilineTextAlignment(.center)
        .background {
            let rim = RoundedRectangle(cornerRadius: 26, style: .continuous)
            rim.fill(RadialGradient(colors: [Color(red: 0.04, green: 0.45, blue: 0.35),
                                              Color(red: 0.02, green: 0.22, blue: 0.19)],
                                    center: .center, startRadius: 0, endRadius: width * 0.65))
            rim.inset(by: 4).stroke(Color.tableGold.opacity(0.38), lineWidth: 0.8)
        }
    }

    private func column(_ seats: [Int]) -> some View {
        VStack(spacing: 6) {
            ForEach(seats, id: \.self) { seat($0, true) }
        }
    }
}

struct SeatBadge<Name: View, Status: View>: View {
    let count: Int
    let active: Bool
    let side: Bool
    @ViewBuilder let name: () -> Name
    @ViewBuilder let status: () -> Status
    @Environment(\.dynamicTypeSize) private var textSize

    var body: some View {
        let stacked = side || textSize.isAccessibilitySize
        let layout = stacked ? AnyLayout(VStackLayout(spacing: 3)) : AnyLayout(HStackLayout(spacing: 7))
        layout {
            name()
                .font(.subheadline.weight(.semibold))
                .lineLimit(textSize.isAccessibilitySize ? nil : 2)
                .minimumScaleFactor(0.8)
            Text.cardCount(count)
                .font(.headline.monospacedDigit().bold())
                .foregroundStyle(active ? Color(red: 0.07, green: 0.2, blue: 0.16) : Color.white)
                .padding(.horizontal, side ? 4 : 7).padding(.vertical, 3)
                .background(active ? Color.tableGold : .white.opacity(0.13), in: Capsule())
                .lineLimit(textSize.isAccessibilitySize ? nil : 1)
                .minimumScaleFactor(0.68).layoutPriority(1)
            status().font(.caption.monospacedDigit().weight(.semibold))
        }
        .padding(.horizontal, 5).padding(.vertical, side ? 7 : 4)
        .frame(maxWidth: .infinity)
        .background(.black.opacity(active ? 0.32 : 0.18), in: RoundedRectangle(cornerRadius: 13))
        .overlay(RoundedRectangle(cornerRadius: 13).stroke(active ? Color.tableGold : .clear, lineWidth: 1.6))
        .accessibilityElement(children: .combine)
    }
}
