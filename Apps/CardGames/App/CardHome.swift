import CardKit
import PlayTogetherUI
import SwiftUI

extension Color {
    static let tableGreen = Color(red: 0.04, green: 0.37, blue: 0.29)
}

enum CardWebsite: String, CaseIterable {
    case support, privacy

    func url(for language: GameLanguage) -> URL {
        let suffix = switch language {
        case .simplified: ""
        case .traditional: "zh-hant/"
        case .english: "en/"
        case .spanish: "es/"
        }
        return URL(string: "https://cards.jenny.media/\(rawValue)/\(suffix)")!
    }
}

struct CardHome: View {
    @Environment(\.locale) private var locale
    @Environment(\.dynamicTypeSize) private var typeSize
    @Binding var selected: CardTitle
    @Binding var seats: Int
    let access: CardAccess
    let create: () -> Void
    let resumeHost: (() -> Void)?
    let resuming: Bool
    @AppStorage(CardNickname.storageKey, store: CardTestRun.defaults) private var nickname = ""
    private enum Sheet: String, Identifiable {
        case picker, settings
        var id: String { rawValue }
    }
    @State private var sheet: Sheet?
    let nearby: () -> Void
    let practice: () -> Void
    let purchase: () -> Void
    let rules: () -> Void

    private let gold = Color(red: 1, green: 0.86, blue: 0.54)
    private let darkInk = Color(red: 0.03, green: 0.17, blue: 0.18)

    var body: some View {
        GeometryReader { geometry in
            let size = geometry.size
            let wide = !typeSize.isAccessibilitySize && size.width > 640 && size.width > size.height * 1.18
            let inset: CGFloat = wide ? 24 : 20
            let contentWidth = max(1, min(wide ? 980 : 480, size.width - 2 * inset))
            ScrollView {
                VStack(spacing: wide ? 10 : 14) {
                    header
                    if wide {
                        HStack(spacing: 30) {
                            hero(width: (contentWidth - 30) * 0.48, compact: true)
                            actions
                        }
                    } else {
                        Spacer(minLength: 0)
                        hero(width: contentWidth, compact: size.height < 700)
                        Spacer(minLength: 0)
                        actions
                    }
                }
                .frame(width: contentWidth)
                .padding(.vertical, 14)
                .frame(maxWidth: .infinity, minHeight: size.height)
            }
            .scrollBounceBehavior(.basedOnSize)
            .background {
                RadialGradient(colors: [.tableGreen, Color(red: 0.03, green: 0.22, blue: 0.21),
                                        Color(red: 0.015, green: 0.105, blue: 0.14)],
                               center: UnitPoint(x: wide ? 0.3 : 0.5, y: 0.40),
                               startRadius: 0, endRadius: max(size.width, size.height) * 0.70)
                    .ignoresSafeArea()
            }
        }
        .preferredColorScheme(.dark)
        .task(id: access.tier) {
            // A trial can end while the player leaves Home or Settings open.
            guard case .trial(let ends) = access.tier else { return }
            try? await Task.sleep(for: .seconds(max(0, ends.timeIntervalSinceNow)))
            if !Task.isCancelled { access.refreshClock() }
        }
        .sheet(item: $sheet) { item in
            switch item {
            case .picker:
                let saved = Set(CardTitle.all.filter { access.practice(for: $0).resuming })
                CardGamePicker(selected: selected, seats: seats, resumable: saved) { game, count in
                    selected = game
                    seats = count
                }
            case .settings:
                CardSettings(access: access, nickname: $nickname)
            }
        }
        .onOpenURL { _ in sheet = nil }
    }

    private var header: some View {
        let title = Label {
            Text("同桌纸牌").foregroundStyle(.white)
        } icon: {
            Image(systemName: "suit.club.fill").foregroundStyle(gold)
        }
        .font(.headline)
        let profile = PlayerNicknameButton(nickname: $nickname, placeholder: Text("牌友"), identifier: "card-nickname")
            .buttonStyle(.borderless)
        let controls = HStack(spacing: 0) {
            GameLanguageButton()
            Button { sheet = .settings } label: {
                Label("设置", systemImage: "gearshape")
                    .labelStyle(.iconOnly).font(.title3)
                    .frame(minWidth: 44, minHeight: 44).contentShape(Rectangle())
            }
            .accessibilityIdentifier("card-settings")
        }
        return ViewThatFits(in: .horizontal) {
            HStack(spacing: 6) {
                title
                Spacer(minLength: 2)
                profile
                controls
                accessButton
            }
            VStack(spacing: 0) {
                HStack { title; Spacer(); controls }
                HStack { profile; Spacer(); accessButton }
            }
        }
        .tint(.white)
    }

    @ViewBuilder private var accessButton: some View {
        switch access.tier {
        case .free: offer("完整版", color: gold)
        case .trial: offer("体验中", color: Color(red: 0.54, green: 0.85, blue: 1))
        case .lifetime: EmptyView()
        }
    }

    private func offer(_ title: LocalizedStringKey, color: Color) -> some View {
        Button(action: purchase) {
            Text(title)
                .font(.subheadline.bold())
                .foregroundStyle(color)
                .padding(.horizontal, 13).padding(.vertical, 8)
                .background(.white.opacity(0.08), in: Capsule())
                .frame(minHeight: 44)
        }
        .accessibilityIdentifier("card-access")
    }

    private func hero(width: CGFloat, compact: Bool) -> some View {
        let faceWidth = min(width * 0.26, compact ? 65 : 102)
        return VStack(spacing: compact ? 7 : 14) {
            fan(width: faceWidth)
            Button { sheet = .picker } label: {
                HStack(spacing: 10) {
                    Text(verbatim: selected.name).font(.system(.largeTitle, design: .serif, weight: .black))
                    Image(systemName: "chevron.up.chevron.down").font(.headline).foregroundStyle(gold)
                }
                .padding(.horizontal, 20).padding(.vertical, 6)
                .background(.white.opacity(0.09), in: Capsule())
            }
            .foregroundStyle(.white)
            .accessibilityIdentifier("card-choose")
            .accessibilityHint("选择玩法")
            if selected.range.count > 1 {
                Picker("座位数", selection: $seats) {
                    ForEach(selected.range, id: \.self) { n in Text("\(n) 人").tag(n) }
                }
                .pickerStyle(.segmented).environment(\.colorScheme, .dark)
                .frame(maxWidth: 340)
            } else {
                Text("\(seats) 人").font(.subheadline.bold()).foregroundStyle(gold)
            }
        }
        .frame(width: width)
    }

    private func fan(width: CGFloat) -> some View {
        let suits: [CardSuit] = [.diamonds, .clubs, .hearts, .spades, .hearts]
        let ranks: [CardRank] = [.ten, .jack, .queen, .king, .ace]
        return ZStack {
            ForEach(suits.indices, id: \.self) { n in
                let index = CGFloat(n - 2)
                CardFace(.init(rank: ranks[n], suit: suits[n]), label: "")
                    .frame(width: width, height: width * 1.4)
                    .shadow(color: .black.opacity(0.38), radius: 5, x: -3, y: 6)
                    .rotationEffect(.degrees(Double(n - 2) * 13))
                    .offset(x: index * width * 0.43, y: (index * index - 2) * width * 0.056)
            }
        }
        .frame(height: width * 1.94)
        .environment(\.layoutDirection, .leftToRight)
        .accessibilityHidden(true)
    }

    private var actions: some View {
        VStack(spacing: 12) {
            if let resumeHost {
                Button(action: resumeHost) {
                    Label("上次创建的牌局", systemImage: "clock.arrow.circlepath")
                        .frame(maxWidth: .infinity, minHeight: 44)
                }.foregroundStyle(gold).accessibilityIdentifier("card-recovery")
            }
            let layout = typeSize.isAccessibilitySize ? AnyLayout(VStackLayout()) : AnyLayout(HStackLayout(spacing: 12))
            layout {
                roomButton("创建房间", symbol: "plus", primary: true, id: "card-create", action: create)
                roomButton("加入房间", symbol: "person.2.fill", primary: false, id: "card-nearby", action: nearby)
            }
            Text("加入和重新连接免费。部分玩法会在结算时亮牌。")
                .font(.footnote).foregroundStyle(.white.opacity(0.82)).multilineTextAlignment(.center)
            option("电脑陪练", detail: resuming ? "继续上次的牌局" : "与电脑牌友练习",
                   symbol: resuming ? "play.fill" : "suit.spade.fill",
                   primary: false, id: "card-practice", action: practice)
            Button(action: rules) {
                Label("查看玩法与计分", systemImage: "book")
                    .font(.subheadline.weight(.semibold)).foregroundStyle(.white).frame(minHeight: 44)
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("card-rules")
            Divider().overlay(.white.opacity(0.2))
            let language = GameLanguage(rawValue: locale.identifier) ?? GameLanguage.current
            layout {
                Link("帮助与支持", destination: CardWebsite.support.url(for: language))
                    .frame(minHeight: 44)
                    .accessibilityIdentifier("card-support")
                Link("隐私政策", destination: CardWebsite.privacy.url(for: language))
                    .frame(minHeight: 44)
                    .accessibilityIdentifier("card-privacy")
            }
            .font(.footnote.weight(.medium))
            .tint(.white.opacity(0.88))
        }
    }

    private func roomButton(_ title: LocalizedStringKey, symbol: String, primary: Bool,
                            id: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Label(title, systemImage: symbol)
                .font(.headline).multilineTextAlignment(.center)
                .frame(maxWidth: .infinity, minHeight: 54).padding(.horizontal, 5)
                .foregroundStyle(primary ? darkInk : .white)
                .background((primary ? gold : .white.opacity(0.13)).gradient, in: RoundedRectangle(cornerRadius: 16))
        }
        .buttonStyle(.plain).accessibilityIdentifier(id)
    }

    private func option(_ title: LocalizedStringKey, detail: LocalizedStringKey, symbol: String,
                        primary: Bool, id: String, action: @escaping () -> Void) -> some View {
        let shape = RoundedRectangle(cornerRadius: 19)
        return Button(action: action) {
            HStack(spacing: 14) {
                if !typeSize.isAccessibilitySize {
                    Image(systemName: symbol)
                        .font(.title2)
                        .frame(width: 40)
                        .accessibilityHidden(true)
                }
                VStack(alignment: .leading, spacing: 3) {
                    Text(title).font(.title3.bold())
                    Text(detail).font(.subheadline).opacity(0.90)
                }
                .multilineTextAlignment(.leading)
                Spacer(minLength: 0)
                Image(systemName: "chevron.forward").font(.footnote.bold()).accessibilityHidden(true)
            }
            .foregroundStyle(primary ? darkInk : .white)
            .padding(.horizontal, 18).padding(.vertical, 15)
            .background((primary ? gold : .white.opacity(0.11)).gradient, in: shape)
            .overlay(shape.strokeBorder(.white.opacity(primary ? 0.54 : 0.25)))
            .contentShape(shape)
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier(id)
    }
}

extension CardTitle {
    var practiceKey: String { "card.practice.rules." + id }

    @MainActor func practiceSetup(seats: Int) -> TableSetup {
        let saved = CardTestRun.defaults.string(forKey: practiceKey)
        let rules = rulesets.first { $0.rawValue == saved } ?? .standard
        return TableSetup(game: self, seats: seats, people: 1, rules: rules)
    }
}

struct CardRules: View {
    @State var setup: TableSetup
    var practice = false
    private var game: CardTitle { setup.game }
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            List {
                if practice {
                    CardRuleEditor(setup: $setup, practice: true)
                        .onChange(of: setup.rules) { CardTestRun.defaults.set(setup.rules.rawValue, forKey: game.practiceKey) }
                } else {
                    Section {
                        CardRuleChanges(setup: setup, includeDefaults: true)
                    }
                }
                Section("开局") { Text(setup.overview).accessibilityIdentifier("card-overview") }
                if game.variant == nil {
                    Section("牌型") {
                        Text("跟牌必须张数相同且更大。五张牌从小到大为顺子、同花、葫芦、四带一、同花顺。")
                        Text("不出后仍可跟牌。三家连续不出，最后出牌的人可以重新选择牌型。")
                    }
                    Section("计分") {
                        Text("先出完手牌的人获胜。其余玩家每张余牌扣 1 分，剩 8 到 12 张时翻倍，剩 13 张时计三倍。赢家获得这些分数。")
                        Text("原班人马续局或重连时保留总分。释放或更换座位时，所有人从当前手牌重新计分。")
                    }
                    Section("理牌") {
                        Text("轻点选牌或取消，横滑可连续选择。上滑一张牌或已选牌组，松开出牌。也可以拖到桌上或点“出牌”。在理牌菜单中可移动单张牌。提示只会选牌。")
                        Text("手牌需要上下滚动时，请选好牌再点“出牌”。")
                    }
                } else {
                    Section("玩法") { Text(game.details).accessibilityIdentifier("card-details") }
                    if game.variant != .goldenFlower {
                        Section("理牌") {
                            if game.variant == .thirteen {
                                Text("轻点或按摆牌顺序横滑选牌，点“确认摆牌”提交。")
                            } else {
                                Text("轻点选牌或取消，横滑可连续选择。上滑一张牌或已选牌组，松开出牌。也可以点“出牌”。")
                                Text("手牌需要上下滚动时，请选好牌再点“出牌”。")
                            }
                        }
                    }
                    if game.variant == .guandan {
                        Section("级牌") {
                            Text("首局打 2，以后按上局头游所在队的级别打。级牌仅次于大小王，高于其余普通牌。其余牌从 2、A 到 3 递减，跳过级牌。红桃级牌可代替任意非王牌。")
                                .accessibilityIdentifier("guandan-level-rules")
                        }
                    }
                    if game.variant == .tractor {
                        Section("主牌") {
                            Text("首局打 2，以后打庄家队的级别。主牌包括庄家选的花色、所有花色的级牌和大小王。")
                                .accessibilityIdentifier("tractor-trump")
                            Text("大王最大，其次是小王、主花色级牌、其他花色级牌（同大），再到其余主牌。普通牌从 A 到 2 递减，跳过级牌。")
                        }
                        Section("跟牌") {
                            Text("跟足首家张数。主牌算一门。必须先跟同门，不够时全跟，再用其他牌补足。缺门时，可用同牌型的主牌毙牌。")
                            Text("领对子时，有同门对子必须跟。领拖拉机时，有同门等长拖拉机必须跟，否则尽量多跟同门对子。")
                                .accessibilityIdentifier("tractor-follow")
                        }
                    } else if let variant = game.variant, ![.goldenFlower, .thirteen].contains(variant) {
                        Section("跟牌") {
                            Text("按相同牌型和张数压过上家，或用更大的炸弹。其他人都不出时可重新领出。")
                            if variant == .guandan {
                                Text("顺子、连对和连三不能用王。2 只可用于 A2345、AA 22 33 或 AAA 222。红桃级牌有多种出法时，点“出牌”选择牌型和点数。")
                            } else {
                                Text("顺子、连对和连三都不能用 2 或王。")
                            }
                        }
                    }
                    if let scoring = game.scoring {
                        Section("计分") {
                            Text(scoring).accessibilityIdentifier("card-scoring")
                        }
                    }
                }
            }
            .navigationTitle(game.name)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("关闭") { dismiss() }.accessibilityIdentifier("card-close-rules")
                }
            }
        }
    }
}
