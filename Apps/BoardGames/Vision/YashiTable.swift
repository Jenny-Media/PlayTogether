import SwiftUI

/// Give each small point its own gaze highlight. The default button
/// chrome would make neighbouring cells' hit areas overlap.
struct YashiPointStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .background(configuration.isPressed ? Color.white.opacity(0.25) : .clear, in: .circle)
            .contentShape(.hoverEffect, Circle())
            .hoverEffect(.highlight)
            .accessibilityActivationPoint(.center)
    }
}

extension EnvironmentValues {
    @Entry var yashiLobby: GroupSetup?
    @Entry var yashiAngled = false
    @Entry var yashiCovered = false
}

/// Keep the interactive plane at the window origin. A displaced, tilted
/// plane can send a gaze or accessibility tap to a neighbouring cell.
/// Inspect and Watch never submit moves, even during a view transition.
struct YashiTable<Board: View, Controls: View>: View {
    let watching: Bool
    @ViewBuilder let board: () -> Board
    @ViewBuilder let controls: () -> Controls
    @AppStorage("yashi.tilt") private var tilt = 25.0
    @Environment(\.yashiCovered) private var covered
    @State private var inspecting = false
    @State private var rotation = 0.0

    private var viewing: Bool { (inspecting || watching) && !covered }

    var body: some View {
        GeometryReader { proxy in
            HStack(spacing: 16) {
                let extent = min(proxy.size.height, proxy.size.width - 410)
                let angle = viewing ? tilt : 0
                let turn = viewing ? rotation : 0
                GeometryReader { pane in
                    let crosswise = turn == 90 || turn == 270
                    // Swap the size proposal before rotating a rectangular
                    // board. This also fits army games in narrow windows.
                    let size = pane.size
                    board()
                        .environment(\.yashiAngled, angle >= 15)
                        .disabled(inspecting || watching)
                        .allowsHitTesting(!inspecting && !watching)
                        .frame(width: crosswise ? size.height : size.width,
                               height: crosswise ? size.width : size.height)
                        .rotationEffect(.degrees(turn))
                        .rotation3DEffect(.degrees(angle), axis: (x: 1, y: 0, z: 0))
                        .offset(z: viewing ? size.height * (0.06 + 0.5 * sin(angle * .pi / 180)) : 0)
                        .position(x: size.width / 2, y: size.height / 2)
                }
                .padding(.horizontal, extent * (viewing ? 0.08 : 0.025))
                .padding(.vertical, extent * (viewing ? 0.055 : 0.025))
                .padding(.bottom, extent * (viewing ? 0.14 : 0.04))
                .accessibilityElement(children: .contain)
                .accessibilityIdentifier("yashi-board")
                controls()
                    .disabled(inspecting)
                    .padding(22)
                    .frame(width: min(505, max(410, proxy.size.width * 0.38)))
                    .background(.black.opacity(0.19), in: RoundedRectangle(cornerRadius: 32))
                    .accessibilityElement(children: .contain)
                    .accessibilityIdentifier("yashi-controls")
            }
            .padding(12)
        }
        .ornament(attachmentAnchor: .scene(.bottom), contentAlignment: .center) {
            HStack(spacing: 14) {
                YashiEnvironmentButton()
                if !watching {
                    Button {
                        inspecting.toggle()
                        rotation = 0
                    } label: {
                        if inspecting {
                            Label { Text("返回对弈", tableName: "Yashi") } icon: { Image(systemName: "hand.tap") }
                        } else {
                            Label { Text("查看棋盘", tableName: "Yashi") } icon: { Image(systemName: "rotate.3d") }
                        }
                    }
                    .accessibilityIdentifier("yashi-inspect")
                }
                if viewing {
                    Divider().frame(height: 32)
                    Image(systemName: "angle").accessibilityHidden(true)
                    Slider(value: $tilt, in: 0...42, step: 1) { Text("棋盘倾角", tableName: "Yashi") }
                        .labelsHidden().frame(width: 140)
                        .accessibilityValue(Text(verbatim: "\(Int(tilt))°"))
                        .accessibilityIdentifier("yashi-tilt")
                    Button {
                        rotation = (rotation + 90).truncatingRemainder(dividingBy: 360)
                    } label: {
                        Label { Text("旋转棋盘", tableName: "Yashi") } icon: { Image(systemName: "rotate.right") }
                            .labelStyle(.iconOnly)
                    }
                    .accessibilityIdentifier("yashi-rotate")
                    Button {
                        tilt = 25
                        rotation = 0
                    } label: {
                        Label { Text("重置视角", tableName: "Yashi") } icon: { Image(systemName: "arrow.counterclockwise") }
                            .labelStyle(.iconOnly)
                    }
                    .accessibilityIdentifier("yashi-reset")
                }
            }
            .padding(12).glassBackgroundEffect(in: Capsule())
        }
    }
}
