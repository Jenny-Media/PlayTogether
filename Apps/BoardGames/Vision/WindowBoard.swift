import RealityKit
import SwiftUI

extension EnvironmentValues {
    @Entry var windowBoard = false
    @Entry fileprivate var roomBoardDisplay: Binding<BoardPresentation>?
}

/// The starting display is a device preference, never part of room rules.
enum BoardDisplay: String, CaseIterable {
    case window, free
    static let fallback = BoardDisplay.window

    @MainActor static let key: String = {
        #if DEBUG && targetEnvironment(simulator)
        if BoardAccess.isolatedHostFixture, let run = ProcessInfo.processInfo.environment["BOARD_HOST_TEST"] {
            return "board.display.test." + run
        }
        #endif
        return "board.display"
    }()

    @MainActor static func initial(in defaults: UserDefaults = .standard) -> Self {
        defaults.string(forKey: key).flatMap(Self.init(rawValue:)) ?? fallback
    }

    var label: Text {
        switch self {
        case .free: Text("自由棋盘", tableName: "Yashi")
        case .window: Text("窗口棋盘", tableName: "Yashi")
        }
    }

    var symbol: String {
        self == .free ? "move.3d" : "macwindow"
    }

    var explanation: Text {
        switch self {
        case .window: Text("使用窗口棋盘时，可以同时查看其他 App。", tableName: "Yashi")
        case .free: Text("可自由移动、旋转和缩放棋盘。其他 App 的窗口会暂时隐藏。", tableName: "Yashi")
        }
    }

    var switchLabel: Text {
        switch self {
        case .free: Text("切换到自由棋盘", tableName: "Yashi")
        case .window: Text("切换到窗口棋盘", tableName: "Yashi")
        }
    }
}

/// Only the two board modes are preferences. A dismissed or denied space
/// stays suspended for this session until the wearer chooses a board.
enum BoardPresentation: Equatable {
    case window, free, suspended

    @MainActor static func initial() -> Self {
        BoardDisplay.initial() == .window ? .window : .free
    }
}

/// A nearby rematch replaces the round view. Keep the choice above that
/// boundary, scoped to this window's current room, even when changing seats.
struct RoomBoardDisplay: ViewModifier {
    @State private var display = BoardPresentation.initial()

    func body(content: Content) -> some View {
        content.environment(\.roomBoardDisplay, $display)
    }
}

/// Practice reuses the same table for a rematch. Its choice ends with the table.
@propertyWrapper
@MainActor
struct BoardDisplayChoice: DynamicProperty {
    @Environment(\.roomBoardDisplay) private var room
    @State private var practice = BoardPresentation.initial()

    var projectedValue: Binding<BoardPresentation> { room ?? $practice }
    var wrappedValue: BoardPresentation {
        get { projectedValue.wrappedValue }
        nonmutating set { projectedValue.wrappedValue = newValue }
    }
}

struct BoardDisplayPicker: View {
    @AppStorage(BoardDisplay.key) private var display = BoardDisplay.fallback

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("默认棋盘", tableName: "Yashi")
            Picker(selection: $display) {
                ForEach(BoardDisplay.allCases, id: \.self) { mode in
                    mode.label.tag(mode)
                        .help(mode.explanation)
                        .accessibilityHint(mode.explanation)
                }
            } label: { Text("默认棋盘", tableName: "Yashi") }
            .pickerStyle(.segmented)
            .accessibilityIdentifier("board-display")
            display.explanation
                .font(.footnote).foregroundStyle(.secondary)
        }
    }
}

struct BoardDisplayButton: View {
    let destination: BoardDisplay
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            ViewThatFits(in: .horizontal) {
                Label { destination.switchLabel } icon: { Image(systemName: destination.symbol) }
                    .fixedSize()
                Label { destination.label } icon: { Image(systemName: destination.symbol) }
                    .fixedSize()
                Image(systemName: destination.symbol)
            }
        }
        .buttonStyle(.borderedProminent)
        .tint(Color.jade)
        .font(.headline)
        .dynamicTypeSize(...DynamicTypeSize.xxLarge)
        .accessibilityLabel(destination.switchLabel)
        .accessibilityIdentifier(destination == .free ? "switch-to-free" : "switch-to-window")
        .help(destination.explanation)
        .accessibilityHint(destination.explanation)
    }
}

// The shelf, lobby and free-board controls need the original minimum width.
// Let only this window shrink when its board is the sole pane.
private struct CompactBoardKey: PreferenceKey {
    static let defaultValue = false
    static func reduce(value: inout Bool, nextValue: () -> Bool) { value = value || nextValue() }
}

struct BoardWindowSizing: ViewModifier {
    @State private var compact = false

    static func minimumWidth(compact: Bool) -> CGFloat { compact ? 720 : 960 }

    func body(content: Content) -> some View {
        content
            .frame(minWidth: Self.minimumWidth(compact: compact), minHeight: 660)
            .onPreferenceChange(CompactBoardKey.self) { compact = $0 }
    }
}

/// Share the exact layout between the upright surface and its invisible
/// reference. A window can move or resize while an immersive space is open.
extension FreeBoardInputs {
    var windowAspect: CGFloat {
        guard focus == .board else { return 1 }
        return position.title == .xiangqi ? XiangqiFace.spatialAspect : position.boardAspect
    }
}

struct BoardWindowLayout {
    let height, width, boardWidth, rail: CGFloat

    init(size: CGSize, inputs: FreeBoardInputs) {
        let board = FreeBoardGeometry(title: inputs.position.title, aspect: inputs.position.boardAspect)
        self.init(size: size, aspect: inputs.windowAspect, rim: CGFloat(board.rim / board.width))
    }

    // The measured window origin covers the playable face only. Surround
    // that face with the same perimeter that the player grabs in space.
    init(size: CGSize, aspect: CGFloat, rim: CGFloat) {
        height = max(0, size.height - 184)
        let maxFace = height / (1 / aspect + 2 * rim)
        width = min(size.width, max(720, maxFace * (1 + 2 * rim) + 40))
        boardWidth = max(0, min((width - 40) / (1 + 2 * rim), maxFace))
        rail = boardWidth * rim
    }
}

struct BoardWindowReference: View {
    let origin: Entity
    let inputs: FreeBoardInputs
    @PhysicalMetric(from: .meters) private var pointsPerMeter: CGFloat = 1

    var body: some View {
        GeometryReader { bounds in
            let layout = BoardWindowLayout(size: bounds.size, inputs: inputs)
            // The anchor's basis vectors each span one board width. Read
            // them in immersive space to include the system's window scale.
            let width = Float(layout.boardWidth / pointsPerMeter)
            RealityView { content in
                content.add(origin)
                origin.scale = SIMD3(repeating: width)
            } update: { _ in
                origin.scale = SIMD3(repeating: width)
            }
            .frame(width: 1, height: 1)
            .position(x: bounds.size.width / 2, y: 88 + layout.height / 2)
        }
        .allowsHitTesting(false).accessibilityHidden(true)
    }
}

/// Keep one upright playing surface between two stable rails. The board owns
/// its full proposal so gaze targets, hit testing and drag coordinates agree.
struct WindowBoard<Board: View, Status: View, Accessory: View, Tools: View>: View {
    let inputs: FreeBoardInputs
    let compact: Bool
    let backTitle: LocalizedStringKey
    let back: () -> Void
    let open: () -> Void
    @ViewBuilder let board: () -> Board
    @ViewBuilder let status: () -> Status
    @ViewBuilder let accessory: () -> Accessory
    @ViewBuilder let tools: () -> Tools
    @Environment(FreeBoardSpace.self) private var space
    @Environment(\.yashiCovered) private var covered
    @Environment(\.scenePhase) private var phase

    private var watching: Bool { inputs.cursor != nil }

    var body: some View {
        GeometryReader { bounds in
            let aspect = inputs.windowAspect
            let layout = BoardWindowLayout(size: bounds.size, inputs: inputs)
            let (height, width, boardWidth) = (layout.height, layout.width, layout.boardWidth)
            VStack(spacing: 0) {
                HStack(spacing: 12) {
                    Button(action: back) {
                        Label(backTitle, systemImage: "chevron.left")
                            .labelStyle(.iconOnly)
                    }
                    .accessibilityIdentifier(watching ? "watch-back" : "match-leave")
                    if width >= 700 {
                        Text(verbatim: "棋")
                            .font(.system(size: 30, weight: .medium, design: .serif))
                            .frame(width: 50, height: 50)
                            .background(.linearGradient(colors: [.red, Color(red: 0.48, green: 0.09, blue: 0.05)],
                                                        startPoint: .topLeading, endPoint: .bottomTrailing),
                                        in: .rect(cornerRadius: 14))
                            .accessibilityHidden(true)
                    }
                    VStack(alignment: .leading, spacing: 3) {
                        HStack(spacing: 7) { status() }
                            .font(.title.bold())
                            .allowsTightening(true)
                            .layoutPriority(1)
                        HStack(spacing: 10) {
                            Text(inputs.position.title.name)
                            if let difficulty = inputs.difficulty { ComputerLevel(level: difficulty) }
                            if !watching {
                                if case .go(let game) = inputs.position, game.board.scoring {
                                    let score = game.board.score
                                    Text("黑 \(score.black) · 白 \(score.white.formatted())")
                                        .accessibilityIdentifier("go-score")
                                        .layoutPriority(1)
                                } else {
                                    Text("第 \(inputs.position.moveCount) 手")
                                }
                            }
                        }
                        .font(.callout).monospacedDigit().foregroundStyle(.secondary)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    accessory()
                    BoardDisplayButton(destination: .free, action: open)
                        .disabled(space.busy || space.owner != nil)
                }
                .frame(height: 88)
                .padding(.horizontal, 4)
                board()
                    .environment(\.windowBoard, true)
                    .frame(width: boardWidth, height: boardWidth / aspect)
                    .background {
                        if layout.rail > 0 {
                            BoardRim(corner: layout.rail * 0.16, rail: layout.rail)
                        }
                    }
                    .frame(height: height)
                    .disabled(covered || phase != .active)
                    .allowsHitTesting(!covered && phase == .active)
                    .accessibilityHidden(covered || phase != .active)
                    .accessibilityElement(children: .contain)
                    .accessibilityIdentifier("window-" + inputs.position.title.rawValue)
                HStack(spacing: 8) { tools() }
                    .frame(height: 96)
                    .accessibilityElement(children: .contain)
                    .accessibilityIdentifier("yashi-controls")
            }
            .font(.title3)
            .lineLimit(1).minimumScaleFactor(0.76)
            .dynamicTypeSize(...DynamicTypeSize.xxLarge)
            .foregroundStyle(.white, .white.opacity(0.87))
            .tint(.white.opacity(0.15))
            .padding(.horizontal, 20)
            .frame(width: width)
            .background(.black.opacity(0.16), in: .rect(cornerRadius: 46))
            .glassBackgroundEffect(in: .rect(cornerRadius: 46))
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .preference(key: CompactBoardKey.self, value: compact)
    }
}
