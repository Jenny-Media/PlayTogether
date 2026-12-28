import SwiftUI

extension CardTitle {
    var tagline: LocalizedStringKey {
        switch variant {
        case .landlord: "叫分抢地主，一对二"
        case .runFast: "能管必管，先出完获胜"
        case .guandan: "两副牌，对家组队升级"
        case nil: "方块 3 先出，2 最大"
        case .thirteen: "十三张分三道，比大小"
        case .tractor: "选主扣底，抢分换庄"
        case .shangyou: "按出完牌的先后排名"
        case .fiftyK: "五十 K 炸弹，组队抢分"
        case .redTen: "红十决定阵营"
        case .goldenFlower: "三张牌比大小，仅计分"
        }
    }

    var seatLabel: LocalizedStringKey {
        if range.count == 1 { return "\(seats) 人" }
        return "\(range.lowerBound)–\(range.upperBound) 人"
    }
}

/// Keep the original favorites preference. A game also keeps its place in the
/// full list while starred, so unpinning it restores the player's arrangement.
struct CardGameOrder: Equatable {
    enum Group { case favorites, others }
    private(set) var favorites: [CardTitle]
    private(set) var order: [CardTitle]

    init(favorites: String = "", order: String = "") {
        func decode(_ stored: String) -> [CardTitle] {
            var games: [CardTitle] = []
            for id in stored.split(separator: ",") {
                if let title = CardTitle.all.first(where: { $0.id == id }), !games.contains(title) {
                    games.append(title)
                }
            }
            return games
        }
        self.favorites = decode(favorites)
        let saved = decode(order)
        self.order = saved + CardTitle.all.filter { !saved.contains($0) }
    }

    var storedFavorites: String { favorites.map(\.id).joined(separator: ",") }
    var storedOrder: String { order == CardTitle.all ? "" : order.map(\.id).joined(separator: ",") }

    func sections(seats: Int?) -> (favorites: [CardTitle], others: [CardTitle]) {
        func matches(_ game: CardTitle) -> Bool { seats.map(game.range.contains) ?? true }
        return (favorites.filter(matches), order.filter { !favorites.contains($0) && matches($0) })
    }

    mutating func toggle(_ game: CardTitle) {
        if let index = favorites.firstIndex(of: game) { favorites.remove(at: index) }
        else { favorites.append(game) }
    }

    mutating func move(_ group: Group, from offsets: IndexSet, to destination: Int, seats: Int?) {
        let lists = sections(seats: seats)
        var visible = group == .favorites ? lists.favorites : lists.others
        visible.move(fromOffsets: offsets, toOffset: destination)
        if group == .favorites { Self.replace(visible, in: &favorites) }
        else { Self.replace(visible, in: &order) }
    }

    mutating func reset(seats: Int?) {
        let lists = sections(seats: seats)
        Self.replace(CardTitle.all.filter(lists.favorites.contains), in: &favorites)
        if seats == nil { order = CardTitle.all }
        else { Self.replace(CardTitle.all.filter(lists.others.contains), in: &order) }
    }

    // Refill only the slots occupied by the visible rows, leaving hidden games in place.
    private static func replace(_ visible: [CardTitle], in games: inout [CardTitle]) {
        let positions = games.indices.filter { visible.contains(games[$0]) }
        for (index, game) in zip(positions, visible) { games[index] = game }
    }
}

struct CardGamePicker: View {
    let selected: CardTitle
    let seats: Int
    var resumable: Set<CardTitle> = []
    let select: (CardTitle, Int) -> Void

    @AppStorage("card.favorites", store: CardTestRun.defaults) private var storedFavorites = ""
    @AppStorage("card.gameOrder", store: CardTestRun.defaults) private var storedOrder = ""
    @Environment(\.dismiss) private var dismiss
    @Environment(\.dynamicTypeSize) private var typeSize
    @State private var seatFilter: Int?
    @State private var editing: EditMode = .inactive

    private var arrangement: CardGameOrder {
        CardGameOrder(favorites: storedFavorites, order: storedOrder)
    }

    private func update(_ change: (inout CardGameOrder) -> Void) {
        var updated = arrangement
        change(&updated)
        if storedFavorites != updated.storedFavorites { storedFavorites = updated.storedFavorites }
        if storedOrder != updated.storedOrder { storedOrder = updated.storedOrder }
    }

    var body: some View {
        let sections = arrangement.sections(seats: seatFilter)
        NavigationStack {
            List {
                if !sections.favorites.isEmpty {
                    Section("我的收藏") {
                        ForEach(sections.favorites) { game in
                            row(game, favorite: true).moveDisabled(sections.favorites.count < 2)
                        }
                        .onMove { indices, destination in
                            update { $0.move(.favorites, from: indices, to: destination, seats: seatFilter) }
                        }
                    }
                }
                if !sections.others.isEmpty {
                    Section {
                        ForEach(sections.others) { game in
                            row(game, favorite: false).moveDisabled(sections.others.count < 2)
                        }
                        .onMove { indices, destination in
                            update { $0.move(.others, from: indices, to: destination, seats: seatFilter) }
                        }
                    } header: {
                        if !sections.favorites.isEmpty { Text("其他玩法") }
                        else if seatFilter == nil { Text("全部玩法") }
                        else { Text("可选玩法") }
                    }
                }
            }
            .environment(\.editMode, $editing)
            .safeAreaInset(edge: .top, spacing: 0) {
                VStack(alignment: .leading, spacing: 6) {
                    seatPicker.disabled(editing.isEditing)
                    Text("按总座位数筛选，包含电脑牌友。").font(.footnote).foregroundStyle(.secondary)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, 18).padding(.vertical, 8)
                .background(Color(uiColor: .systemGroupedBackground))
            }
            .safeAreaInset(edge: .bottom, spacing: 0) {
                if editing.isEditing {
                    Button("恢复默认排序") {
                        withAnimation { update { $0.reset(seats: seatFilter) } }
                    }
                    .accessibilityIdentifier("card-reset-order")
                    .frame(maxWidth: .infinity, minHeight: 44)
                    .background(.bar)
                }
            }
            .navigationTitle("选择玩法")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("关闭") { dismiss() }.accessibilityIdentifier("card-picker-close")
                }
                if sections.favorites.count > 1 || sections.others.count > 1 {
                    ToolbarItem(placement: .primaryAction) {
                        Button {
                            withAnimation { editing = editing.isEditing ? .inactive : .active }
                        } label: {
                            if editing.isEditing { Text("完成") } else { Text("排序") }
                        }
                        .accessibilityIdentifier("card-sort-games")
                    }
                }
            }
        }
    }

    @ViewBuilder private var seatPicker: some View {
        if typeSize.isAccessibilitySize {
            Picker("座位数", selection: $seatFilter) {
                Text("全部").tag(nil as Int?)
                ForEach(2...6, id: \.self) { n in Text("\(n) 人").tag(Optional(n)) }
            }
            .accessibilityIdentifier("card-seat-filter")
        } else {
            Picker("座位数", selection: $seatFilter) {
                Text("全部").tag(nil as Int?)
                ForEach(2...6, id: \.self) { n in
                    Text(verbatim: String(n)).accessibilityLabel(Text("\(n) 人")).tag(Optional(n))
                }
            }
            .pickerStyle(.segmented)
            .accessibilityIdentifier("card-seat-filter")
        }
    }

    private func gameLabel(_ game: CardTitle) -> some View {
        let layout = typeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 4)) : AnyLayout(HStackLayout(spacing: 8))
        return layout {
            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 5) {
                    Text(verbatim: game.name).font(.headline)
                    if selected == game {
                        Image(systemName: "checkmark").font(.subheadline.bold())
                            .foregroundStyle(.tint).accessibilityHidden(true)
                    }
                    if resumable.contains(game) {
                        Image(systemName: "clock.arrow.circlepath").font(.footnote)
                            .accessibilityLabel("继续上次的牌局")
                    }
                }
                Text(game.tagline).font(.subheadline).foregroundStyle(.secondary)
            }.frame(maxWidth: .infinity, alignment: .leading)
            Text(game.seatLabel).font(.subheadline.monospacedDigit()).foregroundStyle(.secondary)
                .fixedSize(horizontal: !typeSize.isAccessibilitySize, vertical: true)
        }
        .frame(minHeight: 44)
        .contentShape(Rectangle())
    }

    private func row(_ game: CardTitle, favorite: Bool) -> some View {
        HStack(spacing: 6) {
            if editing.isEditing {
                gameLabel(game)
                    .accessibilityElement(children: .combine)
                    .accessibilityIdentifier("game-" + game.id)
                    .accessibilityAddTraits(selected == game ? .isSelected : [])
            } else {
                Button {
                    let count = seatFilter ?? (selected == game ? seats : game.seats)
                    select(game, count)
                    dismiss()
                } label: {
                    gameLabel(game)
                }
                .accessibilityIdentifier("game-" + game.id)
                .accessibilityAddTraits(selected == game ? .isSelected : [])
                Button {
                    withAnimation { update { $0.toggle(game) } }
                } label: {
                    Image(systemName: favorite ? "star.fill" : "star")
                        .foregroundStyle(favorite ? Color.orange : Color.secondary)
                        .frame(width: 44, height: 44).contentShape(Rectangle())
                }
                .accessibilityLabel(favorite ? Text("取消收藏「\(game.name)」") : Text("收藏「\(game.name)」"))
                .accessibilityAddTraits(favorite ? .isSelected : [])
                .accessibilityIdentifier("favorite-" + game.id)
            }
        }
        .buttonStyle(.plain)
        .padding(.vertical, 3)
        .listRowInsets(EdgeInsets(top: 5, leading: 16, bottom: 5, trailing: 6))
    }
}
