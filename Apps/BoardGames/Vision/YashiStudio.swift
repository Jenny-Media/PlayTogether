import BoardKit
import GoCore
import RealityKit
import StarCore
import SwiftUI

/// Keep exactly one live display. The rail and the commands observe the chosen
/// title immediately. Only the decorative hinge waits to exchange its pieces.
@MainActor final class YashiDisplay {
    let root = Entity()
    private(set) var current: YashiCase?
    private var locale: Locale?

    func show(_ title: BoardTitle, locale: Locale, animate: Bool) async {
        guard !Task.isCancelled else { return }
        if let current, current.game == title, self.locale == locale {
            current.setOpen(true, animated: animate)
            return
        }
        let prototype = await YashiCase.prototype(for: title)
        guard !Task.isCancelled else { return }
        let exchange = current != nil && animate
        if exchange {
            current?.setOpen(false, animated: true)
            do { try await Task.sleep(for: .milliseconds(155)) } catch { return }
        }
        guard !Task.isCancelled else { return }
        let next = YashiCase(title, locale: locale, prototype: prototype)
        current?.base.removeFromParent()
        current = next
        self.locale = locale
        if exchange { next.setOpen(false, animated: false) }
        root.addChild(next.base)
        if exchange { next.setOpen(true, animated: true) }
    }
}

// Use only the RealityKit hover highlight on the wood and lid.
private struct CaseButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View { configuration.label }
}

private struct YashiCaseStage: View {
    let title: BoardTitle
    let span: CGFloat
    // The desktop stays horizontal. Only the case is inclined to show the contents.
    private let caseAngle = 52.0
    private var foot: CGFloat { span * 0.295 * cos(caseAngle * .pi / 180) }
    let shifted: Bool
    let covered: Bool
    let open: () -> Void
    @Environment(\.physicalMetrics) private var metrics
    @Environment(\.locale) private var locale
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var display = YashiDisplay()

    // The case rests on its front edge. Two short rear feet meet the same
    // desk plane when the viewer moves to the side of the window.
    private func stand() -> Entity {
        let support = Entity()
        let angle = Float(caseAngle * .pi / 180)
        let height = (0.295 + Float(0.20)) * cos(angle)
        let material = YashiCraft.finish(UIColor(red: 0.28, green: 0.15, blue: 0.08, alpha: 1), roughness: 0.49)
        for x: Float in [-0.374, 0.374] {
            let foot = ModelEntity(mesh: .generateBox(size: [0.09, 0.065, height], cornerRadius: 0.009),
                                   materials: [material])
            foot.orientation = simd_quatf(angle: angle - .pi / 2, axis: [1, 0, 0])
            foot.position = [x, 0.20, 0] - foot.orientation.act([0, 0, height * 0.5])
            support.addChild(foot)
        }
        return support
    }

    private struct Selection: Equatable {
        let game: BoardTitle
        let locale: Locale
        let reduced: Bool
    }

    var body: some View {
        // Keep the assistive activation point on the hinge, between the two
        // native targets. Only the physical wood receives hover highlights.
        ZStack {
            displayCase.accessibilityHidden(true)
            Button(action: open) {
                // A fully clear seam fails hit testing on the open chess case.
                RoundedRectangle(cornerRadius: span * 0.03)
                    .fill(.black.opacity(0.015))
                    .contentShape(.interaction, .rect(cornerRadius: span * 0.03))
            }
            .buttonStyle(CaseButtonStyle())
            .frame(width: span * 0.75, height: span * 0.22)
            .offset(y: -span * 0.24)
            .offset(z: span * 0.22)
            .accessibilityLabel(Text(title.name))
            .accessibilityHint("对局设置")
            .accessibilityIdentifier("yashi-open-case")
        }
        .simultaneousGesture(TapGesture().onEnded { open() })
        .allowsHitTesting(!shifted && !covered)
        .accessibilityHidden(shifted || covered)
        .offset(z: -span * 0.06)
    }

    private var displayCase: some View {
        ZStack {
            YashiDesk(unit: span, width: span * 2.20, depth: span * 0.86)
                .allowsHitTesting(false)
                .frame(width: span * 2.20, height: span * 0.86)
                .rotation3DEffect(.degrees(90), axis: (x: 1, y: 0, z: 0))
                .offset(y: foot)
                .offset(z: -span * 0.16)
            ZStack {
                RoundedRectangle(cornerRadius: span * 0.052)
                    .fill(.black.opacity(0.53))
                    .frame(width: span * 1.075, height: span * 0.54)
                    .blur(radius: span * 0.033)
                    .offset(x: span * 0.028, y: span * 0.02)
                    .rotation3DEffect(.degrees(90), axis: (x: 1, y: 0, z: 0))
                    .offset(y: foot - 1)
                    .allowsHitTesting(false)
                RealityView { content in
                    let mount = stand()
                    mount.addChild(display.root)
                    content.add(mount)
                    content.add(YashiCraft.windowLight())
                } update: { _ in
                    let scale = Float(metrics.convert(span, to: .meters))
                    display.root.parent?.scale = [scale * 1.065, scale, scale]
                }
                .frame(width: span, height: span)
                .gesture(TapGesture().targetedToAnyEntity().onEnded { _ in open() })
                .rotation3DEffect(.degrees(caseAngle), axis: (x: 1, y: 0, z: 0))
                .task(id: Selection(game: title, locale: locale, reduced: reduceMotion)) {
                    await display.show(title, locale: locale, animate: !reduceMotion && !covered)
                }
            }
            .offset(x: shifted ? -span * 0.67 : 0)
            .animation(reduceMotion ? nil : .easeInOut(duration: 0.3), value: shifted)
        }
        .frame(width: span, height: span)
    }
}

/// Leave the system bar clear of the room buttons, including on short windows.
struct YashiHomeLayout {
    let span, controlsDepth: CGFloat
    let railTop, railHeight, pickerTop, pickerHeight, actionsTop, actionsHeight: CGFloat

    init(height: CGFloat) {
        span = min(height * 0.423, height * 0.60 - 150)
        // The shelf ends 0.21 spans in front of the window. Use only
        // enough depth to clear it and keep the three rows together.
        controlsDepth = span * 0.23
        let gap = max(10, height * 0.016)
        railHeight = height * 0.118
        pickerHeight = max(56, min(66, height * 0.066))
        actionsHeight = min(78, height * 0.082)
        // Leave space inside the window for the one-line hover hint, even
        // when the picker reaches its minimum height in a short window.
        let rowHeight = railHeight + pickerHeight + actionsHeight + gap * 2
        railTop = min(height * 0.65, height - 52 - rowHeight)
        pickerTop = railTop + railHeight + gap
        actionsTop = pickerTop + pickerHeight + gap
    }
}

struct YashiStudio<Header: View, Options: View, Resume: View, Actions: View>: View {
    @Binding var title: BoardTitle
    @Binding var setup: Bool
    let hasResume: Bool
    @ViewBuilder var header: () -> Header
    @ViewBuilder var options: () -> Options
    @ViewBuilder var resume: () -> Resume
    @ViewBuilder var actions: () -> Actions
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.yashiCovered) private var covered
    @State private var editingOptions = false
    @Namespace private var displayHelp

    private var blocked: Bool { covered || editingOptions }

    var body: some View {
        GeometryReader { proxy in
            let h = min(proxy.size.height, proxy.size.width * 0.81, 1060)
            let width = min(proxy.size.width - 50, h * 1.33)
            let footer = YashiHomeLayout(height: h)
            let span = footer.span
            let footerDepth = blocked ? 0 : footer.controlsDepth
            let railTop = footer.railTop
            ZStack(alignment: .top) {
                if !blocked {
                    YashiCaseStage(title: title, span: span, shifted: setup, covered: blocked) {
                        setup = true
                    }.position(x: proxy.size.width / 2, y: railTop - h * 0.125)
                }
                header().frame(height: 78).offset(y: max(0, h * 0.079 - 39))
                if setup {
                    options()
                        .frame(width: min(width * 0.46, 540), height: railTop - max(120, h * 0.185) - 20)
                        .position(x: proxy.size.width / 2 + width * 0.245, y: (railTop + max(120, h * 0.185) - 20) / 2)
                        .offset(z: footerDepth)
                        .transition(.opacity.combined(with: .scale(scale: 0.95)))
                        .onPreferenceChange(YashiSetupCovered.self) { editingOptions = $0 }
                        .onDisappear { editingOptions = false }
                }
                YashiRail(title: title, height: footer.railHeight, open: setup) { game in
                    if title == game { setup = true } else { title = game }
                }
                .frame(width: min(width * 0.745, 966))
                .offset(y: railTop).offset(z: footerDepth)
                YashiBoardChoice(helpGroup: displayHelp)
                    .allowsHitTesting(!blocked)
                    .accessibilityHidden(blocked)
                    .dynamicTypeSize(...DynamicTypeSize.xLarge)
                    .frame(width: min(width * 0.6, 536), height: footer.pickerHeight)
                    .offset(y: footer.pickerTop).offset(z: footerDepth)
                actions()
                    .frame(width: setup ? h * 0.685 : min(width * 0.745, 966), height: footer.actionsHeight)
                    .overlay(alignment: .bottom) {
                        // Keep help outside the buttons to avoid intercepting taps.
                        if !blocked {
                            ZStack {
                                ForEach(BoardDisplay.allCases, id: \.self) { mode in
                                    mode.explanation
                                        .font(.callout).dynamicTypeSize(...DynamicTypeSize.large)
                                        .lineLimit(1).minimumScaleFactor(0.72)
                                        .padding(.horizontal, 16).padding(.vertical, 6)
                                        .background(.black.opacity(0.72), in: Capsule())
                                        .hoverEffect(in: HoverEffectGroup(id: mode.rawValue, in: displayHelp,
                                                                         behavior: .followsGroup)) { effect, active, _ in
                                            effect.animation(.easeOut(duration: 0.12).delay(active ? 0.7 : 0)) {
                                                $0.opacity(active ? 1 : 0)
                                            }
                                        }
                                }
                            }
                            .frame(width: width)
                            .alignmentGuide(.bottom) { _ in -8 }
                            .allowsHitTesting(false)
                            .accessibilityHidden(true)
                        }
                    }
                    .offset(y: footer.actionsTop).offset(z: footerDepth)
                if hasResume && !setup {
                    ScrollView {
                        resume().frame(maxWidth: .infinity)
                    }
                    .scrollBounceBehavior(.basedOnSize)
                    .frame(width: width * 0.29, height: h * 0.39)
                    .position(x: proxy.size.width / 2 - width * 0.327, y: h * 0.405)
                    .offset(z: footerDepth)
                }
            }
            .animation(reduceMotion ? nil : .easeInOut(duration: 0.26), value: setup)
            .frame(width: proxy.size.width, height: h, alignment: .top)
            .frame(maxHeight: .infinity)
        }
    }
}

struct YashiSetupCovered: PreferenceKey {
    static let defaultValue = false
    static func reduce(value: inout Bool, nextValue: () -> Bool) {
        value = nextValue() || value
    }
}

private struct YashiRail: View {
    let title: BoardTitle
    let height: CGFloat
    let open: Bool
    let pick: (BoardTitle) -> Void
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Namespace private var rail
    static let games: [BoardTitle] = [.gomoku, .go, .star, .xiangqi, .chess, .junqi]

    var body: some View {
        HStack(spacing: 0) {
            ForEach(Self.games, id: \.self) { game in
                let selected = game == title
                Button {
                    pick(game)
                } label: {
                    VStack(spacing: 2) {
                        YashiTokenIcon(game: game)
                            .frame(height: height * 0.5)
                            .shadow(color: .black.opacity(0.52), radius: 5, y: 4)
                        Text(game.name)
                            .font(.system(size: min(28, height * 0.18), weight: .semibold, design: .serif))
                            .lineLimit(1).minimumScaleFactor(0.6)
                            .padding(.horizontal, 7)
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .contentShape(.interaction, .rect(cornerRadius: 28))
                    .contentShape(.hoverEffect, .rect(cornerRadius: 28))
                    .hoverEffect()
                }
                .buttonStyle(.plain)
                .background {
                    if selected {
                        let shape = RoundedRectangle(cornerRadius: height * 0.22)
                        shape.fill(
                            .linearGradient(
                                colors: [
                                    Color(red: 0.28, green: 0.51, blue: 0.36), Color(red: 0.067, green: 0.21, blue: 0.14),
                                ],
                                startPoint: .topLeading, endPoint: .bottomTrailing)
                        )
                        .overlay {
                            shape.strokeBorder(.white.opacity(0.32), lineWidth: 7)
                                .blur(radius: 7).clipShape(shape)
                        }
                        .overlay { shape.strokeBorder(Color(red: 0.83, green: 1, blue: 0.82), lineWidth: 2.5) }
                        .matchedGeometryEffect(id: "selected", in: rail)
                    }
                }
                .accessibilityLabel(Text(game.name))
                .accessibilityHint(selected && !open ? Text("对局设置") : Text("选择棋类"))
                .accessibilityAddTraits(selected ? .isSelected : [])
                .accessibilityIdentifier("choose-" + game.rawValue)
            }
        }
        .animation(reduceMotion ? nil : .smooth(duration: 0.26), value: title)
        .padding(height * 0.069)
        .frame(height: height)
        .background(.black.opacity(0.25), in: .rect(cornerRadius: height * 0.4))
        .glassBackgroundEffect(in: .rect(cornerRadius: height * 0.4))
        .overlay {
            RoundedRectangle(cornerRadius: height * 0.4)
                .strokeBorder(.white.opacity(0.49), lineWidth: 1.8).allowsHitTesting(false)
        }
    }
}

/// Use the orthographic passes of the playable pieces on the rail too.
/// Only the miniature Go bowl needs a separate illustration.
struct YashiTokenIcon: View {
    let game: BoardTitle
    static let bowl = YashiCraft.image("CaseIcons")?.cgImage?
        .cropping(to: CGRect(x: 538, y: 102, width: 456, height: 391)).map { UIImage(cgImage: $0) }

    var body: some View {
        switch game {
        case .go:
            if let bowl = Self.bowl { Image(uiImage: bowl).resizable().scaledToFit() }
            else { Image("GoShell").resizable().scaledToFit() }
        case .xiangqi:
            Image("XiangqiPair").resizable().scaledToFit()
        case .chess:
            Image("AtelierLightN").resizable().scaledToFit()
        case .star:
            VStack(spacing: 1) {
                ForEach(0..<2) { row in
                    HStack(spacing: 1) {
                        ForEach(0..<3) { column in
                            Image("AtelierMarble\(YashiCase.marbleTrays[3 * row + column])").resizable().scaledToFit()
                        }
                    }
                }
            }
            .aspectRatio(1.5, contentMode: .fit)
        case .junqi:
            GeometryReader { proxy in
                let h = proxy.size.height
                ForEach([-1, 1], id: \.self) { i in
                    Image(i == 1 ? "AtelierBlock1" : "AtelierBlock0").resizable()
                        .frame(width: h * 0.90, height: h * 0.58)
                        .overlay {
                            Image(systemName: "star.fill").font(.system(size: h * 0.29))
                                .foregroundStyle(Color(red: 1, green: 0.89, blue: 0.58))
                        }
                        .rotationEffect(.degrees(Double(i) * 15))
                        .position(x: proxy.size.width / 2 + CGFloat(i) * h * 0.37, y: h * 0.50)
                }
            }
        case .gomoku:
            GeometryReader { proxy in
                let height = proxy.size.height
                ForEach(0..<5, id: \.self) { i in
                    let d = height * (0.441 - CGFloat(i) * 0.025)
                    Image("AtelierSlate").resizable()
                        .frame(width: d, height: d * 0.76)
                        .position(x: proxy.size.width / 2 + CGFloat(i - 2) * height * 0.29,
                                  y: height * (0.81 - CGFloat(i) * 0.157))
                }
            }
        }
    }
}

private struct YashiBoardChoice: View {
    let helpGroup: Namespace.ID
    @AppStorage(BoardDisplay.key) private var display = BoardDisplay.fallback

    var body: some View {
        HStack(spacing: 4) {
            ForEach(BoardDisplay.allCases, id: \.self) { mode in
                let selected = display == mode
                Button { display = mode } label: {
                    Label { mode.label } icon: { Image(systemName: mode.symbol) }
                        .font(.headline)
                        .lineLimit(1).minimumScaleFactor(0.74)
                        .foregroundStyle(.white)
                        .padding(.horizontal, 8)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                        .background(selected ? Color.white.opacity(0.22) : .clear, in: Capsule())
                        .overlay { if selected { Capsule().strokeBorder(.white.opacity(0.55), lineWidth: 1.5) } }
                        .contentShape(.interaction, Capsule())
                        .contentShape(.hoverEffect, Capsule())
                        .hoverEffect()
                        .hoverEffectGroup(id: mode.rawValue, in: helpGroup)
                }
                .buttonStyle(.plain)
                .accessibilityLabel(mode.label)
                .accessibilityHint(mode.explanation)
                .accessibilityAddTraits(selected ? .isSelected : [])
                .accessibilityIdentifier("start-display-" + mode.rawValue)
            }
        }
        .padding(4)
        .background(.black.opacity(0.32), in: Capsule())
        .glassBackgroundEffect(in: Capsule())
        .accessibilityElement(children: .contain)
        .accessibilityLabel(Text("默认棋盘", tableName: "Yashi"))
    }
}

struct YashiRoomActions: View {
    let setup: Bool
    let practice: () -> Void
    let create: () -> Void
    let join: () -> Void

    var body: some View {
        GeometryReader { frame in
            HStack(spacing: frame.size.width * 0.022) {
                if !setup {
                    actionButton("电脑陪练", image: "cpu", id: "board-practice", primary: true, action: practice)
                        .accessibilityHint("对局设置")
                }
                actionButton("创建房间", image: "plus", id: "board-create", primary: setup, action: create)
                actionButton("加入房间", image: "door.left.hand.open", id: setup ? "setup-join" : "board-join", action: join)
                    .accessibilityHint("附近房间或邀请码")
            }
            .font(.system(size: min(29, frame.size.height * 0.375), weight: .semibold, design: .serif))
        }
    }

    private func actionButton(
        _ title: LocalizedStringKey, image: String, id: String, primary: Bool = false,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            Label(title, systemImage: image)
                .lineLimit(1).minimumScaleFactor(0.66)
                .padding(.horizontal, 12)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(
                    primary ? Color(red: 0.08, green: 0.29, blue: 0.19).opacity(0.86) : Color.black.opacity(0.34),
                    in: Capsule()
                )
                .overlay {
                    Capsule().strokeBorder(.white.opacity(0.35), lineWidth: 8)
                        .blur(radius: 7).clipShape(Capsule())
                }
                .overlay { Capsule().strokeBorder(.white.opacity(0.64), lineWidth: 2) }
                .contentShape(.interaction, Capsule())
                .contentShape(.hoverEffect, Capsule())
                .hoverEffect()
        }
        .buttonStyle(.plain)
        .glassBackgroundEffect(in: Capsule())
        .accessibilityIdentifier(id)
    }
}

/// Keep every alternative legible against both light and dark surroundings.
/// Buttons retain independent targets and selected-state announcements.
private struct YashiChoices<Value: Hashable>: View {
    let label: LocalizedStringKey
    let values: [Value]
    @Binding var selection: Value
    var abbreviated: ((Value) -> Text)? = nil
    let name: (Value) -> Text

    var body: some View {
        HStack(spacing: 5) {
            ForEach(values, id: \.self) { value in
                let active = value == selection
                Button {
                    selection = value
                } label: {
                    (abbreviated ?? name)(value)
                        .font(.subheadline.weight(active ? .bold : .medium))
                        .lineLimit(1).minimumScaleFactor(0.68)
                        .foregroundStyle(.white)
                        .frame(maxWidth: .infinity, minHeight: 48)
                        .background(.white.opacity(active ? 0.2 : 0), in: Capsule())
                        .contentShape(.interaction, Capsule())
                        .contentShape(.hoverEffect, Capsule())
                        .hoverEffect()
                }
                .buttonStyle(.plain)
                .accessibilityLabel(name(value))
                .accessibilityAddTraits(active ? .isSelected : [])
            }
        }
        .padding(3)
        .background(.black.opacity(0.22), in: .rect(cornerRadius: 26))
        .accessibilityElement(children: .contain)
        .accessibilityLabel(label)
    }
}

struct YashiSizeOptions: View {
    @Binding var goSize: GoSize

    var body: some View {
        YashiChoices(label: "棋盘大小", values: GoSize.allCases, selection: $goSize) { Text(verbatim: $0.label) }
            .accessibilityIdentifier("go-size")
    }
}

struct YashiPlayerOptions: View {
    @Binding var players: Int
    @Environment(\.dynamicTypeSize) private var textSize

    var body: some View {
        HStack {
            if textSize > .xLarge {
                Image(systemName: "person.2").accessibilityHidden(true)
            }
            YashiChoices(label: "对弈人数", values: Array(StarGame.supportedSeatCounts), selection: $players,
                         abbreviated: textSize > .xLarge ? { Text(verbatim: String($0)) } : nil) {
                Text("\($0) 人")
            }
            .accessibilityIdentifier("player-count")
        }
    }
}

/// A menu anchored to the setup panel can open behind the raised game rail.
/// Present large text in its own sheet and keep the same per-game preference.
struct YashiDifficultySheet: View {
    let title: BoardTitle
    @Binding var presented: Bool
    @Environment(\.dynamicTypeSize) private var textSize
    @AppStorage private var difficulty: BoardDifficulty

    init(title: BoardTitle, presented: Binding<Bool>) {
        self.title = title
        _presented = presented
        _difficulty = AppStorage(wrappedValue: .medium, title.difficultyKey)
    }

    var body: some View {
        Button { presented = true } label: {
            HStack {
                Text("难度", tableName: "Yashi")
                Spacer()
                Text(difficulty.homeName).bold()
                Image(systemName: "chevron.forward").imageScale(.small)
            }
            .lineLimit(1).minimumScaleFactor(0.68)
        }
        .buttonStyle(.borderedProminent)
        .tint(Color(red: 0.12, green: 0.39, blue: 0.26))
        .accessibilityIdentifier(title.rawValue + "-difficulty")
        .sheet(isPresented: $presented) {
            NavigationStack {
                List(BoardDifficulty.allCases, id: \.self) { level in
                    Button {
                        difficulty = level
                        presented = false
                    } label: {
                        HStack {
                            Text(level.homeName)
                            Spacer()
                            if difficulty == level { Image(systemName: "checkmark") }
                        }
                        .font(.body.weight(.medium))
                        .lineLimit(1).minimumScaleFactor(0.8)
                        .frame(height: 50)
                        .contentShape(Rectangle())
                    }
                    .accessibilityAddTraits(difficulty == level ? .isSelected : [])
                    .accessibilityIdentifier("difficulty-\(level.rawValue)")
                }
                .navigationTitle("陪练难度")
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) {
                        Button("关闭") { presented = false }
                    }
                }
            }
            .environment(\.dynamicTypeSize, textSize)
            .frame(width: 520, height: 600)
        }
    }
}

struct YashiDifficultyOptions: View {
    let title: BoardTitle
    @AppStorage private var difficulty: BoardDifficulty

    init(title: BoardTitle) {
        self.title = title
        _difficulty = AppStorage(wrappedValue: .medium, title.difficultyKey)
    }

    var body: some View {
        YashiChoices(label: "陪练难度", values: BoardDifficulty.allCases, selection: $difficulty) { Text($0.homeName) }
            .accessibilityIdentifier(title.rawValue + "-difficulty")
    }
}
