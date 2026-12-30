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
    private var expanded = false
    var detailsVisible: Bool {
        get { expanded || board?.inputs.needsDetails == true }
        set { expanded = newValue }
    }
    private(set) var windowRequest: UUID?
    private(set) var enteringFromWindow = false
    private(set) var windowVisible = false
    private(set) var returning = false

    // Only the rig with a measured, rendered board can release the source.
    func lifted(_ id: UUID, request: Int) {
        guard owner == id, request == reset, !returning else { return }
        windowVisible = false
    }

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
           rig.returnToWindow(windowPose) {
            try? await Task.sleep(for: .seconds(FreeBoardRig.transferDuration - Self.fade))
        }
        // Give the destination time to draw even on a no-motion handoff.
        if owner == id, returning, !Task.isCancelled {
            windowVisible = true
            try? await Task.sleep(for: .seconds(Self.fade))
        }
        guard owner == id, returning else { return false }
        if Task.isCancelled {
            rig?.finishTransfer()
            windowVisible = false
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
        windowVisible = false
        positioned = true
    }

    @ObservationIgnored private weak var rig: FreeBoardRig?
    @ObservationIgnored private var pose: Binding<FreeBoardPose?>?
    @ObservationIgnored private var detailsChoice: Binding<Bool>?
    var returningPose: FreeBoardPose? { pose?.wrappedValue }

    // Owned by the presenting window. Read at placement and mode switches.
    @ObservationIgnored private weak var windowOrigin: Entity?
    @ObservationIgnored private var presentation: Binding<BoardPresentation>?

    static let fade = 0.14

    var windowPose: Transform? {
        guard let matrix = windowOrigin?.transformMatrix(relativeTo: .immersiveSpace) else { return nil }
        return Transform(matrix: matrix)
    }

    var windowCenter: SIMD3<Float>? { windowPose?.translation }

    func present(_ id: UUID, board: FreeBoardFrame, locale: Locale, covered: Bool,
                 windowOrigin: Entity? = nil, presentation: Binding<BoardPresentation>? = nil,
                 pose: Binding<FreeBoardPose?>? = nil, detailsChoice: Binding<Bool>? = nil,
                 fromWindow: Bool = false,
                 open: () async -> Bool, dismiss: () async -> Void) async {
        guard owner == nil, !busy else { return }
        owner = id
        self.detailsChoice = detailsChoice
        expanded = detailsChoice?.wrappedValue ?? false
        enteringFromWindow = fromWindow
        windowVisible = fromWindow
        self.windowOrigin = windowOrigin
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
        windowVisible = false
        windowRequest = nil
        windowOrigin = nil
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
    // A failed write or move can change the actions inside an already open
    // panel without advancing the board, revision or player.
    var saveFailed = false
    var moveFailed = false
    var recovery = YashiRecovery.none
    var awaitingMove = false
    var reviewing = false

    // A selected piece alone only needs board highlights. Expose actions
    // that are unavailable on the strip, including a host's discovery retry.
    var needsDetails: Bool {
        requiresPanel || saveFailed || moveFailed || recovery != .none || pending != nil || focus != .board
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
    var more = AnyView(EmptyView())
    var details = AnyView(EmptyView())
}

private struct BoardInputs: Equatable {
    let content: FreeBoardInputs
    let covered: Bool
    let locale: Locale
    let mode: BoardMoveMode
}

struct FreeBoardHost<WindowBoard: View, Resume: View>: View {
    let board: FreeBoardFrame
    @Binding var display: BoardPresentation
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
    @State private var detailsExpanded = false
    #if DEBUG && targetEnvironment(simulator)
    @State private var simulateDenial = BoardAccess.isolatedHostFixture &&
        ProcessInfo.processInfo.arguments.contains("--deny-first-space")
    #endif
    @State private var windowOrigin = Entity()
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

    // Used only after an interruption. Normal switches start on the strip.
    private func showWindow() { display = .window }

    private func showFreeBoard() {
        guard space.owner == nil else { return }
        // A late disappearance of the previous space must not close a new one.
        id = UUID()
        fromWindow = display == .window
        display = .free
    }

    var body: some View {
        let window = display == .window && space.windowRequest != id
        let immersive = space.windowRequest == id || (display == .free && (space.owner == id || space.owner == nil))
        let visible = window || (space.owner == id ? space.windowVisible : immersive && fromWindow)
        Group {
            if window || immersive {
                // The window owns the live match and its modal presentations.
                // Retain just an empty reference point when the board is away.
                ZStack {
                    Color.clear.allowsHitTesting(false)
                    if visible || (space.returning && space.owner == id) {
                        windowBoard(showFreeBoard)
                            .opacity(visible ? 1 : 0)
                            .allowsHitTesting(window)
                            .accessibilityHidden(!window)
                            .transition(.opacity)
                    }
                }
                .animation(reduceMotion ? nil : .easeInOut(duration: FreeBoardSpace.fade), value: visible)
                .background {
                    BoardWindowReference(origin: windowOrigin, inputs: board.inputs)
                }
                .persistentSystemOverlays(immersive && !inputs.covered ? .hidden : .automatic)
                #if DEBUG && targetEnvironment(simulator)
                .overlay(alignment: .top) {
                    if BoardAccess.isolatedHostFixture, space.owner == id, space.opened,
                       ProcessInfo.processInfo.arguments.contains("--test-dismiss-space") {
                        Button("Dismiss test space") { Task { await dismiss() } }
                            .accessibilityIdentifier("free-test-dismiss")
                            .disabled(!space.positioned)
                    }
                }
                #endif
            } else {
                // Only a deliberate action re-enters after a Crown dismissal.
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
                                windowOrigin: windowOrigin, presentation: $display, pose: $pose,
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
    @Environment(FreeBoardSpace.self) private var space

    var body: some View {
        Button { space.resetPosition() } label: {
            Label { Text("重置位置", tableName: "Yashi") } icon: { Image(systemName: "scope") }
        }
        .accessibilityIdentifier("free-reset")
        Button { space.locked.toggle() } label: {
            Label {
                if space.locked { Text("解锁棋盘", tableName: "Yashi") }
                else { Text("锁定棋盘", tableName: "Yashi") }
            } icon: { Image(systemName: space.locked ? "lock.open" : "lock") }
        }
        .accessibilityIdentifier("free-lock")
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
