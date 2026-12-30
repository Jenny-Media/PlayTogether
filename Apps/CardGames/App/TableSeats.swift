import SwiftUI

extension Color {
    static let playWarning = Color(red: 1, green: 0.69, blue: 0.62)
    static let tableGold = Color(red: 1, green: 0.87, blue: 0.56)

    static func opponentCount(_ count: Int, active: Bool, normal: Color = .white) -> Color {
        if (1...2).contains(count) { return .playWarning }
        return active ? .tableGold : normal
    }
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

    init(count: Int, viewer: Int, flankPair: Bool = false) {
        bottom = viewer
        func seat(_ offset: Int) -> Int { (viewer + offset) % count }
        switch count {
        case 3 where flankPair:
            top = []
            left = [seat(2)]
            right = [seat(1)]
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

    /// Arrival direction in the public pane, independent of the private hand's location.
    func origin(of seat: Int) -> CGSize {
        if seat == bottom { return CGSize(width: 0, height: 1) }
        if let index = top.firstIndex(of: seat) {
            return CGSize(width: top.count == 1 ? 0 : (index == 0 ? -0.5 : 0.5), height: -1)
        }
        let column = left.contains(seat) ? left : right
        guard let index = column.firstIndex(of: seat) else { return .zero }
        return CGSize(width: column == left ? -1 : 1, height: column.count == 1 ? 0 : (index == 0 ? -0.55 : 0.55))
    }
}

struct TableFelt: View {
    var body: some View {
        GeometryReader { proxy in
            RadialGradient(colors: [.tableGreen, Color(red: 0.025, green: 0.23, blue: 0.21),
                                    Color(red: 0.015, green: 0.11, blue: 0.13)],
                           center: UnitPoint(x: 0.5, y: 0.34), startRadius: 0,
                           endRadius: max(proxy.size.width * 0.62, proxy.size.height * 0.67))
        }
        .ignoresSafeArea()
    }
}

private struct TableRail: View {
    let active: Bool
    let compact: Bool
    @Environment(\.accessibilityReduceMotion) private var reduced

    var body: some View {
        let rim = Ellipse()
        ZStack {
            rim.fill(RadialGradient(colors: [Color(red: 0.10, green: 0.49, blue: 0.36),
                                              Color(red: 0.025, green: 0.25, blue: 0.20)],
                                    center: .center, startRadius: 0, endRadius: 234))
                .shadow(color: .black.opacity(0.25), radius: 10, y: 4)
            rim.stroke(.black.opacity(0.11), lineWidth: 7)
            ZStack {
                rim.stroke(Color.tableGold.opacity(0.52), lineWidth: 0.8)
                rim.inset(by: 3).stroke(Color.tableGold.opacity(0.36), style: StrokeStyle(lineWidth: 0.7, dash: [1, 3]))
            }
            .mask {
                LinearGradient(colors: [.white, .white, .clear, .clear, .clear, .white],
                               startPoint: .top, endPoint: .bottom)
            }
            rim.stroke(Color.tableGold, lineWidth: 2)
                .mask {
                    LinearGradient(colors: [.clear, .tableGold, .clear], startPoint: .leading, endPoint: .trailing)
                        .frame(maxWidth: 155, maxHeight: 42)
                        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottom)
                }
                .overlay(alignment: .bottom) {
                    Rectangle().fill(Color.tableGold).frame(width: 7, height: 7)
                        .rotationEffect(.degrees(45)).offset(y: 3.5)
                }
                .shadow(color: Color.tableGold.opacity(0.65), radius: 5)
                .opacity(active ? 1 : 0)
                .animation(reduced ? nil : .easeInOut(duration: 0.24), value: active)
        }
        .overlay(alignment: .top) {
            if !compact {
                Image(systemName: "suit.club.fill").font(.system(size: 15)).foregroundStyle(Color.tableGold)
                    .shadow(color: .black.opacity(0.6), radius: 3).offset(y: -8)
            }
        }
        .accessibilityHidden(true)
    }
}

/// Reserve a stable oval for ordinary turns, then grow the scrollable table
/// when a long play or large text needs more room than that reservation.
private struct TableArea: Layout {
    let width: CGFloat
    let minimumHeight: CGFloat

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let ideal = subviews[0].sizeThatFits(ProposedViewSize(width: width, height: nil))
        return CGSize(width: width, height: max(minimumHeight, ideal.height))
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        subviews[0].place(at: bounds.origin, proposal: ProposedViewSize(bounds.size))
    }
}

/// The private hand may be on another display pane. Only public information belongs here.
struct CardTable<Seat: View, Center: View, Prompt: View>: View {
    let places: TableSeats
    let width: CGFloat
    let height: CGFloat
    let turn: Int?
    @Environment(\.accessibilityReduceMotion) private var reduced
    @Environment(\.padTable) private var pad
    var showLocal = true
    @ViewBuilder let seat: (Int) -> Seat
    @ViewBuilder let center: (CGFloat) -> Center
    @ViewBuilder let prompt: () -> Prompt
    @Environment(\.dynamicTypeSize) private var textSize

    var body: some View {
        let stacked = textSize.isAccessibilitySize || width < 310
        let compact = height < 330
        let side = min(150, width * 0.257)
        let room = max(1, width - 8)
        VStack(spacing: 10) {
            if pad != nil {
                padSurface
            } else if stacked {
                ForEach(Array(places.left.reversed()) + places.top + places.right, id: \.self) { seat($0) }
                center(room)
                prompt()
            } else {
                TableArea(width: width, minimumHeight: height) {
                    VStack(spacing: compact ? 5 : 10) {
                        HStack(spacing: 12) {
                            ForEach(places.top, id: \.self) { index in
                                seat(index).frame(maxWidth: places.top.count == 1 ? 330 : min(195, width * 0.36))
                            }
                        }
                        if places.left.isEmpty {
                            center(room).fixedSize(horizontal: false, vertical: true)
                                .frame(minHeight: 42, maxHeight: .infinity)
                        } else {
                            HStack(spacing: 4) {
                                column(places.left, width: side)
                                center(width - 2 * side - 8)
                                    .fixedSize(horizontal: false, vertical: true)
                                    .frame(maxWidth: .infinity)
                                column(places.right, width: side)
                            }
                        }
                        prompt()
                            .contentTransition(.opacity)
                            .animation(reduced ? nil : .easeInOut(duration: 0.2), value: turn)
                            .font(compact ? .headline : .title2.weight(.semibold))
                            .lineLimit(2).minimumScaleFactor(0.8)
                            .padding(.horizontal, 24)
                    }
                    .padding(.top, compact ? 10 : 22)
                    .padding(.bottom, compact ? 17 : 30)
                    .frame(maxWidth: .infinity)
                }
                .background { TableRail(active: turn == places.bottom, compact: compact).padding(.horizontal, 4) }
            }
            if showLocal { seat(places.bottom) }
        }
        .frame(width: width)
        .foregroundStyle(.white)
        .multilineTextAlignment(.center)
    }

    @ScaledMetric(relativeTo: .title3) private var nameWidth: CGFloat = 110

    private var padSurface: some View {
        let side = width * 0.245
        let compact = height < 405
        // A horizontal fan needs 52 pt, two 30 pt margins and a 6 pt gap.
        // Keep a full line for the name and seat number in crowded columns.
        let paired = compact && places.left.count > 1
        let textSeats = height < 200 || (paired && side < 52 + 60 + 6 + nameWidth)
        return TableArea(width: width, minimumHeight: height) {
            VStack(spacing: compact ? 7 : 16) {
                if !places.top.isEmpty {
                    HStack(spacing: 28) {
                        ForEach(places.top, id: \.self) { index in
                            seat(index).frame(maxWidth: places.top.count == 1 ? .infinity : width * 0.36)
                        }
                    }
                    .environment(\.horizontalSeat, true)
                }
                HStack(spacing: 8) {
                    if !places.left.isEmpty {
                        column(places.left, width: side).environment(\.shallowTable, textSeats)
                    }
                    center(places.left.isEmpty ? width - 48 : width - 2 * side - 40)
                        .fixedSize(horizontal: false, vertical: true)
                        .frame(maxWidth: .infinity)
                    if !places.right.isEmpty {
                        column(places.right, width: side).environment(\.shallowTable, textSeats)
                    }
                }
                .environment(\.horizontalSeat, paired && !textSeats)
                .frame(maxHeight: .infinity)
                HStack(spacing: 12) {
                    prompt()
                        .font(.title2.bold())
                        .contentTransition(.opacity)
                        .animation(reduced ? nil : .easeInOut(duration: 0.2), value: turn)
                        .lineLimit(2).minimumScaleFactor(0.8)
                }
                .padding(.horizontal, 36)
            }
            .padding(.horizontal, 12)
            .padding(.vertical, height < 200 ? 8 : compact ? 18 : 30)
        }
        .environment(\.shallowTable, height < 200)
        .background { PadTableRail(active: turn == places.bottom) }
    }

    private func column(_ indices: [Int], width: CGFloat) -> some View {
        VStack(spacing: 10) {
            ForEach(indices, id: \.self) { index in
                seat(index).frame(maxHeight: .infinity)
            }
        }
        .frame(width: width)
    }
}

/// Decorative backs are capped at three. The printed number is always the actual count.
private struct SeatFan: View {
    let count: Int
    let active: Bool
    @Environment(\.accessibilityReduceMotion) private var reduced
    @Environment(\.padTable) private var pad
    var body: some View {
        let large = pad != nil
        let low = (1...2).contains(count)
        ZStack {
            ForEach(0..<min(2, max(0, count - 1)), id: \.self) { index in
                back
                    .rotationEffect(.degrees(index == 0 ? -16 : 16), anchor: .bottom)
                    .offset(x: index == 0 ? -10 : 10, y: 2)
                    .transition(reduced ? .identity : .opacity)
            }
            let edge = RoundedRectangle(cornerRadius: 4.5)
            edge.fill(low ? Color(red: 0.33, green: 0.15, blue: 0.15) : Color(red: 0.025, green: 0.23, blue: 0.2))
                .overlay(edge.inset(by: 2).stroke(Color.tableGold.opacity(0.42), lineWidth: 0.5))
                .overlay(edge.stroke(low ? Color.playWarning : Color.tableGold, lineWidth: active ? 2 : 0.9))
                .shadow(color: .black.opacity(0.48), radius: 2, y: 2)
                .shadow(color: Color.tableGold.opacity(active ? 0.95 : 0), radius: 8)
                .animation(reduced ? nil : .easeInOut(duration: 0.22), value: active)
            VStack(spacing: 2) {
                diamond
                Text(verbatim: String(count)).font(.system(size: large ? 25 : count > 9 ? 19 : 22, weight: .bold).monospacedDigit())
                    .foregroundStyle(Color.opponentCount(count, active: active))
                    .contentTransition(reduced ? .identity : .numericText())
                if large {
                    Text(count == 1 ? "card.unit.one" : "card.unit.other")
                        .font(.system(size: 12, weight: .medium))
                        .lineLimit(1).minimumScaleFactor(0.75)
                } else { diamond }
            }
        }
        .frame(width: large ? 52 : 36, height: large ? 70 : 49)
        .offset(x: count == 2 ? 6 : 0)
        .animation(reduced ? nil : .easeOut(duration: 0.16), value: count)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text.cardCount(count))
    }

    private var diamond: some View {
        Rectangle().fill(Color.tableGold).frame(width: 2.5, height: 2.5).rotationEffect(.degrees(45))
    }

    private var back: some View {
        let shape = RoundedRectangle(cornerRadius: 4)
        return shape.fill(Color(red: 0.02, green: 0.22, blue: 0.18))
            .overlay {
                Canvas { context, size in
                    var hatching = Path()
                    for x in stride(from: -size.height, through: size.width, by: 5) {
                        hatching.move(to: CGPoint(x: x, y: 0))
                        hatching.addLine(to: CGPoint(x: x + size.height, y: size.height))
                        hatching.move(to: CGPoint(x: x, y: size.height))
                        hatching.addLine(to: CGPoint(x: x + size.height, y: 0))
                    }
                    context.stroke(hatching, with: .color(.tableGold.opacity(0.4)), lineWidth: 0.45)
                }.clipShape(shape)
            }
            .overlay(shape.stroke(Color.tableGold.opacity(0.85), lineWidth: 0.85))
            .shadow(color: .black.opacity(0.3), radius: 2, y: 2)
    }
}

struct SeatBadge<Name: View, Status: View>: View {
    let count: Int
    let active: Bool
    let local: Bool
    @Environment(\.padTable) private var pad
    @Environment(\.horizontalSeat) private var horizontal
    @Environment(\.shallowTable) private var shallow
    @ViewBuilder let name: () -> Name
    @ViewBuilder let status: () -> Status
    @Environment(\.dynamicTypeSize) private var textSize
    @Environment(\.accessibilityReduceMotion) private var reduced

    var body: some View {
        let stacked = textSize.isAccessibilitySize
        let fan = !local && !shallow && !stacked && count > 0
        let inline = (local || (shallow && horizontal)) && !stacked
        let layout = inline ? AnyLayout(HStackLayout(spacing: 5)) : AnyLayout(VStackLayout(spacing: 3))
        let arrangement = horizontal ? AnyLayout(HStackLayout(spacing: 6)) : AnyLayout(VStackLayout(spacing: 0))
        arrangement {
            if fan {
                SeatFan(count: count, active: active)
                    .padding(.horizontal, pad == nil ? 0 : 30)
                    .padding(.bottom, pad == nil ? 3 : 8)
            }
            layout {
                name()
                    .font(pad == nil || shallow ? .subheadline.weight(.semibold) : .title3.weight(.semibold))
                    .foregroundStyle(active && !local ? Color.tableGold : .white)
                    .lineLimit(stacked ? nil : 1)
                    .truncationMode(.middle)
                    .minimumScaleFactor(0.78)
                    .animation(reduced ? nil : .easeInOut(duration: 0.2), value: active)
                if !fan {
                    if inline { Text(verbatim: "·").accessibilityHidden(true) }
                    Text.cardCount(count).monospacedDigit().font(pad == nil || shallow ? .subheadline.weight(.medium) : .title3)
                        .foregroundStyle(local ? Color.white.opacity(0.88) :
                            Color.opponentCount(count, active: active, normal: .white.opacity(0.88)))
                        .lineLimit(stacked ? nil : 1).minimumScaleFactor(0.75).layoutPriority(1)
                }
                status().font((pad == nil ? Font.footnote : .body).monospacedDigit().weight(.medium))
                    .foregroundStyle(Color.mint)
            }
        }
        .shadow(color: .black.opacity(0.45), radius: 2, y: 1)
        .accessibilityElement(children: .combine)
    }
}

struct PassedLabel: View {
    var body: some View {
        HStack(spacing: 4) {
            dash
            Text("已过牌")
            dash
        }
        .foregroundStyle(Color(red: 0.73, green: 0.9, blue: 0.83))
    }

    private var dash: some View {
        Rectangle().fill(.white.opacity(0.4)).frame(width: 7, height: 0.7)
    }
}
