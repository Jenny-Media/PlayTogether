import SwiftUI
import RealityKit
import BoardKit
import StarCore
import XiangqiCore

/// One local presentation, owned by the window that opened it. The window
/// keeps its match, transport, practice save and confirmation state throughout.
@MainActor @Observable final class FreeBoardSpace {
    static let id = "board-games.free-board"
    private(set) var owner: UUID?
    private(set) var opened = false
    private(set) var busy = false
    private(set) var board: FreeBoardFrame?
    private(set) var locale = Locale.current
    private(set) var covered = false
    var locked = false
    private var expanded = true
    var detailsVisible: Bool {
        get { expanded || board?.inputs.needsDetails == true }
        set { expanded = newValue }
    }
    private(set) var windowRequest: UUID?
    private(set) var enteringFromWindow = false
    private(set) var returning = false

    // A remote rematch can replace this table during the animation. Commit
    // the room choice on tap. Only the outgoing owner keeps rendering in 3D.
    func requestWindow(_ id: UUID) {
        guard owner == id, opened, !busy, !returning, windowRequest == nil else { return }
        windowRequest = id
        presentation?.wrappedValue = .window
    }

    func prepareReturn(_ id: UUID, animated: Bool) async -> Bool {
        guard owner == id, !busy, !returning else { return false }
        returning = true
        if animated, positioned, !covered, let rig,
           rig.beginTransfer(toWindow: true, window: controlsPosition) {
            try? await Task.sleep(for: .seconds(FreeBoardRig.transferDuration))
        }
        guard owner == id, returning else { return false }
        if Task.isCancelled {
            rig?.finishTransfer()
            returning = false
            windowRequest = nil
            return false
        }
        return true
    }

    struct AlignmentRequest: Equatable {
        let id = UUID()
        let direction: BoardAlignment
    }
    var alignment: AlignmentRequest?
    var automaticAlignment: Bool {
        UserDefaults.standard.object(forKey: BoardPlacement.key) as? Bool ?? true
    }
    private(set) var positioned = false
    private(set) var reset = 0
    var canAlign: Bool { opened && positioned && !locked && !returning }

    func resetPosition() {
        pose?.wrappedValue = nil
        positioned = false
        reset += 1
    }

    // The space can open before its first tracked pose. A late completion
    // from the last game or reset must never enable the new board's controls.
    func didPosition(_ id: UUID, request: Int, rig: FreeBoardRig? = nil) {
        guard owner == id, reset == request else { return }
        self.rig = rig
        positioned = true
    }

    @ObservationIgnored private weak var rig: FreeBoardRig?
    @ObservationIgnored private var pose: Binding<FreeBoardPose?>?
    @ObservationIgnored private var detailsChoice: Binding<Bool>?
    var returningPose: FreeBoardPose? { pose?.wrappedValue }

    // Owned by the presenting window. Read at placement and mode switches.
    @ObservationIgnored private weak var controlsOrigin: Entity?
    @ObservationIgnored private var presentation: Binding<BoardPresentation>?

    var controlsPosition: SIMD3<Float>? {
        guard let matrix = controlsOrigin?.transformMatrix(relativeTo: .immersiveSpace) else { return nil }
        let p = matrix.columns.3
        return SIMD3(p.x, p.y, p.z)
    }

    func present(_ id: UUID, board: FreeBoardFrame, locale: Locale, covered: Bool,
                 controlsOrigin: Entity? = nil, presentation: Binding<BoardPresentation>? = nil,
                 pose: Binding<FreeBoardPose?>? = nil, detailsChoice: Binding<Bool>? = nil,
                 fromWindow: Bool = false,
                 open: () async -> Bool, dismiss: () async -> Void) async {
        guard owner == nil, !busy else { return }
        owner = id
        self.detailsChoice = detailsChoice
        expanded = detailsChoice?.wrappedValue ?? true
        enteringFromWindow = fromWindow
        self.controlsOrigin = controlsOrigin
        self.presentation = presentation
        self.pose = pose
        busy = true
        locked = false
        update(id, board: board, locale: locale, covered: covered)
        defer { busy = false }
        guard await open() else {
            // A new round may already have retired this scene. The original
            // session still owns the request until the system replies.
            if owner != id, presentation?.wrappedValue == .free {
                presentation?.wrappedValue = .suspended
            }
            didClose(id)
            return
        }
        // Leaving the match while the system is opening the space must
        // neither orphan the board nor dismiss a subsequent match.
        guard owner == id else { await dismiss(); return }
        opened = true
    }

    func update(_ id: UUID, board: FreeBoardFrame, locale: Locale, covered: Bool) {
        guard owner == id else { return }
        self.board = board
        self.locale = locale
        self.covered = covered
    }

    func leave(_ id: UUID, interrupted: Bool = false, dismiss: @escaping @MainActor () async -> Void) {
        guard owner == id else { return }
        let close = opened
        didClose(id, interrupted: interrupted)
        guard close else { return }
        busy = true
        Task {
            await dismiss()
            busy = false
        }
    }

    func didClose(_ id: UUID, interrupted: Bool = true) {
        guard owner == id else { return }
        // The match window outlives the immersive scene. Only the current
        // owner can write to its pose, and only after tracking succeeded.
        if positioned, let saved = rig?.savedPose { pose?.wrappedValue = saved }
        detailsChoice?.wrappedValue = expanded
        detailsChoice = nil
        rig = nil
        pose = nil
        // A rematch intentionally retires the old scene. Only a system
        // dismissal, denied request or failed placement needs local consent.
        if interrupted, presentation?.wrappedValue == .free {
            presentation?.wrappedValue = .suspended
        }
        presentation = nil
        owner = nil
        returning = false
        enteringFromWindow = false
        windowRequest = nil
        controlsOrigin = nil
        alignment = nil
        board = nil
        opened = false
        positioned = false
    }
}

extension EnvironmentValues {
    @Entry var freeBoardOwner: UUID?
    @Entry var freeBoardOverlay = false
}

/// Snapshot only the presentation inputs. Keep the original window binding
/// for taps, drag selection and move confirmation (including locally flipped seats).
struct FreeBoardInputs: Equatable {
    let position: BoardPosition
    var cursor: Int?
    var flipped = false
    var orientation = 0
    var playable = false
    var focus = YashiFocus.board
    var selection = XiangqiSelection()
    var chess = ChessSelection()
    var route = StarSelection()
    var pick = JunqiPick()
    var deployment: JunqiDraft?
    var pending: UUID?
    var revision: Int?
    var difficulty: BoardDifficulty?
    var requiresPanel = false
    var recovery = YashiRecovery.none
    var awaitingMove = false
    var reviewing = false

    // A selected piece alone only needs board highlights. Expose actions
    // that are unavailable on the strip, including a host's discovery retry.
    var needsDetails: Bool {
        requiresPanel || recovery != .none || pending != nil || focus != .board
    }

    var hasSelection: Bool {
        selection.origin != nil || chess.origin != nil || pick.origin != nil ||
        !route.path.isEmpty || pending != nil || focus != .board
    }
}

struct FreeBoardFrame {
    let inputs: FreeBoardInputs
    let surface: AnyView
    var strip = AnyView(EmptyView())
}

private struct BoardInputs: Equatable {
    let content: FreeBoardInputs
    let covered: Bool
    let locale: Locale
    let mode: BoardMoveMode
}

// Keep the timer local to the hint. Expiring it must not rebuild the
// controls while a spectator is pressing a command in the More menu.
private struct FreeBoardMovementHint: View {
    @Environment(FreeBoardSpace.self) private var space
    @AppStorage(BoardDisplay.key + ".movementHintSeen") private var seen = false
    @State private var visible = false

    var body: some View {
        if visible || !seen {
            Label {
                Text("捏住棋盘边缘移动，双手可旋转和缩放。", tableName: "Yashi")
            } icon: { Image(systemName: "chevron.down") }
            .font(.callout).dynamicTypeSize(...DynamicTypeSize.xxLarge)
            .padding(.horizontal, 20).padding(.vertical, 12)
            .glassBackgroundEffect(in: Capsule())
            .offset(y: 142)
            .allowsHitTesting(false)
            .accessibilityIdentifier("free-movement-hint")
            .onAppear {
                visible = true
                seen = true
            }
            .onDisappear { visible = false }
            .onChange(of: space.alignment) { visible = false }
            .task {
                do { try await Task.sleep(for: .seconds(9)) } catch { return }
                visible = false
            }
        }
    }
}

struct FreeBoardHost<Controls: View, WindowBoard: View, Resume: View>: View {
    let board: FreeBoardFrame
    @Binding var display: BoardPresentation
    @ViewBuilder var controls: (@escaping () -> Void) -> Controls
    @ViewBuilder var windowBoard: (@escaping () -> Void) -> WindowBoard
    @ViewBuilder var resume: (@escaping () -> Void, @escaping () -> Void) -> Resume
    @Environment(FreeBoardSpace.self) private var space
    @Environment(\.openImmersiveSpace) private var open
    @Environment(\.dismissImmersiveSpace) private var dismiss
    @Environment(\.locale) private var locale
    @Environment(\.yashiCovered) private var covered
    @Environment(\.scenePhase) private var phase
    @AppStorage(BoardMoveMode.key) private var mode = BoardMoveMode.instant
    @State private var id = UUID()
    @State private var pose: FreeBoardPose?
    @State private var detailsExpanded = true
    #if DEBUG && targetEnvironment(simulator)
    @State private var simulateDenial = BoardAccess.isolatedHostFixture &&
        ProcessInfo.processInfo.arguments.contains("--deny-first-space")
    #endif
    @State private var controlsOrigin = Entity()
    @State private var fromWindow = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var inputs: BoardInputs {
        BoardInputs(content: board.inputs, covered: covered || phase != .active, locale: locale, mode: mode)
    }

    // A replacement table can appear while its predecessor is closing. Wait
    // for that transition without cancelling our own in-flight open. A real
    // denial or Crown dismissal still requires an explicit retry.
    private var shouldPresent: Bool {
        display == .free && (space.owner == id || (!space.busy && space.owner == nil))
    }

    private func showWindow() {
        if space.owner == id {
            space.requestWindow(id)
        } else {
            // A denied or interrupted space has no live board to animate.
            display = .window
        }
    }

    private func showFreeBoard() {
        guard space.owner == nil else { return }
        // A late disappearance of the previous space must not close a new one.
        controlsOrigin = Entity()
        id = UUID()
        fromWindow = display == .window && !reduceMotion
        display = .free
    }

    var body: some View {
        Group {
            if display == .window && space.windowRequest != id {
                windowBoard(showFreeBoard)
            } else if space.windowRequest == id || (display == .free && (space.owner == id || space.owner == nil)) {
                controls(showWindow)
                    .disabled(space.returning)
                    .background {
                        // An empty reference entity provides the live window
                        // centre in metres, without a new input surface.
                        RealityView { content in content.add(controlsOrigin) }
                            .frame(width: 1, height: 1)
                            .allowsHitTesting(false).accessibilityHidden(true)
                    }
                    .overlay {
                        if space.owner == id, space.opened, space.positioned,
                           !space.locked, !inputs.covered, !board.inputs.hasSelection, space.detailsVisible, !space.returning {
                            FreeBoardMovementHint()
                        }
                    }
                    #if DEBUG && targetEnvironment(simulator)
                    .overlay(alignment: .top) {
                        // The simulator cannot press the physical Crown. Keep this
                        // fixture clear of the board even in an angled capture.
                        if BoardAccess.isolatedHostFixture, space.opened,
                           ProcessInfo.processInfo.arguments.contains("--test-dismiss-space") {
                            Button("Dismiss test space") { Task { await dismiss() } }
                                .accessibilityIdentifier("free-test-dismiss")
                                .disabled(!space.positioned)
                        }
                    }
                    #endif
                    .environment(\.freeBoardOwner, id)
            } else {
                // Dismissing the space leaves the window in charge of the
                // same match. Only a deliberate action re-enters immersion.
                resume(showFreeBoard, showWindow)
            }
        }
        .task(id: space.windowRequest) {
            guard space.windowRequest == id, display == .window,
                  await space.prepareReturn(id, animated: !reduceMotion),
                  !Task.isCancelled else { return }
            space.leave(id) { await dismiss() }
        }
        .task(id: shouldPresent) {
            guard shouldPresent, !Task.isCancelled else { return }
            #if DEBUG && targetEnvironment(simulator)
            if simulateDenial { simulateDenial = false; display = .suspended; return }
            #endif
            await space.present(id, board: board, locale: locale, covered: inputs.covered,
                                controlsOrigin: controlsOrigin, presentation: $display, pose: $pose,
                                detailsChoice: $detailsExpanded, fromWindow: fromWindow) {
                if case .opened = await open(id: FreeBoardSpace.id, value: id) { return true }
                return false
            } dismiss: { await dismiss() }
        }
        .onChange(of: inputs) {
            space.update(id, board: board, locale: locale, covered: inputs.covered)
        }
        .onDisappear { space.leave(id) { await dismiss() } }
    }
}

struct FreeBoardPlacementButtons: View {
    var shortcuts = false
    @Environment(FreeBoardSpace.self) private var space

    var body: some View {
        Button { space.resetPosition() } label: {
            Label { Text("重置位置", tableName: "Yashi") } icon: { Image(systemName: "scope") }
        }
        .accessibilityIdentifier(shortcuts ? "info-reset" : "free-reset")
        Button { space.locked.toggle() } label: {
            Label {
                if space.locked { Text("解锁棋盘", tableName: "Yashi") }
                else { Text("锁定棋盘", tableName: "Yashi") }
            } icon: { Image(systemName: space.locked ? "lock.open" : "lock") }
        }
        .accessibilityIdentifier(shortcuts ? "info-lock" : "free-lock")
    }
}

struct FreeBoardCommands: View {
    @AppStorage(BoardPlacement.key) private var automaticAlignment = true
    @Environment(FreeBoardSpace.self) private var space
    @Environment(\.freeBoardOwner) private var id

    var body: some View {
        if let id, space.owner == id {
            Button { space.alignment = .init(direction: .horizontal) } label: {
                Label { Text("水平放置", tableName: "Yashi") } icon: { Image(systemName: "rectangle") }
            }
            .accessibilityIdentifier("free-horizontal")
            .disabled(!space.canAlign)
            Button { space.alignment = .init(direction: .vertical) } label: {
                Label { Text("竖直放置", tableName: "Yashi") } icon: { Image(systemName: "rectangle.portrait") }
            }
            .accessibilityIdentifier("free-vertical")
            .disabled(!space.canAlign)
            FreeBoardPlacementButtons()
            Toggle(isOn: $automaticAlignment) {
                Label { Text("智能对齐", tableName: "Yashi") } icon: { Image(systemName: "level") }
            }
            .accessibilityIdentifier("free-alignment")
        }
    }
}
