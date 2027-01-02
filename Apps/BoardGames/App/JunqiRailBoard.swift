#if os(visionOS)
import BoardKit
#endif
import JunqiCore
import PlayTogetherUI
import SwiftUI
import UIKit

struct JunqiRailBoard: View {
    let position: JunqiDisplay
    let flipped: Bool
    var queuedPoint: Int? = nil
    var holdToFlip = false
    var drop: ((Int, Int) -> Void)? = nil
    let tap: (Int) -> Void
    @Namespace private var boardSpace
    #if os(visionOS)
    @Environment(\.freeBoardOverlay) private var freeBoardOverlay
    @Environment(\.boardDragPlane) private var dragPlane
    #endif
    @State private var press: JunqiPress?
    @State private var ready = false
    @GestureState private var drag: JunqiDrag? = nil
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let board = position.board
        let rotation = board.displayRotation(viewer: position.viewer, flipped: flipped)
        GeometryReader { proxy in
            let grid = JunqiGrid(board: board, size: proxy.size, rotation: rotation)
            let target = drag.flatMap { grid.hitTest($0.location) }
            ZStack {
                JunqiSurface(grid: grid).accessibilityHidden(true)
                    #if os(visionOS)
                        .opacity(freeBoardOverlay ? 0 : 1)
                    #endif
                #if os(visionOS)
                let stampBacks = !freeBoardOverlay && board.columns == 5 && YashiBackInk.material != nil
                let held = press.flatMap { holdToFlip && position.canReveal($0.target) ? $0.target : nil }
                YashiRelief(pieces: YashiPositions.junqi(position, grid: grid, stampBacks: stampBacks,
                                                         held: held, queued: queuedPoint),
                            outline: board.columns == 5 ? nil : .cross)
                #endif
                ForEach(board.points, id: \.self) { point in
                    let cell = JunqiCell(point: point, state: position, drag: drag, target: target,
                                         queued: point == queuedPoint)
                    let lifting = holdToFlip && press?.target == point && position.canReveal(point)
                    cell.art(grid: grid, lifting: lifting, reduceMotion: reduceMotion)
                        .opacity(drag?.origin == point ? 0.35 : 1)
                        .allowsHitTesting(false)
                        .accessibilityHidden(true)
                        .animation(reduceMotion ? nil : .easeOut(duration: 0.12), value: position.pick)
                        .position(grid.center(point))
                        #if os(visionOS)
                        .environment(\.yashiInscriptionOnly, !lifting && queuedPoint != point)
                        .environment(\.yashiPrintedBack, stampBacks)
                        .offset(z: freeBoardOverlay && cell.piece == nil ? 0 : grid.height * 0.21)
                        #endif
                    if cell.visible {
                        button(for: cell, grid: grid)
                            #if os(visionOS)
                            .offset(z: freeBoardOverlay && cell.piece != nil ? grid.height * YashiPiece.tileHitHeight : 0)
                            #endif
                            .id(grid.rotation).id(grid.width).id(grid.height)
                    }
                }
                #if !os(visionOS)
                if let drag, position.canDrag(drag.origin), let piece = position.pieces[drag.origin] {
                    JunqiTile(piece: piece, grid: grid)
                        .position(x: drag.location.x, y: drag.location.y - grid.height)
                        .allowsHitTesting(false).accessibilityHidden(true)
                }
                #endif
            }
            .onChange(of: proxy.size) { press = nil }
            .onChange(of: position.canFlip) { press = nil }
            .onChange(of: holdToFlip) { press = nil }
            .onChange(of: flipped) { press = nil }
            .onChange(of: position.viewer) { press = nil }
            .task(id: press?.deadline) {
                ready = false
                guard let point = press?.target else { return }
                do { try await Task.sleep(for: .seconds(JunqiPress.duration)) } catch { return }
                if !Task.isCancelled && self.press?.target == point && position.canReveal(point) { ready = true }
            }
            .sensoryFeedback(.impact(weight: .light), trigger: ready) { _, next in next }
            .coordinateSpace(name: boardSpace)
        }
        .aspectRatio(board.columns == 5 ? 0.76 : 1, contentMode: .fit)
        .environment(\.layoutDirection, .leftToRight)
    }

    @ViewBuilder private func button(for cell: JunqiCell, grid: JunqiGrid) -> some View {
        let point = cell.point
        let button = Button {
            guard drag == nil else { return }
            tap(point)
        } label: {
            Color.clear.frame(width: grid.width, height: grid.height).contentShape(Rectangle())
        }
        #if os(visionOS)
        .buttonStyle(YashiPointStyle(destination: !cell.legal || cell.selected ? .none
                                    : position.deploying ? .exchange : cell.piece == nil ? .move : .capture))
        #else
        .buttonStyle(.plain)
        #endif
        .disabled(!cell.enabled)
        .accessibilityIdentifier("jq-point-\(point)")
        .accessibilityLabel(grid.board.coordinate(at: point, rotation: grid.rotation).label)
        .accessibilityValue(cell.value)
        .accessibilityHint(!holdToFlip && position.canReveal(point) ? Text("轻点两下选择棋子") : cell.hint)
        .accessibilityAddTraits(cell.selected || cell.queued ? .isSelected : [])
        if holdToFlip && position.canReveal(point) {
            // Provide a real activation action for assistive input without a
            // simultaneous tap recognizer that could bypass the hold.
            RevealTarget(point: point, press: $press) {
                if position.canReveal(point) { tap(point) }
            }
                .frame(width: grid.width, height: grid.height)
                .accessibilityRepresentation { button }
                .position(grid.center(point))
        } else if position.canDrag(point), let drop {
            button.highPriorityGesture(dragPiece(point, grid: grid, drop: drop))
                .position(grid.center(point))
        } else {
            button.position(grid.center(point))
        }
    }

    private func dragPiece(_ origin: Int, grid: JunqiGrid, drop: @escaping (Int, Int) -> Void) -> some Gesture {
        DragGesture(minimumDistance: 6, coordinateSpace: .named(boardSpace))
            #if os(visionOS)
            .map { [dragPlane] in dragPlane.sample($0) }
            #endif
            .updating($drag) { value, state, _ in
                if state == nil {
                    state = JunqiDrag(origin: origin, targets: position.destinations(from: origin),
                                      location: value.location)
                }
                state?.location = value.location
            }
            .onEnded { value in
                guard let target = grid.hitTest(value.location) else { return }
                drop(origin, target)
            }
    }
}

/// A fixed hit area tracks one touch independently of the animated back.
/// Use the event timestamps so a slow redraw cannot lengthen a short tap.
#if os(visionOS)
private struct RevealTarget: View {
    let point: Int
    @Binding var press: JunqiPress?
    let reveal: () -> Void
    @Environment(\.freeBoardOverlay) private var freeBoardOverlay
    @Environment(\.boardDragPlane) private var plane
    @GestureState private var tracking = false
    @State private var started = false

    var body: some View {
        // UIKit may deliver the correct tile but a touch coordinate outside
        // its rotated bounds. Track the hold in the tile's own SwiftUI plane.
        GeometryReader { proxy in
            let bounds = CGRect(origin: .zero, size: proxy.size)
            // A fully clear RealityView attachment can miss a stationary pinch.
            Color.white.opacity(freeBoardOverlay ? 0.015 : 0)
                .contentShape(Rectangle())
                .gesture(
                    // A stationary drag keeps its first sample timestamp at
                    // release. Let the system time the hold independently.
                    LongPressGesture(minimumDuration: JunqiPress.duration, maximumDistance: .infinity)
                        .simultaneously(with: DragGesture(minimumDistance: 0))
                        .updating($tracking) { _, state, _ in state = true }
                        .onChanged { gesture in
                            guard let value = gesture.second else { return }
                            if !started {
                                started = true
                                guard press == nil else { return }
                                press = JunqiPress(point: point, start: value.time.timeIntervalSinceReferenceDate)
                            }
                            if !withinTile(value, bounds: bounds) { clearPress() }
                        }
                        .onEnded { gesture in
                            defer {
                                started = false
                                clearPress()
                            }
                            guard gesture.first == true, let value = gesture.second,
                                  press?.target == point, withinTile(value, bounds: bounds) else { return }
                            reveal()
                        }
                )
        }
        .onChange(of: tracking) {
            if !tracking && started {
                started = false
                clearPress()
            }
        }
    }

    private func withinTile(_ value: DragGesture.Value, bounds: CGRect) -> Bool {
        // The targeted entity already identifies the tile. In a freestanding
        // attachment a redirected pinch can start outside its projected bounds.
        guard freeBoardOverlay else { return bounds.contains(plane.sample(value).location) }
        let origin = bounds.contains(value.startLocation) ? value.startLocation : CGPoint(x: bounds.midX, y: bounds.midY)
        return bounds.contains(CGPoint(x: origin.x + value.translation.width, y: origin.y + value.translation.height))
    }

    private func clearPress() {
        if press?.target == point { press = nil }
    }
}
#else
private struct RevealTarget: UIViewRepresentable {
    let point: Int
    @Binding var press: JunqiPress?
    let reveal: () -> Void

    func makeUIView(context: Context) -> Target {
        let target = Target()
        target.isExclusiveTouch = true
        return target
    }

    func updateUIView(_ target: Target, context: Context) {
        target.start = { press = JunqiPress(point: point, start: $0) }
        target.cancel = { if press?.target == point { press = nil } }
        target.finish = { time in
            guard let current = press, current.target == point else { return }
            press = nil
            if current.canReveal(at: time, point: point) { reveal() }
        }
    }

    final class Target: UIControl {
        var start: ((TimeInterval) -> Void)?
        var cancel: (() -> Void)?
        var finish: ((TimeInterval) -> Void)?

        override func beginTracking(_ touch: UITouch, with event: UIEvent?) -> Bool {
            start?(touch.timestamp)
            return true
        }

        override func continueTracking(_ touch: UITouch, with event: UIEvent?) -> Bool {
            guard bounds.contains(touch.location(in: self)) else {
                cancel?()
                return false
            }
            return true
        }

        override func endTracking(_ touch: UITouch?, with event: UIEvent?) {
            guard let touch, bounds.contains(touch.location(in: self)) else { cancel?(); return }
            finish?(touch.timestamp)
        }

        override func cancelTracking(with event: UIEvent?) { cancel?() }
    }
}
#endif

struct JunqiPress {
    static let duration: TimeInterval = 0.35
    let target: Int
    let deadline: TimeInterval

    init(point: Int, start: TimeInterval) {
        target = point
        deadline = start + Self.duration
    }

    func canReveal(at time: TimeInterval, point: Int) -> Bool {
        target == point && time >= deadline
    }
}

private struct JunqiDrag {
    let origin: Int
    let targets: Set<Int>
    var location: CGPoint
}

private struct JunqiCell {
    let point: Int
    let state: JunqiDisplay
    let drag: JunqiDrag?
    let target: Int?
    let queued: Bool

    var piece: JunqiPiece? { state.pieces.indices.contains(point) ? state.pieces[point] : nil }
    var selected: Bool { (drag?.origin ?? state.pick.origin) == point }
    var preview: Bool { target == point && legal }
    var legal: Bool { (drag?.targets ?? state.targets).contains(point) }
    var enabled: Bool { state.enabled(point) }
    var visible: Bool { piece != nil || legal || previous || queued }
    var previous: Bool {
        switch state.event {
        case .moved(let from, let to, _): point == from || point == to
        case .flipped(let target): point == target
        default: false
        }
    }

    var value: Text {
        var parts: [String] = []
        if state.board.camps.contains(point) { parts.append(GameLanguage.text("行营")) }
        if state.board.headquarters.contains(point) { parts.append(GameLanguage.text("大本营")) }
        if let piece {
            if let owner = piece.owner { parts.append(GameLanguage.text("棋手 \(owner + 1)")) }
            parts.append(piece.rank?.name ?? GameLanguage.text("暗子"))
        } else {
            parts.append(GameLanguage.text("空位"))
        }
        if legal && state.deploying { parts.append(GameLanguage.text("可交换")) }
        var value = Text(verbatim: parts.joined(separator: " "))
        if previous { value = Text("\(value)，最后一手") }
        if legal && !state.deploying { value = piece == nil ? Text("\(value)，可走") : Text("\(value)，可吃") }
        if queued { value = Text("\(value)，已预选") }
        return value
    }

    var hint: Text {
        guard enabled else { return Text(verbatim: "") }
        if selected { return Text("轻点两下取消选择") }
        if legal && state.deploying { return Text("轻点两下交换位置") }
        if legal { return piece == nil ? Text("轻点两下走棋") : Text("轻点两下吃子") }
        if piece?.owner == nil { return Text("轻点两下翻棋") }
        return Text("轻点两下选择棋子")
    }

    func art(grid: JunqiGrid, lifting: Bool, reduceMotion: Bool) -> some View {
        let height = grid.height
        let jade = Color(red: 0.01, green: 0.31, blue: 0.24)
        let rim = RoundedRectangle(cornerRadius: height * 0.17)
        return ZStack {
            if let piece {
                if case .flipped(let target) = state.event, target == point, piece.rank != nil {
                    // Even on a guest with network latency, only an accepted flip
                    // supplies the face. Releasing a press cannot create one.
                    JunqiTile(piece: piece, grid: grid)
                        .transition(reduceMotion ? .identity : .asymmetric(
                            insertion: .modifier(active: TileTilt(angle: -86), identity: TileTilt(angle: 0)),
                            removal: .identity))
                } else {
                    JunqiTile(piece: piece, grid: grid)
                        .modifier(TileTilt(angle: !reduceMotion && lifting ? 82 : 0))
                        .offset(y: reduceMotion ? 0 : lifting ? -height * 0.22 : queued ? -height * 0.09 : 0)
                        .shadow(color: .black.opacity(lifting || queued ? 0.35 : 0), radius: 3, y: 3)
                        .opacity(reduceMotion && lifting ? 0.6 : 1)
                        .animation(reduceMotion ? nil : .easeOut(duration: lifting ? JunqiPress.duration : 0.16), value: lifting)
                        .animation(reduceMotion ? nil : .easeOut(duration: 0.12), value: queued)
                        .transition(.identity)
                }
            }
            if selected || preview {
                rim.strokeBorder(.white, lineWidth: height * 0.12)
                rim.strokeBorder(jade, lineWidth: height * 0.075)
            }
            if queued {
                // Show only where the pending action will land. Its result is still private.
                rim.strokeBorder(.white, lineWidth: height * 0.14)
                rim.strokeBorder(.indigo, lineWidth: height * 0.09)
                Image(systemName: "checkmark.circle.fill")
                    .symbolRenderingMode(.palette).foregroundStyle(.white, .indigo)
                    .font(.system(size: height * 0.49)).background(.white, in: Circle())
                    .offset(x: grid.width * 0.34, y: -height * 0.27)
            } else if preview {
                Image(systemName: "checkmark.circle.fill")
                    .symbolRenderingMode(.palette).foregroundStyle(.white, jade)
                    .font(.system(size: height * 0.48)).background(.white, in: Circle())
            } else if legal && !selected {
                Circle().fill(jade).overlay { Circle().stroke(.white, lineWidth: height * 0.05) }
                    .frame(width: height * 0.34, height: height * 0.34)
                    .offset(x: piece == nil ? 0 : grid.width * 0.33, y: piece == nil ? 0 : height * 0.26)
            } else if previous && !selected {
                Rectangle().fill(Color.indigo).overlay { Rectangle().stroke(.white, lineWidth: height * 0.035) }
                    .frame(width: height * 0.23, height: height * 0.23)
                    .rotationEffect(.degrees(45))
                    .offset(x: piece == nil ? 0 : grid.width * 0.34, y: piece == nil ? 0 : height * 0.27)
            }
        }
        .frame(width: grid.width, height: height)
        .animation(reduceMotion ? nil : .easeOut(duration: 0.18), value: piece?.owner == nil)
    }
}

private struct TileTilt: ViewModifier {
    let angle: Double

    func body(content: Content) -> some View {
        #if os(visionOS)
        content.rotation3DEffect(.degrees(angle), axis: (x: 0, y: 1, z: 0))
        #else
        content.rotation3DEffect(.degrees(angle), axis: (x: 0, y: 1, z: 0), perspective: 0.45)
        #endif
    }
}

private extension JunqiRank {
    var name: String {
        switch self {
        case .flag: GameLanguage.text("军旗")
        case .mine: GameLanguage.text("地雷")
        case .bomb: GameLanguage.text("炸弹")
        case .engineer: GameLanguage.text("工兵")
        case .platoon: GameLanguage.text("排长")
        case .company: GameLanguage.text("连长")
        case .battalion: GameLanguage.text("营长")
        case .regiment: GameLanguage.text("团长")
        case .brigade: GameLanguage.text("旅长")
        case .division: GameLanguage.text("师长")
        case .army: GameLanguage.text("军长")
        case .commander: GameLanguage.text("司令")
        }
    }

    // Large two-character inscriptions on the standard board and one-character
    // abbreviations on the four-seat cross. VoiceOver always gets the full name.
    var inscription: String {
        switch self {
        case .flag: "军旗"
        case .mine: "地雷"
        case .bomb: "炸弹"
        case .engineer: "工兵"
        case .platoon: "排长"
        case .company: "连长"
        case .battalion: "营长"
        case .regiment: "团长"
        case .brigade: "旅长"
        case .division: "师长"
        case .army: "军长"
        case .commander: "司令"
        }
    }

    func abbreviated(_ text: String) -> String {
        switch self {
        case .flag, .mine: String(text.suffix(1))
        default: String(text.prefix(1))
        }
    }
}

extension JunqiRank {
    private static let traditional = Bundle.main.url(forResource: "zh-Hant", withExtension: "lproj")
        .flatMap { Bundle(url: $0) }

    func tileInscription(compact: Bool, locale: Locale) -> String {
        // Use only Chinese glyphs on the piece. VoiceOver gets the full
        // localized name separately, including in English and Spanish.
        let text = locale.language.isEquivalent(to: GameLanguage.traditional.locale.language)
            ? Self.traditional?.localizedString(forKey: inscription, value: nil, table: nil) ?? inscription
            : inscription
        return compact ? abbreviated(text) : text
    }
}

#if os(visionOS)
/// The window stamp and its loading placeholder use the live tile artwork.
/// No viewer, game or rank is ever supplied to the cached print.
struct JunqiBackArtwork: View {
    var inkOnly = false
    static let grid = JunqiGrid(board: JunqiBoard(variant: .flip), size: CGSize(width: 760, height: 1000), rotation: 0)
    var body: some View {
        JunqiTile(piece: JunqiPiece(owner: nil, rank: nil), grid: Self.grid)
            .frame(width: Self.grid.width, height: Self.grid.height)
            .environment(\.yashiPrintedBack, false)
            .environment(\.yashiInscriptionOnly, inkOnly)
    }
}
#endif

private struct JunqiTile: View {
    #if os(visionOS)
    @Environment(\.yashiInscriptionOnly) private var inscriptionOnly
    @Environment(\.yashiPrintedBack) private var printedBack
    private var stationaryPrint: Bool { printedBack && inscriptionOnly && piece.owner == nil }
    #endif
    @Environment(\.locale) private var locale
    let piece: JunqiPiece
    let grid: JunqiGrid

    var body: some View {
        let unit = grid.height
        let rim = RoundedRectangle(cornerRadius: unit * 0.13)
        let gold = Color(red: 1, green: 0.89, blue: 0.58)
        let compact = grid.board.columns > 5
        Image(piece.owner.map { "AtelierBlock\($0)" } ?? "AtelierConcealed")
            .resizable().interpolation(.high)
            #if os(visionOS)
            .opacity(inscriptionOnly ? 0 : 1)
            #endif
            .overlay { rim.strokeBorder(.black.opacity(0.44), lineWidth: unit * 0.034) }
            .overlay { rim.inset(by: unit * 0.06).stroke(gold.opacity(0.64), lineWidth: unit * 0.022) }
            .overlay {
                if let rank = piece.rank {
                    let text = rank.tileInscription(compact: compact, locale: locale)
                    Text(verbatim: text)
                        .font(.system(size: unit * (compact ? 0.54 : 0.55), weight: .bold, design: .serif))
                        .foregroundStyle(.white)
                        .shadow(color: .black.opacity(0.42), radius: unit * 0.025, y: unit * 0.018)
                        .offset(x: unit * 0.06)
                } else if piece.owner == nil {
                    Image(systemName: "star.fill").font(.system(size: unit * 0.40)).foregroundStyle(gold)
                } else {
                    Image(systemName: "questionmark").font(.system(size: unit * 0.45, weight: .bold))
                        .foregroundStyle(.white)
                }
            }
            .overlay(alignment: .topLeading) {
                if piece.owner != nil {
                    Image(systemName: teamSymbol).font(.system(size: unit * 0.25))
                        .foregroundStyle(gold).padding(unit * 0.04)
                }
            }
            .frame(width: grid.width * 0.88, height: unit * 0.80)
            .shadow(color: .black.opacity(0.42), radius: unit * 0.055, y: unit * 0.06)
            #if os(visionOS)
            // Transfer the print immediately. Only the enclosing tilt and offset animate.
            .opacity(stationaryPrint ? 0 : 1)
            .animation(nil, value: stationaryPrint)
            #endif
    }

    private var teamSymbol: String {
        switch piece.owner {
        case 0: "diamond.fill"
        case 2: "triangle.fill"
        case 3: "heart.fill"
        default: "star.fill"
        }
    }
}

struct JunqiCoverBoard: View {
    private static let board = JunqiBoard(variant: .open)
    private static let ranks: [JunqiRank] = [
        .engineer, .flag, .mine, .platoon, .mine,
        .mine, .company, .army, .bomb, .division,
        .regiment, .engineer, .battalion,
        .brigade, .bomb, .commander, .division,
        .platoon, .company, .brigade,
        .engineer, .battalion, .platoon, .regiment, .company
    ]

    var body: some View {
        GeometryReader { proxy in
            let grid = JunqiGrid(board: Self.board, size: proxy.size, rotation: 0)
            ZStack {
                JunqiSurface(grid: grid)
                ForEach(0..<2, id: \.self) { seat in
                    let home = Self.board.home(for: seat)
                    ForEach(home.indices, id: \.self) { index in
                        JunqiTile(piece: JunqiPiece(owner: seat, rank: Self.ranks[index]), grid: grid)
                            .position(grid.center(home[index]))
                    }
                }
            }
        }
        .aspectRatio(0.76, contentMode: .fit)
        .accessibilityHidden(true)
        .allowsHitTesting(false)
    }
}
