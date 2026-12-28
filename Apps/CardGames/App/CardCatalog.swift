import CardKit
import ChineseCards
import PlayTogetherUI
import SwiftUI

struct CardTitle: Identifiable, Hashable, Sendable {
    let variant: Variant?
    init(_ variant: Variant? = nil) { self.variant = variant }
    var id: String { variant?.rawValue ?? "big-two" }
    var range: ClosedRange<Int> { variant?.seats ?? 4...4 }
    var seats: Int { min(range.upperBound, 4) }
    static let all: [CardTitle] = [
        .init(.landlord), .init(.runFast), .init(.guandan), .init(),
        .init(.thirteen), .init(.tractor), .init(.shangyou), .init(.fiftyK), .init(.redTen), .init(.goldenFlower)
    ]

    var rulesets: [CardRuleset] { variant?.rulesets ?? [.standard, .lowAce] }
    var options: [CardRuleOption] { rulesets.compactMap(\.option) }
    var standardRoom: TableSetup { TableSetup(game: self, seats: seats, people: seats) }

    var name: String {
        switch variant {
        case nil: GameLanguage.text("大老二")
        case .landlord: GameLanguage.text("斗地主")
        case .runFast: GameLanguage.text("跑得快")
        case .guandan: GameLanguage.text("掼蛋")
        case .thirteen: GameLanguage.text("十三水")
        case .tractor: GameLanguage.text("升级")
        case .shangyou: GameLanguage.text("争上游")
        case .fiftyK: GameLanguage.text("五十K")
        case .redTen: GameLanguage.text("红十")
        case .goldenFlower: GameLanguage.text("炸金花")
        }
    }

    var summary: LocalizedStringKey {
        switch variant {
        case nil: TableSetup.bigTwoRules
        case .landlord: "每人 17 张，依次叫 1–3 分或不叫。最高者拿 3 张底牌，对抗两位农民。无人叫分则重发。"
        case .runFast: "每人 16 张，留 ♠2、去 ♠A。首出带 ♠3，能管必管。下家报单时出单须出最大。"
        case .guandan: "两副牌，对家组队。红桃级牌可配非王牌。头游所在队按队友名次升 1–3 级。"
        case .thirteen: "按顺序选择 13 张牌，分成头道 3 张、中道 5 张、尾道 5 张。后一道不能弱于前一道。"
        case .tractor: "两副牌，对家组队。庄家选主、扣 8 张底牌。闲家抢到 80 分换庄。"
        case .shangyou: "按出完先后排名。下一局末游向头游进最大牌，头游还最小牌。"
        case .fiftyK: "两副牌，对家组队。用 5、10、K 组成炸弹，抢得分牌。先出完的一队收走余分。"
        case .redTen: "持 ♥10 与 ♦10 的玩家暗中组队，兼持两张则一打多。先全队出完获胜。"
        case .goldenFlower: "每人三张，只计本局积分，无现金或奖品。可以暗跟、看牌、加分、比牌或弃牌。"
        }
    }

    var scoring: LocalizedStringKey? {
        switch variant {
        case .guandan: "头游的队友获第二、第三或第四名时，胜方分别升 3、2 或 1 级。胜方每人加相应分数，负方每人扣同样分数。最高升到 A，已在 A 级的队伍获胜后双方重回 2。"
        case .runFast: "先出完者获胜。其余玩家每张余牌扣 1 分，剩一张按本房规则计分。赢家获得所有扣分。"
        case .thirteen: "所有人确认摆牌后，公开每人的三道牌。每道平局不计分。"
        case .tractor: "闲家得 0 分，庄家队升 3 级。得 1–39 分升 2 级，40–79 分升 1 级。闲家得 80 分起换庄，每多满 40 分升 1 级。每人按升幅赢或输分，至少 1 分。"
        case .fiftyK: "每张 5 计 5 分，10 和 K 各计 10 分。每人得分为本队总分减 100。"
        case .goldenFlower: "只剩一人时直接获胜。达到行动上限时，仍在局中的玩家全部亮牌，牌最大者获胜，同牌力时座号小者胜。赢家收取分池，每人扣除自己投入的分数。"
        default: nil
        }
    }

    var details: LocalizedStringKey {
        switch variant {
        case nil: TableSetup.bigTwoRules
        case .landlord: "可出单张、对子、三张、三带一或一对、顺子、连对、四带二单或二对。两组或以上连续的三张可组成飞机，能单独出，也可每组带一张或每组带一对。飞机的翅膀不能同时带大小王。炸弹、王炸、春天翻倍。地主输赢双份。"
        case .runFast: "可出单张、对子、三张、三带二、五张起的顺子、两对起的连对和四带三。两组或以上连续的三张可组成飞机，能单独出，也可每组带两张，例如 333444 + 5678。炸弹压普通牌。未出过牌双扣。"
        case .guandan: "单、对、三、三带对、五张顺、三连对或两连三。同花顺压五炸，六炸更大，四王最大。下一局自动进还贡，双大王抗贡。"
        case .thirteen: "轻点手牌依次排入，点已排的牌可撤回。头道只比高牌、对子、三条。逐家逐道比较，胜一道得 1 分。"
        case .tractor: "可领单张、对子或同一门的连对（拖拉机）。5 计 5 分，10 和 K 各计 10 分。"
        case .shangyou: "单、对、三、三带对、顺子、连对、连三和炸弹。大小王一起出是最大的炸弹，能压任何四张炸弹。名次每差一位相差 2 分，所有人的得分之和为零。下一局由末游先出。"
        case .fiftyK: "单、对、三、三带对、顺子、连对、连三。炸弹从小到大为杂色五十K、同花五十K、四张及以上、四王。"
        case .redTen: "单、对、三、顺子、连对、连三、四张炸弹。红十单张最大，双红十压炸弹。每人按对方人数计输赢。"
        case .goldenFlower: "每人起始出 1 分，跟分上限 5。看牌后翻倍，比牌再翻倍，平牌挑战方负。豹子、同花顺、同花、顺子、对子、高牌依次递减。A-2-3 是最小的顺子，同花色时是最小的同花顺。"
        }
    }
}

struct TableSetup: Equatable, Identifiable, Sendable {
    var game = CardTitle()
    var seats = 4
    var people = 4
    var rules: CardRuleset

    init(game: CardTitle = CardTitle(), seats: Int = 4, people: Int, rules: CardRuleset = .standard) {
        self.game = game
        self.seats = seats
        self.people = people
        self.rules = rules
    }

    var id: String { advertisement }
    var advertisement: String {
        let base = game.variant == nil ? "big-two.\(people)" : "\(game.id).\(seats).\(people)"
        return rules == .standard ? base : "\(base).\(rules.rawValue)"
    }

    static let available = CardTitle.all.flatMap { title in
        title.range.flatMap { total in
            (2...total).flatMap { people in
                title.rulesets.map { TableSetup(game: title, seats: total, people: people, rules: $0) }
            }
        }
    }

    private static let byID = Dictionary(uniqueKeysWithValues: available.map { ($0.advertisement, $0) })

    init?(advertisement: String) {
        guard let match = Self.byID[advertisement] else { return nil }
        self = match
    }

    var overview: LocalizedStringKey {
        switch rules {
        case .openTeams: "持 ♥10 与 ♦10 的玩家组队，兼持两张则一打多。先全队出完获胜。"
        case .noTribute: "按出完先后排名。"
        default: game.summary
        }
    }

    var listing: LocalizedStringKey {
        guard rules != .standard else { return summary }
        if people == seats { return "\(game.name) · \(people) 位牌友 · 自定义" }
        return "\(game.name) · \(people) 位牌友，\(seats - people) 位电脑 · 自定义"
    }

    var summary: LocalizedStringKey {
        if people == seats { return "\(game.name) · \(people) 位牌友" }
        return "\(game.name) · \(people) 位牌友，\(seats - people) 位电脑"
    }

    static var bigTwoRules: LocalizedStringKey {
        "每人 13 张，首手必须包含 ♦3。点数从 3 到 2，同点数时 ♦ < ♣ < ♥ < ♠。可出单张、对子、三张或五张牌。连续三家不出后重新领出。"
    }
}

struct CardRuleOption: Identifiable {
    let id: CardRuleset
    let title: LocalizedStringKey
    let custom: LocalizedStringKey
    let standard: LocalizedStringKey
}

extension CardRuleset {
    fileprivate var option: CardRuleOption? {
        switch self {
        case .standard, .fullWingsCountLast: nil
        case .lowAce:
            CardRuleOption(id: self, title: "允许 A2345",
                           custom: "A2345 是最小的顺子，同花顺也一样。2 只可用于此顺子。",
                           standard: "顺子中 A 只能作大牌，2 不参与。")
        case .distinctKickers:
            CardRuleOption(id: self, title: "四带二单须不同点",
                           custom: "四带二单不能带一对或双王。例如 6666＋78 可以，6666＋77 不行。",
                           standard: "四带二单可带一对或双王。")
        case .fullWings:
            CardRuleOption(id: self, title: "末手禁三带一",
                           custom: "最后一手不能三带一，飞机也不能每组三张只带一张。",
                           standard: "最后一手可三带一，飞机也可每组三张带一张。")
        case .countLast:
            CardRuleOption(id: self, title: "剩一张扣分",
                           custom: "剩一张也扣 1 分。",
                           standard: "剩一张免扣。")
        case .higherTribute:
            CardRuleOption(id: self, title: "双下大贡先出",
                           custom: "双下时，贡牌较大者向头游进贡并先出。同点时由座号较大的输家先出。",
                           standard: "双下时，若需进贡，座号较大的输家向头游进贡并先出。")
        case .flatBottom:
            CardRuleOption(id: self, title: "抠底固定两倍",
                           custom: "闲家抠底时，底牌分固定翻倍。用对子抠底也只算 2 倍。",
                           standard: "闲家抠底时，底牌分乘以每人末轮出牌张数的两倍。单张 2 倍，对子 4 倍。")
        case .noSweepBonus:
            CardRuleOption(id: self, title: "三道全胜不加倍",
                           custom: "对同一家三道全胜得 3 分。",
                           standard: "对同一家三道全胜得 6 分。")
        case .noTribute:
            CardRuleOption(id: self, title: "免进贡",
                           custom: "下一局不进贡，也不还牌。",
                           standard: "下一局末游进最大牌，头游还最小牌。")
        case .equalSuits:
            CardRuleOption(id: self, title: "同花五十K 不分大小",
                           custom: "同花五十K 之间不能互压，仍大于杂色五十K。",
                           standard: "同花五十K 按 ♦ < ♣ < ♥ < ♠ 比大小。")
        case .openTeams:
            CardRuleOption(id: self, title: "开局亮明阵营",
                           custom: "发牌时公开标记持有红十的玩家，不展示手牌。",
                           standard: "开局不公开谁持有红十。")
        case .shortGame:
            CardRuleOption(id: self, title: "快速比牌",
                           custom: "全桌行动上限为人数 × 3。跟、加、比、弃均计入，看牌不计。",
                           standard: "全桌行动上限为人数 × 6。跟、加、比、弃均计入，看牌不计。")
        }
    }
}

extension TableSetup {
    mutating func set(_ option: CardRuleset, enabled: Bool) {
        guard game.options.contains(where: { $0.id == option }) else { return }
        if game.variant == .runFast {
            let wings = option == .fullWings ? enabled : rules.includes(.fullWings)
            let last = option == .countLast ? enabled : rules.includes(.countLast)
            rules = wings ? (last ? .fullWingsCountLast : .fullWings) : (last ? .countLast : .standard)
        } else {
            rules = enabled ? option : .standard
        }
    }
}
