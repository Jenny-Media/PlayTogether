import CardKit
import PlayTogetherKit
import PlayTogetherUI
import SwiftUI

extension NearbyService.Advertisement {
    var cardSetup: TableSetup {
        TableSetup(advertisement: record["game"] ?? "") ?? TableSetup(people: 4)
    }
}

// Discovery may refresh the endpoint or seat availability without changing the rules.
private struct CardPreview: Equatable, Identifiable {
    let id: UUID
    let hostKey: Data
    let setup: TableSetup

    init(_ room: NearbyService.Advertisement) {
        id = room.id
        hostKey = room.publicKey
        setup = room.cardSetup
    }
}

struct CardLobby: View {
    let session: CardSession
    @Binding var invitation: UUID?
    let preferred: CardTitle
    let authorize: @MainActor () -> Bool
    let exit: () -> Void
    let rules: (TableSetup) -> Void
    @AppStorage(CardNickname.storageKey, store: CardTestRun.defaults) private var nickname = ""
    @State private var joining: TableSetup?
    @State private var previewed: CardPreview?
    @State private var refreshed: UUID?
    @State private var review: CardPreview?
    @State private var joinFailed = false
    @State private var edit: TableSetup?
    @State private var confirm = false
    @Environment(\.dynamicTypeSize) private var textSize

    private var offered: NearbyService.Advertisement? {
        session.rooms.first(where: { $0.id == invitation })
    }

    private var active: TableSetup? {
        if let id = session.snapshot?.lobbyTitle { return TableSetup(advertisement: id) }
        if let offered { return offered.cardSetup }
        return session.status == .connecting || session.status == .awaitingApproval ? joining : nil
    }

    var body: some View {
        let labels = CardNickname.labels(for: session.snapshot?.seats ?? [], humanCount: active?.people)
        NavigationStack {
            GeometryReader { proxy in
                if let pad = PadTableLayout(size: proxy.size, isPad: UIDevice.current.userInterfaceIdiom == .pad,
                                            textSize: textSize),
                   let active, let snapshot = session.snapshot, snapshot.phase == .lobby,
                   session.status == .hosting || session.status == .joined,
                   session.error == nil, session.replacementRequests.isEmpty,
                   !snapshot.seats.contains(where: { $0.status == .disconnected }) {
                    PadCardLobby(session: session, snapshot: snapshot, setup: active, names: labels, pad: pad,
                                 authorize: authorize, edit: { edit = active }, rules: { rules(active) }) {
                        changes(active, labels: labels)
                    }
                } else {
                    standardLobby(labels: labels)
                }
            }
            .navigationTitle(session.snapshot == nil ? "加入房间" : "附近牌局")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button("返回") { if session.isHost { confirm = true } else { exit() } }
                        .accessibilityIdentifier("card-leave-lobby")
                }
            }
            .confirmationDialog("离开会结束所有人的牌局。", isPresented: $confirm, titleVisibility: .visible) {
                Button("离开", role: .destructive, action: exit)
                Button("取消", role: .cancel) {}
            }
        }
        .onChange(of: session.rejectedRoomID, initial: true) {
            guard let id = session.rejectedRoomID else { return }
            joining = nil
            refreshed = id
            invitation = id
            session.browse()
        }
        .onChange(of: offered.map(CardPreview.init), initial: true) { _, current in
            // Never replace the settings under the confirmation button. A second
            // edit needs another review, even if it restores the original preset.
            review = nil
            guard let current else { return }
            if previewed?.id == current.id && previewed != current { refreshed = current.id }
            previewed = current
        }
        .onChange(of: invitation) {
            if invitation == nil { previewed = nil; refreshed = nil }
        }
        .sheet(item: $review) { preview in
            NavigationStack {
                List {
                    Section {
                        Text("请重新查看房间设置后再加入。")
                        Text(preview.setup.summary).font(.headline)
                        Text(preview.setup.overview)
                        CardRuleChanges(setup: preview.setup, includeDefaults: true)
                    }
                    Section {
                        Button("确认并加入") {
                            do { try connect(preview) }
                            catch { joinFailed = true }
                        }
                        .accessibilityIdentifier("card-confirm-join")
                        if joinFailed { Text(cardLobbyLabel(.joinFailed)).foregroundStyle(.red) }
                    }
                }
                .navigationTitle("加入房间").navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) { Button("取消") { review = nil } }
                }
            }
        }
        .sheet(item: $edit) { setup in
            CardRoomEditor(session: session, setup: setup)
        }
    }

    // Keep the shared recovery UI for offline seats, replacements and network failures.
    private func standardLobby(labels: [String]) -> some View {
        NearbyLobby(session: session, nickname: $nickname, invitation: $invitation,
                    labels: cardLobbyLabel, inviteURL: { URL(string: CardInvite.url(for: $0)) },
                    parseInvite: CardInvite.id, roomDetails: { $0.cardSetup.listing },
                    nicknameEditorID: "card-nickname", previewBeforeJoining: true, inviteFirst: true, seatLabels: labels,
                    host: nil, authorizeStart: authorize, join: join) {
            if let active {
                Section {
                    if let invitation, refreshed == invitation {
                        Text("请重新查看房间设置后再加入。").foregroundStyle(.secondary)
                    }
                    Label(active.summary, systemImage: "suit.spade.fill").font(.headline)
                    Text(active.overview).font(.subheadline)
                    changes(active, labels: labels)
                    if session.hostRoom?.canConfigureFixedLobby == true {
                        Button("更换玩法与人数") { edit = active }
                            .accessibilityIdentifier("card-edit-room")
                    }
                    Button("查看玩法与计分") { rules(active) }.accessibilityIdentifier("card-lobby-rules")
                }
            } else if invitation == nil && session.status == .browsing {
                Section {
                    Text("加入和重新连接免费。部分玩法会在结算时亮牌。").font(.footnote)
                    Button("查看玩法与计分") { rules(preferred.standardRoom) }.accessibilityIdentifier("card-lobby-rules")
                }
            }
        }
    }

    @ViewBuilder private func changes(_ active: TableSetup, labels: [String]) -> some View {
        if let snapshot = session.snapshot, let review = snapshot.ruleReview {
            if review.seats.contains(snapshot.viewer) {
                Text("房主更改了玩法或规则").font(.headline)
                CardRuleChanges(setup: active, includeDefaults: true)
                Button("确认新规则") { try? session.confirmRules(review.id) }
                    .disabled(session.status != .joined)
                    .accessibilityIdentifier("card-confirm-rules")
            } else {
                CardRuleChanges(setup: active)
                let names = zip(snapshot.seats, labels).compactMap { seat, label in
                    review.seats.contains(seat.id) ? label : nil
                }.formatted(.list(type: .and))
                Text("等待确认规则 · \(names)").foregroundStyle(.secondary)
            }
        } else {
            CardRuleChanges(setup: active)
        }
    }

    private func join(_ room: NearbyService.Advertisement) throws {
        guard let offered else { throw NearbyRoomError.unavailable }
        let latest = CardPreview(offered)
        guard previewed == latest, CardPreview(room) == latest, refreshed != room.id else {
            joinFailed = false
            review = latest
            return
        }
        try connect(latest)
    }

    private func connect(_ preview: CardPreview) throws {
        guard session.status == .browsing, let room = offered, room.admission != .full,
              CardPreview(room) == preview else { throw NearbyRoomError.unavailable }
        let token = try CardReservation.token(for: room)
        try session.join(room, name: CardNickname.clean(nickname), token: token)
        joining = room.cardSetup
        review = nil
        invitation = nil
    }
}

private struct CardRoomEditor: View {
    let session: CardSession
    @State var setup: TableSetup
    @State private var choosing = false
    @State private var failed = false
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Button { choosing = true } label: {
                        LabeledContent("玩法") {
                            Text(verbatim: setup.game.name)
                            Image(systemName: "chevron.up.chevron.down").font(.footnote)
                        }
                    }
                    .accessibilityIdentifier("room-game")
                    .sheet(isPresented: $choosing) {
                        CardGamePicker(selected: setup.game, seats: setup.seats) { game, count in
                            if game != setup.game {
                                setup = TableSetup(game: game, seats: count, people: count)
                            } else {
                                setup.seats = count
                                setup.people = min(setup.people, count)
                            }
                        }
                    }
                    Text(setup.overview).font(.subheadline)
                }
                Section {
                    if setup.game.range.count > 1 {
                        Stepper(GameLanguage.text("座位数") + " · \(setup.seats)", value: $setup.seats, in: setup.game.range)
                            .onChange(of: setup.seats) { setup.people = min(setup.people, setup.seats) }
                    }
                    Picker("真人数量", selection: $setup.people) {
                        ForEach(2...setup.seats, id: \.self) { n in Text("\(n) 人").tag(n) }
                    }.pickerStyle(.segmented).accessibilityIdentifier("card-people")
                    Text(setup.summary)
                    if failed { Text("请保留已加入的座位，并确认牌友支持此玩法。").foregroundStyle(.red) }
                }
                CardRuleEditor(setup: $setup)
            }
            .navigationTitle("card.room.editor.title").navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("取消") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("确定", action: update).accessibilityIdentifier("card-apply-room")
                }
            }
        }
    }

    private func update() {
        guard let room = session.hostRoom else { failed = true; return }
        if setup == room.game.setup { dismiss(); return }
        do {
            let next = try CardMatch(setup: setup)
            let bots = (0..<(setup.seats - setup.people)).map { GameLanguage.text("电脑 \($0 + 1)") }
            try session.configureFixedLobby(next, expected: room, computers: bots)
            dismiss()
        } catch { failed = true }
    }
}

struct CardRuleChanges: View {
    let setup: TableSetup
    var includeDefaults = false

    var body: some View {
        if setup.rules != .standard || includeDefaults {
            VStack(alignment: .leading, spacing: 6) {
                if setup.rules == .standard {
                    Label("标准规则", systemImage: "checklist").font(.subheadline.bold())
                } else {
                    Label("自定义规则", systemImage: "slider.horizontal.3")
                        .font(.subheadline.bold()).foregroundStyle(.tint)
                        .accessibilityIdentifier("card-custom")
                }
                ForEach(setup.game.options) { option in
                    if setup.rules.includes(option.id) {
                        Text(option.custom).accessibilityIdentifier("change-" + option.id.rawValue)
                    } else if includeDefaults {
                        Text(option.standard).accessibilityIdentifier("standard-" + option.id.rawValue)
                    }
                }
            }
            .font(.subheadline).fixedSize(horizontal: false, vertical: true)
        }
    }
}

struct CardRuleEditor: View {
    @Binding var setup: TableSetup
    var practice = false

    var body: some View {
        Section {
            ForEach(setup.game.options) { option in
                Toggle(isOn: Binding(get: { setup.rules.includes(option.id) },
                                     set: { setup.set(option.id, enabled: $0) })) {
                    VStack(alignment: .leading, spacing: 4) {
                        Text(option.title)
                        Text(setup.rules.includes(option.id) ? option.custom : option.standard)
                            .font(.footnote).foregroundStyle(.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
                .accessibilityIdentifier("rule-" + option.id.rawValue)
            }
            if setup.rules != .standard {
                Button("恢复标准规则") { setup.rules = .standard }.accessibilityIdentifier("card-reset-rules")
            }
        } header: {
            if practice { Text("陪练规则") } else { Text("自定义规则") }
        } footer: {
            if practice { Text("仅用于新的陪练牌局。创建房间仍使用标准规则。") }
        }
    }
}
