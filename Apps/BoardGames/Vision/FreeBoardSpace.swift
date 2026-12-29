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
    struct AlignmentRequest: Equatable {
        let id = UUID()
        let direction: BoardAlignment
    }
    var alignment: AlignmentRequest?
    var automaticAlignment: Bool {
        UserDefaults.standard.object(forKey: BoardPlacement.key) as? Bool ?? true
    }
    var reset = 0
    // Owned by the presenting window. Sample only when opening or resetting.
    @ObservationIgnored private weak var controlsOrigin: Entity?

    var controlsPosition: SIMD3<Float>? {
        guard let matrix = controlsOrigin?.transformMatrix(relativeTo: .immersiveSpace) else { return nil }
        let p = matrix.columns.3
        return SIMD3(p.x, p.y, p.z)
    }

    func present(_ id: UUID, board: FreeBoardFrame, locale: Locale, covered: Bool,
                 controlsOrigin: Entity? = nil, open: () async -> Bool, dismiss: () async -> Void) async {
        guard owner == nil, !busy else { return }
        owner = id
        self.controlsOrigin = controlsOrigin
        busy = true
        locked = false
        update(id, board: board, locale: locale, covered: covered)
        defer { busy = false }
        guard await open() else { didClose(id); return }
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

    func leave(_ id: UUID, dismiss: @escaping @MainActor () async -> Void) {
        guard owner == id else { return }
        let close = opened
        didClose(id)
        guard close else { return }
        busy = true
        Task {
            await dismiss()
            busy = false
        }
    }

    func didClose(_ id: UUID) {
        guard owner == id else { return }
        owner = nil
        controlsOrigin = nil
        alignment = nil
        board = nil
        opened = false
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

    var hasSelection: Bool {
        selection.origin != nil || chess.origin != nil || pick.origin != nil ||
        !route.path.isEmpty || pending != nil || focus != .board
    }
}

struct FreeBoardFrame {
    let inputs: FreeBoardInputs
    let surface: AnyView
}

private struct BoardInputs: Equatable {
    let content: FreeBoardInputs
    let covered: Bool
    let locale: Locale
    let mode: BoardMoveMode
}

struct FreeBoardHost<Controls: View, Fallback: View>: View {
    let board: FreeBoardFrame
    @ViewBuilder var controls: () -> Controls
    @ViewBuilder var fallback: () -> Fallback
    @Environment(FreeBoardSpace.self) private var space
    @Environment(\.openImmersiveSpace) private var open
    @Environment(\.dismissImmersiveSpace) private var dismiss
    @Environment(\.locale) private var locale
    @Environment(\.yashiCovered) private var covered
    @Environment(\.scenePhase) private var phase
    @AppStorage(BoardMoveMode.key) private var mode = BoardMoveMode.instant
    @State private var id = UUID()
    @State private var attempted = false
    @State private var hint = true
    @State private var controlsOrigin = Entity()

    private var inputs: BoardInputs {
        BoardInputs(content: board.inputs, covered: covered || phase != .active, locale: locale, mode: mode)
    }

    // A replacement table can appear while its predecessor is closing. Wait
    // for that transition without cancelling our own in-flight open. A real
    // denial or Crown dismissal still requires an explicit retry.
    private var shouldPresent: Bool {
        !attempted && (space.owner == id || (!space.busy && space.owner == nil))
    }

    var body: some View {
        Group {
            if space.owner == id || (!attempted && space.owner == nil) {
                controls()
                    .background {
                        // An empty reference entity provides the live window
                        // centre in metres, without a new input surface.
                        RealityView { content in content.add(controlsOrigin) }
                            .frame(width: 1, height: 1)
                            .allowsHitTesting(false).accessibilityHidden(true)
                    }
                    .overlay {
                        if hint, space.opened, !space.locked, !inputs.covered, !board.inputs.hasSelection {
                            Label {
                                Text("捏住棋盘边缘移动，双手可旋转和缩放。", tableName: "Yashi")
                            } icon: { Image(systemName: "chevron.down") }
                            .font(.callout).dynamicTypeSize(...DynamicTypeSize.xxLarge)
                            .padding(.horizontal, 20).padding(.vertical, 12)
                            .glassBackgroundEffect(in: Capsule())
                            .offset(y: 142)
                            .allowsHitTesting(false)
                            .task {
                                do { try await Task.sleep(for: .seconds(9)) } catch { return }
                                hint = false
                            }
                        }
                    }
                    .environment(\.freeBoardOwner, id)
            } else {
                // Another space may be open, or the wearer used the Crown.
                // Keep the same live game playable without reopening in a loop.
                fallback()
            }
        }
        .task(id: shouldPresent) {
            guard shouldPresent, !Task.isCancelled else { return }
            defer { attempted = true }
            #if DEBUG && targetEnvironment(simulator)
            if BoardAccess.isolatedHostFixture, ProcessInfo.processInfo.arguments.contains("--window-board") { return }
            #endif
            await space.present(id, board: board, locale: locale, covered: inputs.covered,
                                controlsOrigin: controlsOrigin) {
                if case .opened = await open(id: FreeBoardSpace.id, value: id) { return true }
                return false
            } dismiss: { await dismiss() }
        }
        .onChange(of: space.alignment) { hint = false }
        .onChange(of: inputs) {
            if board.inputs.hasSelection { hint = false }
            space.update(id, board: board, locale: locale, covered: inputs.covered)
        }
        .onDisappear { space.leave(id) { await dismiss() } }
        .environment(\.freeBoardAttempted, $attempted)
    }
}

extension EnvironmentValues {
    @Entry var freeBoardAttempted: Binding<Bool>?
}

struct FreeBoardCommands: View {
    @AppStorage(BoardPlacement.key) private var automaticAlignment = true
    @Environment(FreeBoardSpace.self) private var space
    @Environment(\.freeBoardOwner) private var id
    @Environment(\.freeBoardAttempted) private var attempted

    var body: some View {
        if let id, space.owner == id {
            Button { space.alignment = .init(direction: .horizontal) } label: {
                Label { Text("水平放置", tableName: "Yashi") } icon: { Image(systemName: "rectangle") }
            }
            .accessibilityIdentifier("free-horizontal")
            .disabled(space.locked || !space.opened)
            Button { space.alignment = .init(direction: .vertical) } label: {
                Label { Text("竖直放置", tableName: "Yashi") } icon: { Image(systemName: "rectangle.portrait") }
            }
            .accessibilityIdentifier("free-vertical")
            .disabled(space.locked || !space.opened)
            Button { space.reset += 1 } label: {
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
            Toggle(isOn: $automaticAlignment) {
                Label { Text("智能对齐", tableName: "Yashi") } icon: { Image(systemName: "level") }
            }
            .accessibilityIdentifier("free-alignment")
        } else if let attempted {
            Button { attempted.wrappedValue = false } label: {
                Label { Text("自由棋盘", tableName: "Yashi") } icon: { Image(systemName: "move.3d") }
            }
            .disabled(space.busy || space.owner != nil)
            .accessibilityIdentifier("free-retry")
        }
    }
}
