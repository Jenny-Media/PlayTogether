import BoardKit
import PlayTogetherKit
import SwiftUI

/// The marker is part of the button's own hover region, with no gaze callbacks.
/// A look brightens the local marker. Only activation can submit a move.
struct YashiPointStyle: ButtonStyle {
    enum Destination { case none, move, capture, exchange }

    var circular = false
    var destination: Destination = .none
    @Environment(\.isEnabled) private var enabled
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func makeBody(configuration: Configuration) -> some View {
        let hit = circular ? AnyShape(Circle()) : AnyShape(Rectangle())
        let marked = destination != .none
        let occupied = destination == .capture || destination == .exchange
        let accent: Color = switch destination {
        case .capture: .orange
        case .exchange: .cyan
        case .none, .move: .mint
        }
        let outline = occupied && !circular
            ? AnyShape(RoundedRectangle(cornerRadius: 9, style: .continuous))
            : AnyShape(Circle())
        let resting = marked ? 0.68 : 0.015
        let pressed = configuration.isPressed
        let grow = marked && !occupied && !reduceMotion
        configuration.label
            .background {
                if enabled {
                    outline.fill(accent.opacity(occupied ? 0.17 : 0.42))
                        .overlay { outline.stroke(.white, lineWidth: marked ? 3 : 2) }
                        .overlay {
                            if marked { outline.stroke(accent, lineWidth: 1.5).padding(3) }
                        }
                        .padding(occupied ? 2 : 3)
                        .scaleEffect(marked && !occupied ? 0.70 : 1)
                        .shadow(color: marked ? .black.opacity(0.7) : accent, radius: 3)
                }
            }
            .contentShape(.interaction, hit)
            .contentShape(.hoverEffect, hit)
            .hoverEffect(isEnabled: enabled) { effect, active, _ in
                effect.opacity(active || pressed ? 1 : resting)
                    .scaleEffect(active && grow ? 1.18 : 1)
            }
            .accessibilityActivationPoint(.center)
    }
}

extension EnvironmentValues {
    @Entry var yashiLobby: GroupSetup?
    @Entry var yashiAngled = false
    @Entry var yashiBearing = 0.0
    @Entry var yashiCovered = false
}

/// Match the icon, hover region and single glass surface at every text size.
struct YashiRoundButton: ButtonStyle {
    @Environment(\.isEnabled) private var enabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .labelStyle(.iconOnly)
            .font(.system(size: 25, weight: .semibold))
            .foregroundStyle(.white.opacity(enabled ? 1 : 0.45))
            .frame(width: 68, height: 68)
            .background(.black.opacity(configuration.isPressed ? 0.42 : 0.22), in: Circle())
            .glassBackgroundEffect(in: Circle())
            .contentShape(.interaction, Circle())
            .contentShape(.hoverEffect, Circle())
            .hoverEffect(.highlight, isEnabled: enabled)
            .fixedSize()
    }
}

extension View {
    func yashiPill() -> some View {
        self.padding(.horizontal, 12).padding(.vertical, 9)
            .background(.black.opacity(0.26), in: Capsule())
            .glassBackgroundEffect(in: Capsule())
            .overlay { Capsule().strokeBorder(.white.opacity(0.20), lineWidth: 1.25).allowsHitTesting(false) }
    }
}

/// Local to one match and viewer. The owner keeps it while scoring or reconnecting.
struct YashiPose: Equatable {
    var pitch = 47.0
    var yaw = 0.0
    var zoom = 0.94
    // For Go the user adjusts degrees above the desk, starting at rest.
    var goInclination = 0.0

    // A 90° SwiftUI transform collapses every accessibility row to zero height.
    // Cant the whole Go table together so the board stays flush on all four feet.
    static let desktopPitch = 87.0

    static let spectator = YashiPose(pitch: 49, yaw: 19)

    // A tall back rank can hide its own pawns from a low viewing angle.
    static func maximumPitch(for title: BoardTitle) -> Double { title == .chess ? 37 : 51 }

    func pitch(for title: BoardTitle) -> Double {
        title == .go ? Self.desktopPitch - goInclination : min(pitch, Self.maximumPitch(for: title))
    }

    mutating func turn() {
        yaw += 90
        if yaw > 180 { yaw -= 360 }
    }
}

/// Dimensions are in points relative to one common desktop. Rotation and zoom
/// change the board, never the supporting surface, bowls or controls.
struct YashiLayout {
    static let gridSeparation: CGFloat = 0.5
    let extent: CGFloat
    let span: CGFloat
    let angle: Double
    let turn: Double
    let inset: CGFloat
    let bowls: Bool
    let goban: Bool
    var deskWidth: CGFloat { extent * 1.76 }
    var deskDepth: CGFloat { extent * (goban ? 1.05 : 1.40) }
    var deskCenter: CGFloat { -extent * (goban ? 0.10 : 0.23) }
    // Front feet meet the desk first. At higher tilt the beveled rim
    // becomes the lowest point. Compute support after rotating the square.
    var supportHeight: CGFloat {
        guard goban else { return extent * 0.41 }
        let bearing = turn * .pi / 180
        let width = abs(cos(bearing)) + abs(sin(bearing))
        let tip = (YashiPose.desktopPitch - angle) * .pi / 180
        let feet = span * (0.425 * width + 0.04) * sin(tip)
        let rim = span * ((0.5 * width) * sin(tip) - 0.03 * cos(tip))
        return max(feet, rim)
    }
    var bowlX: CGFloat { extent * (goban ? 0.563 : 0.706) }
    var bowlY: CGFloat { extent * (goban ? 0.09 : 0.168) }
    var bowlWidth: CGFloat { extent * (goban ? 0.253 : 0.197) }
    var lift: CGFloat { extent * (goban ? 0.385 : 0.274) }
    // Keep the control surface in front of the desk lip, even at its center.
    var controlDepth: CGFloat { extent * (goban ? 0.82 : 0.81) }
    let headerOffset: CGFloat
    let toolOffset: CGFloat
    var distance: CGFloat {
        goban ? extent * 0.365 - supportHeight : -extent * (chess ? 0.013 : 0.073)
    }
    let chess: Bool

    init(_ size: CGSize, pose: YashiPose, title: BoardTitle, aspect: CGFloat, covered: Bool) {
        extent = min(max(1, size.height), max(1, size.width) * 0.564, 808)
        turn = covered ? 0 : pose.yaw
        angle = covered ? 0 : pose.pitch(for: title)
        goban = title == .go && !covered
        chess = title == .chess
        headerOffset = goban ? max(0, size.height / 2 - extent * (0.03 + 0.012 * pose.goInclination)) : 0
        // Leave the full tool hit area below the nearest row even when the
        // spatial front edge and the toolbar look separate in perspective.
        toolOffset = goban ? extent * 0.36 + 43 - size.height / 2 - 51 : -extent * 0.298
        let theta = turn * .pi / 180
        let footprint = abs(cos(theta)) + abs(sin(theta))
        let foreshortening = cos(angle * .pi / 180)
        // Fit corners within the space between bowls. Preserve a strictly
        // increasing zoom response even at the shallowest viewing angle.
        let clearance = title == .chess ? 0.716 : 0.792
        let upper = min(1.043 / (1 + (footprint - 1) * 0.66),
                        1.15 / footprint, clearance / (foreshortening * footprint))
        // Keep even the far 19×19 corner targets in front of the window plane.
        // Moving the whole table closer instead would clip the front controls.
        let tableFit = goban ? min(upper, 0.82 / footprint) : upper
        span = covered ? extent * 0.73 : extent * tableFit * pose.zoom
        inset = span * min(aspect, 1 / aspect) * 0.096 + (goban ? Self.gridSeparation : 0)
        bowls = (title == .go || title == .gomoku) && !covered
    }
}

/// A host can lose the listener for new arrivals while everyone at the table keeps playing.
enum YashiRecovery {
    case none, discovery, reconnecting, retry

    var needsPanel: Bool { self == .reconnecting || self == .retry }
}

extension GroupSession {
    var yashiRecovery: YashiRecovery {
        if status == .reconnecting { return .reconnecting }
        guard canRetry else { return .none }
        if status == .hosting, error == .unavailable, snapshot?.phase == .playing { return .discovery }
        return .retry
    }
}

struct YashiTable<Board: View, Header: View, Tools: View>: View {
    let title: BoardTitle
    let watching: Bool
    var aspect: CGFloat = 1
    @Binding var pose: YashiPose
    let session: GroupSession?
    let freeBoard: FreeBoardInputs
    @ViewBuilder let board: () -> Board
    @ViewBuilder let header: () -> Header
    @ViewBuilder let tools: () -> Tools
    @Environment(\.yashiCovered) private var covered
    @State private var adjustments = false

    var body: some View {
        FreeBoardHost(board: FreeBoardFrame(inputs: freeBoard, surface: AnyView(board()))) {
            layout(free: true)
        } fallback: {
            layout(free: false)
        }
    }

    private func layout(free: Bool) -> some View {
        GeometryReader { outer in
            let area = CGSize(width: outer.size.width, height: outer.size.height - 180)
            let layout = YashiLayout(area, pose: pose, title: title, aspect: aspect, covered: covered)
            VStack(spacing: 8) {
                HStack(spacing: 12) {
                    header()
                    if let session, session.yashiRecovery == .discovery {
                        Button(action: session.retryConnection) {
                            ViewThatFits(in: .horizontal) {
                                Label {
                                    Text("暂时无法加入 · 重试", tableName: "Yashi")
                                } icon: { Image(systemName: "wifi.exclamationmark") }
                                .fixedSize()
                                Image(systemName: "wifi.exclamationmark")
                            }
                        }
                        .tint(.orange)
                        .accessibilityLabel(Text("暂时无法加入 · 重试", tableName: "Yashi"))
                        .accessibilityIdentifier("nearby-reconnect")
                        .help(Text("暂时无法加入 · 重试", tableName: "Yashi"))
                    }
                }
                .font(.title3).frame(height: 78)
                .offset(y: free ? 0 : layout.headerOffset)
                if !free {
                    GeometryReader { proxy in
                        table(layout)
                            .offset(z: covered ? 0 : layout.lift)
                            .offset(y: covered ? 0 : layout.distance)
                            .frame(width: proxy.size.width, height: proxy.size.height)
                            .accessibilityElement(children: .contain)
                            .accessibilityIdentifier("yashi-board")
                    }
                }
                HStack(spacing: 12) {
                    if !free && title != .xiangqi {
                        HStack(spacing: 12) {
                            Button {
                                adjustments.toggle()
                            } label: {
                                if adjustments {
                                    Label("完成", systemImage: "checkmark")
                                } else {
                                    Label { Text("查看棋盘", tableName: "Yashi") } icon: { Image(systemName: "rotate.3d") }
                                        .labelStyle(.iconOnly)
                                }
                            }
                            .accessibilityIdentifier(watching ? (adjustments ? "watch-done" : "watch-adjust") : "yashi-inspect")
                        }.yashiPill()
                    }
                    if !free && adjustments { viewTools.yashiPill() }
                    else {
                        HStack(spacing: 10) { tools() }
                            .foregroundStyle(Color.white, Color.white.opacity(0.91))
                            .lineLimit(1).minimumScaleFactor(0.78)
                            .yashiPill()
                            .accessibilityElement(children: .contain)
                            .accessibilityIdentifier("yashi-controls")
                    }
                }
                .font(.title3).frame(height: 86)
                .dynamicTypeSize(...DynamicTypeSize.xxLarge)
                .offset(y: free || covered ? 0 : layout.toolOffset)
                .tint(.white.opacity(0.16))
                .offset(z: free || covered ? 0 : layout.controlDepth)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
        .onChange(of: covered) { if covered { adjustments = false } }
    }

    private func shadowShape(_ span: CGFloat) -> AnyShape {
        if title == .star { return AnyShape(YashiOutline.star) }
        if title == .junqi && aspect == 1 { return AnyShape(YashiOutline.cross) }
        return AnyShape(RoundedRectangle(cornerRadius: span * 0.038))
    }

    private func table(_ layout: YashiLayout) -> some View {
        let span = layout.span
        let width = span * min(1,aspect)
        let height = span / max(1,aspect)
        return ZStack {
            if !covered {
                ZStack {
                    YashiDesk(unit: layout.extent, width: layout.deskWidth, depth: layout.deskDepth)
                        .frame(width: layout.deskWidth, height: layout.deskDepth)
                        .offset(y: layout.deskCenter)
                    if !layout.goban || layout.supportHeight > 1 {
                        YashiStand(height: layout.supportHeight)
                            .frame(width: layout.extent, height: layout.extent)
                    }
                    // Project the soft shadow onto the fixed desktop.
                    ZStack {
                        ForEach(0..<8, id: \.self) { index in
                            let spread = span * CGFloat(index) * 0.008
                            shadowShape(span)
                                .fill(.black.opacity(0.14 - 0.016 * Double(index)))
                                .frame(width: width * 0.974 + spread, height: height * 0.974 + spread)
                        }
                    }
                    .blur(radius: span * 0.023)
                    .rotationEffect(.degrees(layout.turn))
                    .scaleEffect(x: 1, y: max(0.32, sin(layout.angle * .pi / 180)))
                    .offset(z: 1.8)
                    .allowsHitTesting(false)
                    if layout.bowls {
                        ForEach([false, true], id: \.self) { black in
                            let d = layout.bowlWidth
                            YashiBowl(black: black, goban: layout.goban)
                                .frame(width: d, height: d)
                                .offset(x: (black ? 1 : -1) * layout.bowlX, y: layout.bowlY)
                        }
                    }
                }
                .frame(width: layout.extent, height: layout.extent)
                .rotation3DEffect(.degrees(layout.goban ? YashiPose.desktopPitch : 90), axis: (1,0,0))
                .offset(y: layout.supportHeight)
                .allowsHitTesting(false)
            }
            board()
                .environment(\.yashiAngled, layout.angle >= 15)
                .environment(\.yashiBearing, layout.turn)
                .environment(\.boardDragPlane, BoardDragPlane(pitch: layout.angle, bearing: layout.turn))
                .background(.black.opacity(0.01))
                // Retire the old gesture recognizers on entry and exit. A
                // drag or covered-piece hold must not cross a pose change.
                .id(adjustments)
                .disabled(adjustments || watching)
                .allowsHitTesting(!adjustments && !watching)
                .frame(width: span, height: span)
                .rotation3DEffect(.degrees(layout.turn), axis: (0,0,1))
                .offset(z: covered ? 0 : layout.inset)
                .rotation3DEffect(.degrees(layout.angle), axis: (1,0,0))
        }
        .frame(width: layout.extent, height: layout.extent)
    }

    private var tilt: Binding<Double> {
        if title == .go { return $pose.goInclination }
        return Binding(get: { pose.pitch(for: title) }, set: { pose.pitch = $0 })
    }

    private var viewTools: some View {
        HStack(spacing: 14) {
            Button {
                pose.zoom = pose.zoom >= 0.93 ? 0.82 : 1
            } label: {
                Image(systemName: pose.zoom >= 0.93 ? "minus.magnifyingglass" : "plus.magnifyingglass")
            }.accessibilityLabel(Text("棋盘大小")).accessibilityIdentifier("yashi-size")
            Slider(value: $pose.zoom, in: 0.75...1)
                .accessibilityLabel(Text("棋盘大小"))
                .accessibilityIdentifier("yashi-zoom")
            Button {
                if title == .go {
                    pose.goInclination = pose.goInclination < 12 ? 12 : pose.goInclination < 35 ? 43 : 0
                } else if title == .chess {
                    pose.pitch = pose.pitch(for: title) >= 35 ? 27 : pose.pitch < 31 ? 32 : 37
                } else {
                    pose.pitch = pose.pitch >= 47 ? 32 : pose.pitch < 40 ? 42 : 50
                }
            } label: {
                HStack(spacing: 6) {
                    Image(systemName: "angle")
                    Text(verbatim: "\(Int(tilt.wrappedValue))°").monospacedDigit().frame(width: 48)
                }
            }
            .accessibilityLabel(Text("棋盘倾角", tableName: "Yashi"))
            .accessibilityValue(Text(verbatim: "\(Int(tilt.wrappedValue))°"))
            .accessibilityIdentifier("yashi-angle")
            Slider(value: tilt, in: title == .go ? 0...45 : 27...YashiPose.maximumPitch(for: title), step: 1) { Text("棋盘倾角", tableName: "Yashi") }
                .labelsHidden().accessibilityIdentifier("yashi-tilt")
            Button { pose.turn() } label: {
                Label { Text("旋转棋盘", tableName: "Yashi") } icon: { Image(systemName: "rotate.right") }
                    .labelStyle(.iconOnly)
            }.accessibilityIdentifier("yashi-rotate")
            Slider(value: $pose.yaw, in: -180...180, step: 1) { Text("旋转棋盘", tableName: "Yashi") }
                .labelsHidden().accessibilityIdentifier("yashi-bearing")
            Button {
                pose = watching ? .spectator : YashiPose()
            } label: {
                Label { Text("重置视角", tableName: "Yashi") } icon: { Image(systemName: "arrow.counterclockwise") }
                    .labelStyle(.iconOnly)
            }.accessibilityIdentifier("yashi-reset")
        }
        .frame(maxWidth: 830)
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
