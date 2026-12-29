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

/// Mounted separately from the model so turning the board never turns the
/// controls upside down. A user can bring the full controls back from either
/// place, including when the board has been moved beyond reach.
struct FreeBoardStrip: View {
    let owner: UUID
    let frame: FreeBoardFrame
    @Environment(FreeBoardSpace.self) private var space

    var body: some View {
        HStack(spacing: 10) {
            frame.strip
            Divider().frame(height: 28)
            Button { space.windowRequest = owner } label: {
                Label { BoardDisplay.window.switchLabel } icon: { Image(systemName: BoardDisplay.window.symbol) }
            }
            .accessibilityIdentifier("strip-window")
            .help(BoardDisplay.window.explanation)
            .tint(Color.jade)
            FreeBoardInfoButton(strip: true)
        }
        .font(.title3.weight(.medium))
        .dynamicTypeSize(...DynamicTypeSize.xLarge)
        .labelStyle(.iconOnly)
        .lineLimit(1)
        .buttonStyle(.bordered)
        .buttonBorderShape(.circle)
        .fixedSize()
        .yashiPill()
        .disabled(space.owner != owner || space.busy || space.returning || !space.positioned || space.covered)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("free-strip")
    }
}

struct FreeBoardInfoButton: View {
    var strip = false
    @Environment(FreeBoardSpace.self) private var space

    var body: some View {
        let open = space.detailsVisible
        let action = Text(open ? "收起对局信息" : "显示对局信息", tableName: "Yashi")
        Button { space.detailsVisible.toggle() } label: {
            Label { action } icon: {
                Image(systemName: open && !strip ? "xmark" : open ? "info.circle.fill" : "info.circle")
            }.labelStyle(.iconOnly)
        }
        .accessibilityIdentifier(strip ? "strip-info" : "free-info")
        .help(action)
        .disabled(space.busy || space.returning || space.board?.inputs.needsDetails == true)
    }
}

struct YashiTable<Board: View, Header: View, Accessory: View, Tools: View, Status: View, Strip: View>: View {
    let title: BoardTitle
    let watching: Bool
    let backTitle: LocalizedStringKey
    let back: () -> Void
    let session: GroupSession?
    let freeBoard: FreeBoardInputs
    @Binding var display: BoardPresentation
    var compact = true
    @ViewBuilder let board: () -> Board
    @ViewBuilder let header: () -> Header
    @ViewBuilder let accessory: () -> Accessory
    @ViewBuilder let tools: (Bool) -> Tools
    @ViewBuilder let status: (Bool) -> Status
    @ViewBuilder let strip: () -> Strip
    @Environment(FreeBoardSpace.self) private var space

    var body: some View {
        let frame = FreeBoardFrame(inputs: freeBoard, surface: AnyView(board()), strip: AnyView(strip()))
        FreeBoardHost(board: frame, display: $display) { showWindow in
            Group {
                if space.detailsVisible || freeBoard.needsDetails || !space.opened {
                    details(showWindow)
                } else {
                    FreeBoardInfoButton()
                        .buttonStyle(YashiRoundButton())
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        } windowBoard: { open in
            WindowBoard(inputs: freeBoard, compact: compact, backTitle: backTitle, back: back, open: open) {
                board()
            } status: {
                status(true)
            } accessory: {
                discovery
                accessory()
            } tools: {
                tools(true)
            }
        } resume: { retry, showWindow in
            resume(retry: retry, showWindow: showWindow)
        }
    }

    private func details(_ showWindow: @escaping () -> Void) -> some View {
        VStack(spacing: 8) {
            HStack(spacing: 12) {
                // Let the mode switch fall back to its short label or icon
                // before compressing the players and the current turn.
                header().layoutPriority(1)
                discovery
                // The same actions stay in More when a narrow window or
                // long player names leave too little room for shortcuts.
                ViewThatFits(in: .horizontal) {
                    HStack(spacing: 10) {
                        FreeBoardPlacementButtons(shortcuts: true)
                    }.buttonStyle(YashiRoundButton()).fixedSize()
                        .disabled(!space.positioned || space.busy)
                    Color.clear.frame(width: 0, height: 1)
                }
                .layoutPriority(-1)
                BoardDisplayButton(destination: .window, action: showWindow)
                    .disabled(space.busy || !space.opened || !space.positioned)
            }
            .font(.title3).frame(height: 78)
            HStack(spacing: 10) {
                if let level = freeBoard.difficulty {
                    ComputerLevel(level: level)
                        .font(.headline).padding(.horizontal, 8)
                }
                tools(false)
                FreeBoardInfoButton()
            }
            .foregroundStyle(Color.white, Color.white.opacity(0.91))
            .lineLimit(1).minimumScaleFactor(0.78)
            .yashiPill()
            .accessibilityElement(children: .contain)
            .accessibilityIdentifier("yashi-controls")
            .font(.title3).frame(height: 86)
            .dynamicTypeSize(...DynamicTypeSize.xxLarge)
            .tint(.white.opacity(0.16))
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
    }

    private func resume(retry: @escaping () -> Void, showWindow: @escaping () -> Void) -> some View {
        VStack(spacing: 20) {
            VStack(spacing: 8) {
                Text(title.name).font(.title.bold())
                status(false).font(.headline).foregroundStyle(.secondary)
            }
            Button(action: retry) {
                Label {
                    Text(watching ? "继续观战" : "继续自由棋盘", tableName: "Yashi")
                } icon: { Image(systemName: "move.3d") }
                .frame(maxWidth: .infinity)
            }
            .buttonStyle(.borderedProminent).tint(Color.jade)
            .disabled(space.busy || space.owner != nil)
            .accessibilityIdentifier("free-retry")
            Button(action: showWindow) {
                Label { Text("使用窗口棋盘", tableName: "Yashi") } icon: { Image(systemName: "macwindow") }
                    .frame(maxWidth: .infinity)
            }
            .disabled(space.busy)
            .accessibilityIdentifier("switch-to-window")
            Button(backTitle, action: back)
                .accessibilityIdentifier(watching ? "watch-back" : "match-leave")
        }
        .multilineTextAlignment(.center)
        .dynamicTypeSize(...DynamicTypeSize.xxLarge)
        .frame(maxWidth: 420)
        .padding(36)
        .glassBackgroundEffect(in: .rect(cornerRadius: 44))
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    @ViewBuilder private var discovery: some View {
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
