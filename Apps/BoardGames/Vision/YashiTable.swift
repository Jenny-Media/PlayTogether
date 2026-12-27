import SwiftUI

/// Give each small point its own gaze highlight. The default button
/// chrome would make neighbouring cells' hit areas overlap.
struct YashiPointStyle: ButtonStyle {
    var circular = false
    func makeBody(configuration: Configuration) -> some View {
        let shape = circular ? AnyShape(Circle()) : AnyShape(Rectangle())
        configuration.label
            .background(.white.opacity(configuration.isPressed ? 0.25 : 0.015), in: shape)
            .contentShape(.interaction, shape)
            .contentShape(.hoverEffect, Circle())
            .background {
                ZStack {
                    Circle().fill(.mint.opacity(0.46))
                    Circle().strokeBorder(.white.opacity(0.86), lineWidth: 2)
                }.padding(2).shadow(color: .mint, radius: 7)
                    .hoverEffect { effect, active, _ in effect.opacity(active ? 1 : 0) }
                    .allowsHitTesting(false)
            }
            .accessibilityActivationPoint(.center)
    }
}

extension EnvironmentValues {
    @Entry var yashiLobby: GroupSetup?
    @Entry var yashiAngled = false
    @Entry var yashiCovered = false
}

extension View {
    func yashiPill() -> some View {
        self.padding(.horizontal, 12).padding(.vertical, 9)
            .background(.black.opacity(0.26), in: Capsule())
            .glassBackgroundEffect(in: Capsule())
            .overlay { Capsule().strokeBorder(.white.opacity(0.20), lineWidth: 1.25).allowsHitTesting(false) }
    }
}

/// Keep the board's origin fixed through move proposals and confirmation.
/// Inspection accepts view changes, never a move on the board.
struct YashiTable<Board: View, Header: View, Tools: View>: View {
    let title: BoardTitle
    let watching: Bool
    var aspect: CGFloat = 1
    @ViewBuilder let board: () -> Board
    @ViewBuilder let header: () -> Header
    @ViewBuilder let tools: () -> Tools
    @AppStorage("yashi.tilt") private var tilt = 36.0
    @Environment(\.yashiCovered) private var covered
    @State private var inspecting = false
    @State private var adjustments = false
    @State private var rotation = 0.0
    @State private var scale = 1.0

    private var viewing: Bool { (inspecting || watching) && !covered }

    var body: some View {
        VStack(spacing: 8) {
            header().font(.title3).frame(height: 78)
            GeometryReader { proxy in
                let size = proxy.size
                let side = min(size.height, size.width, 830)
                let angle = viewing ? tilt : (covered ? 0 : 32)
                let turn = viewing ? rotation : 0
                let span = side * (viewing ? 0.737 * scale : 0.755)
                let bowls = (title == .go || title == .gomoku) && size.width >= span * 1.60
                ZStack {
                    if bowls {
                        YashiTray()
                            .frame(width: span * 1.61, height: span * 1.084)
                            .offset(z: -span * 0.115)
                        let d = span * 0.195
                        ForEach([false, true], id: \.self) { black in
                            YashiBowl(black: black)
                                .frame(width: d, height: d)
                                .offset(z: -span * 0.110)
                                .offset(x: (black ? 1 : -1) * span * 0.628, y: (black ? 1 : -1) * span * 0.204)
                        }
                    }
                    board()
                        .environment(\.yashiAngled, angle >= 15)
                        .background(.black.opacity(0.01))
                        .disabled(inspecting || watching)
                        .allowsHitTesting(!inspecting && !watching)
                        .frame(width: span, height: span)
                        .background {
                            if title != .star && (title != .junqi || aspect != 1) {
                                YashiEdge()
                                    .frame(width: span * min(1, aspect), height: span / max(1, aspect))
                            }
                        }
                        .rotation3DEffect(.degrees(turn), axis: (0,0,1))
                }
                .rotation3DEffect(.degrees(angle), axis: (x: 1, y: 0, z: 0))
                .offset(z: angle > 0 ? span * (0.115 + 0.545 * sin(angle * .pi / 180)) : 0)
                .offset(y: -span * (viewing ? 0.115 : (bowls ? 0.135 : 0.101)))
                .frame(width: size.width, height: size.height)
                .accessibilityElement(children: .contain)
                .accessibilityIdentifier("yashi-board")
            }
            HStack(spacing: 14) {
                HStack {
                    YashiEnvironmentButton().labelStyle(.iconOnly)
                    if watching {
                        Button { adjustments.toggle() } label: {
                            Label { Text("查看棋盘", tableName: "Yashi") } icon: { Image(systemName: "rotate.3d") }
                                .labelStyle(.iconOnly)
                        }
                        .accessibilityIdentifier("watch-adjust")
                        .popover(isPresented: $adjustments) {
                            HStack(spacing: 14) {
                                viewTools
                                Divider().frame(height: 34)
                                Button { adjustments = false } label: {
                                    Label("关闭", systemImage: "xmark").labelStyle(.iconOnly)
                                }
                                .accessibilityIdentifier("watch-done")
                            }.padding(22)
                        }
                    } else {
                        Button {
                            inspecting.toggle()
                            rotation = 0
                        } label: {
                            if inspecting {
                                Label { Text("返回对弈", tableName: "Yashi") } icon: { Image(systemName: "hand.tap") }
                            } else {
                                Label { Text("查看棋盘", tableName: "Yashi") } icon: { Image(systemName: "rotate.3d") }
                                    .labelStyle(.iconOnly)
                            }
                        }.accessibilityIdentifier("yashi-inspect")
                    }
                }.yashiPill()
                if inspecting { HStack { viewTools }.yashiPill() }
                if !inspecting {
                    HStack(spacing: 10) { tools() }
                        .foregroundStyle(Color.white, Color.white.opacity(0.91))
                        .lineLimit(1).minimumScaleFactor(0.78)
                        .yashiPill()
                        .accessibilityElement(children: .contain)
                        .accessibilityIdentifier("yashi-controls")
                }
            }
            .font(.title3).frame(height: 86)
            .tint(.white.opacity(0.16))
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
        .onChange(of: covered) { if covered { adjustments = false } }
    }

    private var viewTools: some View {
        Group {
            Button {
                scale = scale >= 1 ? 0.78 : 1
            } label: {
                Image(systemName: scale >= 1 ? "minus.magnifyingglass" : "plus.magnifyingglass")
            }.accessibilityLabel(Text("棋盘大小")).accessibilityIdentifier("yashi-size")
            Button {
                tilt = tilt >= 40 ? 0 : tilt < 20 ? 25 : 42
            } label: {
                HStack(spacing: 6) {
                    Image(systemName: "angle")
                    Text(verbatim: "\(Int(tilt))°").monospacedDigit().frame(width: 48)
                }
            }
            .accessibilityLabel(Text("棋盘倾角", tableName: "Yashi"))
            .accessibilityValue(Text(verbatim: "\(Int(tilt))°"))
            .accessibilityIdentifier("yashi-angle")
            Slider(value: $tilt, in: 0...42, step: 1) { Text("棋盘倾角", tableName: "Yashi") }
                .labelsHidden().frame(width: 158)
                .accessibilityValue(Text(verbatim: "\(Int(tilt))°"))
                .accessibilityIdentifier("yashi-tilt")
            Button {
                rotation = (rotation + 90).truncatingRemainder(dividingBy: 360)
            } label: {
                Label { Text("旋转棋盘", tableName: "Yashi") } icon: { Image(systemName: "rotate.right") }
                    .labelStyle(.iconOnly)
            }.accessibilityIdentifier("yashi-rotate")
            Button {
                tilt = 36
                rotation = 0
                scale = 1
            } label: {
                Label { Text("重置视角", tableName: "Yashi") } icon: { Image(systemName: "arrow.counterclockwise") }
                    .labelStyle(.iconOnly)
            }.accessibilityIdentifier("yashi-reset")
        }
    }
}

/// Large chapter targets for gaze, plus previous/next for individual moves.
/// The cursor is entirely local. Every mark is reachable via VoiceOver.
struct YashiTimeline: View {
    let count: Int
    let cursor: Int
    let seek: (Int) -> Void

    var body: some View {
        let divisions = min(4, max(1, count))
        GeometryReader { proxy in
            let unit = proxy.size.width / CGFloat(divisions + 1)
            let width = unit * CGFloat(divisions)
            let selected = width * CGFloat(cursor) / CGFloat(max(1, count))
            ZStack(alignment: .leading) {
                ZStack(alignment: .leading) {
                    Capsule().fill(.white.opacity(0.24)).frame(width: width, height: 6)
                    Capsule().fill(.mint).frame(width: selected, height: 6)
                    Circle().fill(.white).frame(width: 23, height: 23)
                        .shadow(color: .black.opacity(0.32), radius: 4, y: 1)
                        .offset(x: selected - 11.5)
                }
                .padding(.leading, unit / 2).allowsHitTesting(false)
                HStack(spacing: 0) {
                    ForEach(0...divisions, id: \.self) { mark in
                        let step = Int((Double(mark * count) / Double(divisions)).rounded())
                        Button { seek(step) } label: {
                            Circle().fill(.white.opacity(0.93)).frame(width: 10, height: 10)
                                .frame(width: unit, height: 54)
                                .background(.white.opacity(0.015), in: Circle())
                                .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .accessibilityIdentifier("watch-mark-\(mark)")
                        .accessibilityLabel("回看")
                        .accessibilityValue(Text(verbatim: "\(step) / \(count)"))
                    }
                }
            }
        }
        .frame(minWidth: 180, idealWidth: 250, maxWidth: 264, minHeight: 54, maxHeight: 54)
        .environment(\.layoutDirection, .leftToRight)
    }
}
