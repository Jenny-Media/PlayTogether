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
        case .shangyou: "按出完顺序排名，末游进贡"
        case .fiftyK: "五十 K 炸弹，组队抢分"
        case .redTen: "红十暗中组队"
        case .goldenFlower: "三张牌比大小，仅计分"
        }
    }

    var seatLabel: LocalizedStringKey {
        if range.count == 1 { return "\(seats) 人" }
        return "\(range.lowerBound)–\(range.upperBound) 人"
    }
}

/// Store stable game identifiers in the player's chosen order. A filter never
/// changes a hidden favorite's place when the visible ones are rearranged.
struct CardFavorites {
    private(set) var games: [CardTitle] = []

    init(_ stored: String) {
        for id in stored.split(separator: ",") {
            if let title = CardTitle.all.first(where: { $0.id == id }), !games.contains(title) {
                games.append(title)
            }
        }
    }

    var stored: String { games.map(\.id).joined(separator: ",") }

    func sections(seats: Int?) -> (favorites: [CardTitle], others: [CardTitle]) {
        func matches(_ game: CardTitle) -> Bool { seats.map(game.range.contains) ?? true }
        return (games.filter(matches), CardTitle.all.filter { !games.contains($0) && matches($0) })
    }

    mutating func toggle(_ game: CardTitle) {
        if let index = games.firstIndex(of: game) { games.remove(at: index) }
        else { games.append(game) }
    }

    mutating func move(from offsets: IndexSet, to destination: Int, seats: Int?) {
        var visible = sections(seats: seats).favorites
        let positions = games.indices.filter { visible.contains(games[$0]) }
        visible.move(fromOffsets: offsets, toOffset: destination)
        for (index, game) in zip(positions, visible) { games[index] = game }
    }
}

struct CardGamePicker: View {
    let selected: CardTitle
    let seats: Int
    var resumable: Set<CardTitle> = []
    let select: (CardTitle, Int) -> Void

    @AppStorage("card.favorites", store: CardTestRun.defaults) private var stored = ""
    @Environment(\.dismiss) private var dismiss
    @Environment(\.dynamicTypeSize) private var typeSize
    @State private var seatFilter: Int?
    @State private var editing: EditMode = .inactive

    var body: some View {
        let favorites = CardFavorites(stored)
        let sections = favorites.sections(seats: seatFilter)
        NavigationStack {
            List {
                if !sections.favorites.isEmpty {
                    Section("我的收藏") {
                        ForEach(sections.favorites) { game in row(game, favorite: true) }
                            .onMove { indices, destination in
                                var updated = favorites
                                updated.move(from: indices, to: destination, seats: seatFilter)
                                stored = updated.stored
                            }
                    }
                }
                if !sections.others.isEmpty {
                    Section {
                        ForEach(sections.others) { game in row(game, favorite: false) }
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
            .navigationTitle("选择玩法")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("关闭") { dismiss() }.accessibilityIdentifier("card-picker-close")
                }
                if sections.favorites.count > 1 {
                    ToolbarItem(placement: .primaryAction) {
                        Button {
                            withAnimation { editing = editing.isEditing ? .inactive : .active }
                        } label: {
                            if editing.isEditing { Text("完成") } else { Text("排序") }
                        }
                        .accessibilityIdentifier("card-sort-favorites")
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

    private func row(_ game: CardTitle, favorite: Bool) -> some View {
        HStack(spacing: 6) {
            Button {
                let count = seatFilter ?? (selected == game ? seats : game.seats)
                select(game, count)
                dismiss()
            } label: {
                let layout = typeSize.isAccessibilitySize
                    ? AnyLayout(VStackLayout(alignment: .leading, spacing: 4)) : AnyLayout(HStackLayout(spacing: 8))
                layout {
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
            .accessibilityIdentifier("game-" + game.id)
            .accessibilityAddTraits(selected == game ? .isSelected : [])
            .disabled(editing.isEditing)
            if !editing.isEditing {
                Button {
                    var updated = CardFavorites(stored)
                    updated.toggle(game)
                    withAnimation { stored = updated.stored }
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
