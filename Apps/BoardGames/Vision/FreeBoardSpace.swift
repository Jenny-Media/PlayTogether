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
    // The aligned tabletop can cover the window until its opaque content
    // is ready. Never overlap misregistered or reduced-motion boards.
    private(set) var aligned = false
    var suppressTabletop: Bool { returning && windowVisible && !aligned }

    // The SwiftUI ink and the RealityView pieces are separate compositor
    // layers. Keep the outgoing surface mounted while the board moves.
    func keepsWindowMounted(_ id: UUID) -> Bool {
        owner == id && (returning || enteringFromWindow || windowRequest == id)
    }

    // Only the rig with a measured, rendered board can release the source.
    func lifted(_ id: UUID, request: Int) {
        guard owner == id, request == reset, !returning else { return }
        aligned = true
        windowVisible = false
    }

    // A remote rematch can replace this table during the animation. Commit
    // the room choice on tap. Only the outgoing owner keeps rendering in 3D.
    func requestWindow(_ id: UUID) {
        guard owner == id, opened, !busy, !returning, windowRequest == nil else { return }
        mountedWindow = nil
        windowRequest = id
        presentation?.wrappedValue = .window
    }

    func mountedDestination(_ id: UUID) {
        if owner == id, windowRequest == id { mountedWindow = id }
    }

    func prepareReturn(_ id: UUID, animated: Bool) async -> Bool {
        guard owner == id, !busy, !returning else { return false }
        returning = true
        aligned = false
        var destination: Transform?
        if animated, positioned, let rig {
            // Mount the hidden destination, including its model layer and
            // input targets, before spending any of the animation budget.
            let deadline = ContinuousClock.now + .milliseconds(200)
            while owner == id, !Task.isCancelled, mountedWindow != id, ContinuousClock.now < deadline {
                try? await Task.sleep(for: .milliseconds(10))
            }
            await rig.waitForFrames(3)
            destination = await rig.fly(toWindow: true) {
                guard self.owner == id, self.returning, !self.covered, self.opened else { return nil }
                return self.windowPose
            }
            if owner == id, let destination {
                let live = windowPose
                aligned = Self.registered(destination, with: live) && rig.aligned(with: live)
            }
        }
        // Give the destination time to draw even on a no-motion handoff.
        if owner == id, returning, !Task.isCancelled {
            windowVisible = true
            if aligned, let destination, let rig {
                let stable = await staysRegistered(destination, rig: rig, for: Self.fade)
                if owner == id, !Task.isCancelled {
                    // The window has drawn. Retire the entire set together
                    // before RealityView dismantles its individual entities.
                    if !stable { aligned = false }
                    rig.carrier.isEnabled = false
                    await rig.waitForFrames(3)
                }
            } else {
                try? await Task.sleep(for: .seconds(Self.fade))
            }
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
        enteringFromWindow = false
        positioned = true
    }

    @ObservationIgnored private var mountedWindow: UUID?
    @ObservationIgnored private weak var rig: FreeBoardRig?
    @ObservationIgnored private var pose: Binding<FreeBoardPose?>?
    @ObservationIgnored private var detailsChoice: Binding<Bool>?
    var returningPose: FreeBoardPose? { pose?.wrappedValue }

    // Owned by the presenting window. Read at placement and mode switches.
    @ObservationIgnored private weak var windowOrigin: Entity?
    @ObservationIgnored private var presentation: Binding<BoardPresentation>?

    static let fade = 0.14

    // A remote result or reconnect can open the side panel during flight.
    // Compare the live window basis before allowing two boards to dissolve.
    static func registered(_ target: Transform, with live: Transform?) -> Bool {
        guard let live, target.scale.x > 0 else { return false }
        let tolerance = target.scale.x * 0.005
        for x: Float in [-0.5, 0.5] {
            for y: Float in [-0.65, 0.65] {
                let corner = SIMD4<Float>(x, y, 0, 1)
                guard distance(target.matrix * corner, live.matrix * corner) <= tolerance else { return false }
            }
        }
        return true
    }

    // Stop overlapping as soon as a panel, resize or tracking change
    // separates the two fields, including during the system reveal.
    func staysRegistered(_ target: Transform, rig: FreeBoardRig, for seconds: Double) async -> Bool {
        let deadline = ContinuousClock.now + .seconds(seconds)
        while !Task.isCancelled {
            let live = windowPose
            guard Self.registered(target, with: live), rig.aligned(with: live) else { return false }
            let now = ContinuousClock.now
            if now >= deadline { return true }
            try? await Task.sleep(until: min(deadline, now + .milliseconds(16)), clock: .continuous)
        }
        return false
    }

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
        aligned = false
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
        mountedWindow = nil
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
                    if visible || space.keepsWindowMounted(id) {
                        windowBoard(showFreeBoard)
                            // Fading the whole window can expose the unprinted slab or
                            // blend the flat pieces over the moving set for a frame.
                            // The rig animates the move. Swap the two opaque surfaces.
                            .onGeometryChange(for: CGSize.self) { $0.size } action: { size in
                                if size.width > 0, size.height > 0 { space.mountedDestination(id) }
                            }
                            .opacity(visible ? 1 : 0)
                            .animation(nil, value: visible)
                            .allowsHitTesting(window)
                            .accessibilityHidden(!window)
                            .transition(.identity)
                    }
                }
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
                  await space.prepareReturn(id, animated: !FreeBoardEntry.reducedMotion(reduceMotion)),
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
