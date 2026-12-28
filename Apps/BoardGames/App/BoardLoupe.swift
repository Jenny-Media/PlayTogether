import SwiftUI
#if !os(visionOS)
import UIKit

enum BoardLoupeMode: String, CaseIterable {
    case automatic, always, off

    // Reuse the isolated move-controls namespace in UI tests. A new selection
    // takes precedence over the legacy Boolean without overwriting that key.
    static let key = BoardMoveMode.key + ".loupe"
    static let initial: Self = {
        #if DEBUG
        if ProcessInfo.processInfo.arguments.contains("--isolated-practice") { return .automatic }
        #endif
        return legacyChoice(in: .standard)
    }()

    static func legacyChoice(in defaults: UserDefaults) -> Self {
        guard let saved = defaults.object(forKey: "board.loupe") as? Bool else { return .automatic }
        return saved ? .always : .off
    }

    static let available = !ProcessInfo.processInfo.isiOSAppOnMac && !ProcessInfo.processInfo.isMacCatalystApp

    func allowsMagnification(cell: CGSize, input: UITouch.TouchType?, available: Bool = Self.available) -> Bool {
        let spacing = min(cell.width, cell.height)
        guard available, input == .direct, spacing > 0 else { return false }
        switch self {
        case .automatic: return spacing < 40
        case .always: return true
        case .off: return false
        }
    }

    var label: LocalizedStringKey {
        switch self {
        case .automatic: "自动"
        case .always: "始终开启"
        case .off: "不放大"
        }
    }
}

struct BoardLoupePicker: View {
    @AppStorage(BoardLoupeMode.key) private var mode = BoardLoupeMode.initial

    var body: some View {
        Picker("落点放大镜", selection: $mode) {
            ForEach(BoardLoupeMode.allCases, id: \.self) { option in
                Text(option.label).tag(option)
            }
        }
        .pickerStyle(.menu)
        .accessibilityIdentifier("board-loupe")
        .accessibilityValue(Text(mode.label))
    }
}

/// SwiftUI's drag location doesn't identify the input device. Observe the
/// initial contact inside this board, then decline every touch so the
/// board's existing buttons and drags retain full control of the gesture.
struct BoardInputProbe: UIViewRepresentable {
    @Binding var input: UITouch.TouchType?

    func makeUIView(context: Context) -> Probe { Probe() }

    func updateUIView(_ view: Probe, context: Context) {
        view.onContact = { input = $0 }
    }

    final class Probe: UIView, UIGestureRecognizerDelegate {
        var onContact: ((UITouch.TouchType) -> Void)?
        private let observer = UITapGestureRecognizer()
        private weak var owner: UITouch?

        override func willMove(toWindow window: UIWindow?) {
            owner = nil
            observer.view?.removeGestureRecognizer(observer)
            super.willMove(toWindow: window)
            observer.delegate = self
            window?.addGestureRecognizer(observer)
        }

        func gestureRecognizer(_ gestureRecognizer: UIGestureRecognizer, shouldReceive touch: UITouch) -> Bool {
            guard bounds.contains(touch.location(in: self)) else { return false }
            // The observer declines every touch, so it gets no end callbacks.
            // UIKit keeps the original touch's phase current through lift or
            // cancellation, even when a drag leaves the board and comes back.
            if let owner, owner !== touch, owner.phase != .ended, owner.phase != .cancelled {
                return false
            }
            owner = touch
            onContact?(touch.type)
            return false
        }
    }
}
#endif

/// High-priority piece drags defer a button's pressed state until release.
/// Observe contact simultaneously. Only the existing button and drag gestures
/// can change the game. GestureState also clears on system cancellation.
extension View {
    @ViewBuilder func boardContact(at center: CGPoint, enabled: Bool, contact: GestureState<CGPoint?>) -> some View {
        #if os(visionOS)
        self
        #else
        if enabled {
            simultaneousGesture(
                LongPressGesture(minimumDuration: .infinity, maximumDistance: .infinity)
                    .updating(contact) { _, value, _ in value = center }
            )
        } else {
            self
        }
        #endif
    }
}

struct LoupeLayout {
    let frame: CGRect
    let offset: CGSize
    let marker: CGSize
    let scale: CGFloat = 2

    // Keep tracking between holes on irregular boards, but dismiss off the board.
    static func dragFocus(_ location: CGPoint?, snapped: CGPoint?, in board: CGSize) -> CGPoint? {
        guard let location, CGRect(origin: .zero, size: board).contains(location) else { return nil }
        return snapped ?? location
    }

    init(board: CGSize, focus: CGPoint, cell: CGSize) {
        // Show a wider neighborhood at the same zoom. Leave room on either
        // side of the middle row for the whole lens and the fingertip gap.
        let gap = min(board.height * 0.12, max(32, cell.height * 0.65 + 12))
        let width = min(board.width * 0.72, max(200, min(360, cell.width * 5.6)))
        let height = min(board.height * 0.40, board.height / 2 - gap,
                         max(156, min(272, cell.height * 4.5)))
        let x = min(max(0, focus.x - width / 2), board.width - width)
        let top = focus.y - gap - height
        let y = top >= 0 ? top : focus.y + gap
        frame = CGRect(x: x, y: y, width: width, height: height)
        marker = CGSize(width: cell.width * scale, height: cell.height * scale)
        offset = CGSize(width: (board.width / 2 - focus.x) * scale, height: (board.height / 2 - focus.y) * scale)
    }
}

enum BoardDrawingLayer { case normal, aiming, lens }

/// The lens draws the same local projection as the board, without buttons,
/// moving drag ghosts, screenshots, or any access to unrevealed game state.
struct BoardWithLoupe<Board: View>: View {
    let focus: CGPoint?
    let cell: CGSize
    let valid: Bool
    @ViewBuilder var draw: (BoardDrawingLayer) -> Board

    #if os(visionOS)
    // Keep the board's own landing marks, without a second copy above the hand.
    var body: some View { draw(.aiming) }
    #else
    @AppStorage(BoardLoupeMode.key) private var mode = BoardLoupeMode.initial
    @State private var input: UITouch.TouchType?
    @Environment(\.scenePhase) private var phase
    @State private var visible = false

    private var tracking: Bool {
        focus != nil && phase == .active && mode.allowsMagnification(cell: cell, input: input)
    }

    var body: some View {
        draw(visible && tracking ? .aiming : .normal)
            .background {
                if BoardLoupeMode.available && mode != .off {
                    BoardInputProbe(input: $input).allowsHitTesting(false)
                }
            }
            .overlay {
                if visible, tracking, let focus {
                    GeometryReader { proxy in
                        let layout = LoupeLayout(board: proxy.size, focus: focus, cell: cell)
                        lens(layout, board: proxy.size)
                            .position(x: layout.frame.midX, y: layout.frame.midY)
                    }
                    .transition(.identity)
                    .allowsHitTesting(false)
                    .accessibilityHidden(true)
                }
            }
            .task(id: tracking) {
                visible = false
                guard tracking else { return }
                do { try await Task.sleep(for: .milliseconds(120)) } catch { return }
                guard !Task.isCancelled else { return }
                visible = true
            }
    }

    private func lens(_ layout: LoupeLayout, board: CGSize) -> some View {
        let shape = RoundedRectangle(cornerRadius: 22, style: .continuous)
        return draw(.lens)
            .frame(width: board.width, height: board.height)
            .scaleEffect(layout.scale)
            .offset(layout.offset)
            .frame(width: layout.frame.width, height: layout.frame.height)
            .background(Color(red: 0.97, green: 0.90, blue: 0.76))
            .clipShape(shape)
            .overlay {
                let brackets = Image(systemName: "viewfinder").resizable()
                ZStack {
                    brackets.foregroundStyle(.white).shadow(color: .black.opacity(0.55), radius: 2)
                    brackets.foregroundStyle(valid ? Color.jade : .red).padding(2)
                    if !valid {
                        Image(systemName: "nosign").font(.title3.bold())
                            .foregroundStyle(.red).background(.white, in: Circle())
                    }
                }
                .frame(width: layout.marker.width, height: layout.marker.height)
            }
            .overlay { shape.strokeBorder(.white, lineWidth: 3) }
            .shadow(color: .black.opacity(0.25), radius: 6, y: 4)
    }
    #endif
}
