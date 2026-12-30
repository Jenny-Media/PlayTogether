import BigTwoCore
import CardKit
import ChineseCards
#if DEBUG && targetEnvironment(simulator)
@_spi(Testing) import PlayTogetherAccess
@_spi(Testing) import PlayTogetherKit
#else
import PlayTogetherAccess
import PlayTogetherKit
#endif
import PlayTogetherUI
import SwiftUI

@main
struct CardGamesApp: App {
    @State private var access = CardAccess.forApp()

    var body: some Scene {
        WindowGroup {
            GameLanguageHost(.cards) { invitation in
                CardGamesRoot(access: access, initialURL: invitation)
            }
        }
    }
}

/// Use the same isolated host slot across a test's relaunches. Even a
/// practice-only UI test should leave the normal app's preferences alone.
@MainActor
enum CardTestRun {
    static let id: String? = {
        #if DEBUG
        let process = ProcessInfo.processInfo
        if process.arguments.contains("--isolated-practice") {
            return (UUID(uuidString: process.environment["CARDS_HOST_TEST"] ?? "") ?? UUID()).uuidString
        }
        #endif
        return nil
    }()
    // Scope only card preferences. The shared language picker and its host
    // must use the same GameLanguage storage, including its test-language key.
    static let defaults = id.flatMap { UserDefaults(suiteName: "CardGames.UITests." + $0) } ?? .standard
    #if DEBUG && targetEnvironment(simulator)
    static let inspectLanding = id != nil && ProcessInfo.processInfo.arguments.contains("--inspect-landing")
    static let wildcardLead = id != nil && ProcessInfo.processInfo.arguments.contains("--wildcard-lead")
    static let landlordReply = id != nil && ProcessInfo.processInfo.arguments.contains("--landlord-reply")
    static let tractorReply = id != nil && ProcessInfo.processInfo.arguments.contains("--tractor-reply")
    static let shortPad = id != nil && ProcessInfo.processInfo.arguments.contains("--short-ipad")
    static let narrowPad = id != nil && ProcessInfo.processInfo.arguments.contains("--narrow-ipad")
    static func tableSize(_ variant: Variant?) -> CGSize? {
        // 375 × 667 phone, excluding the status bar and table toolbar.
        if id != nil && ProcessInfo.processInfo.arguments.contains("--compact-table") {
            return CGSize(width: 375, height: 597)
        }
        if narrowPad {
            switch variant {
            case .shangyou, .goldenFlower: return CGSize(width: 650, height: 700)
            case .tractor: return CGSize(width: 800, height: 560)
            case nil:
                let width = ProcessInfo.processInfo.arguments.contains("--wider-big-two") ? 900 : 660
                return CGSize(width: width, height: 520)
            default: return CGSize(width: 700, height: 560)
            }
        }
        guard shortPad else { return nil }
        return variant == .shangyou ? CGSize(width: 700, height: 640) : CGSize(width: 1024, height: 580)
    }
    #endif

    static var hostService: String {
        let base = (Bundle.main.bundleIdentifier ?? CardPolicy.productNamespace) + ".host"
        return base + (id.map { ".test." + $0 } ?? "")
    }
}

extension CardAccess {
    static var isolatedHostFixture: Bool {
        #if DEBUG && targetEnvironment(simulator)
        let process = ProcessInfo.processInfo
        return process.arguments.contains("--isolated-practice") && process.arguments.contains("--ui-test-host")
            && UUID(uuidString: process.environment["CARDS_HOST_TEST"] ?? "") != nil
        #else
        return false
        #endif
    }

    func restorePurchases() async {
        #if DEBUG && targetEnvironment(simulator)
        if Self.isolatedHostFixture, ProcessInfo.processInfo.arguments.contains("--ui-test-restore-failure") {
            await simulateFailedRestore(after: .seconds(9))
            return
        }
        #endif
        await restore()
    }

    static func forApp() -> CardAccess {
        #if DEBUG
        if CardTestRun.id != nil {
            let access = CardAccess(defaults: CardTestRun.defaults, keychainService: nil)
            #if targetEnvironment(simulator)
            if isolatedHostFixture {
                let arguments = ProcessInfo.processInfo.arguments
                let trial = arguments.contains("--ui-test-trial")
                let unverified = arguments.contains("--ui-test-unverified-lifetime")
                access.simulateEntitlements(trial ? .init(trialStart: Date()) : .init(lifetime: !unverified),
                                            trialHistory: nil, simulateCacheFailure: arguments.contains("--ui-test-cache-failure"),
                                            lifetimeUnverified: unverified)
            }
            #endif
            return access
        }
        #endif
        return CardAccess()
    }

    enum Practice {
        case fresh, saved(CardMatch), unreadable
        var resuming: Bool {
            if case .saved = self { return true }
            return false
        }
    }

    var practice: Practice { practice(for: CardTitle()) }

    func practice(for game: CardTitle) -> Practice {
        guard let data = archive.saves[game.id] else { return .fresh }
        guard let match = try? JSONDecoder().decode(CardMatch.self, from: data),
              match.humanCount == 1, match.setup.game == game else { return .unreadable }
        return match.turn == .finished ? .fresh : .saved(match)
    }
}

extension CardPosition {
    @MainActor
    func isLive(in room: CardSession?) -> Bool {
        guard let room else { return seat != nil }
        return LiveTableDisplay.liveRoom(room.snapshot?.phase, room.status)
    }
}

private enum Mode { case home, nearby, practice, recovery }

struct CardGamesRoot: View {
    let access: CardAccess
    var initialURL: URL? = nil
    @State private var mode = Mode.home
    @State private var feedback = CardFeedback()
    @State private var lastLive = FeedbackState.silent
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @State private var selected = CardTitle()
    @State private var seats = 4
    @State private var rulesGame: TableSetup?
    @State private var hostSave = CardHostSave()
    @AppStorage("card.lastGame", store: CardTestRun.defaults) private var lastGame = "big-two"
    @AppStorage("card.lastSeats", store: CardTestRun.defaults) private var lastSeats = 0
    @AppStorage(CardNickname.storageKey, store: CardTestRun.defaults) private var nickname = ""
    @State private var local: CardMatch?
    @State private var session = CardSession.forCards(recovery: .keychain(
        service: CardTestRun.hostService,
        rulesVersion: "1"))
    @State private var invitation: UUID?
    @State private var queued: UUID?
    @State private var preview: CardInvitation?
    @State private var purchase = false
    private var showRules: Bool { rulesGame != nil }
    @State private var confirmLeave = false
    @State private var replacePractice = false
    @State private var failure: LocalizedStringKey?
    @State private var pending: MoveWindow<BigTwoMove, ComputerTurn>?
    @Environment(\.scenePhase) private var phase
    @Environment(\.colorScheme) private var scheme

    private var hostedTest: Bool {
        #if DEBUG
        ProcessInfo.processInfo.environment["XCTestConfigurationFilePath"] != nil
        #else
        false
        #endif
    }

    private var online: Bool { mode == .nearby }
    private var position: CardPosition? {
        if online { return session.snapshot?.game }
        return mode == .practice ? local?.view(for: 0) : nil
    }

    private func feedbackState(for position: CardPosition?) -> FeedbackState {
        guard phase == .active, !showRules, !confirmLeave, preview == nil else { return .silent }
        if online {
            guard session.isHost || session.status == .joined, let snapshot = session.snapshot else { return .silent }
            if snapshot.phase == .lobby { return .lobby(snapshot.roomID) }
            guard snapshot.phase != .paused, let game = snapshot.game else { return .silent }
            return .playing(snapshot.roomID, FeedbackFrame(game))
        }
        guard let position else { return .silent }
        return .playing(nil, FeedbackFrame(position))
    }

    private var ready: Bool {
        guard phase == .active, pending == nil, !confirmLeave, preview == nil, !showRules else { return false }
        return !online || (session.snapshot?.phase == .playing &&
            (session.isHost || session.status == .joined) && !session.pendingAction)
    }

    private var names: [String] {
        if online, let snapshot = session.snapshot {
            let roster = snapshot.resultSeats ?? snapshot.seats
            return CardNickname.labels(for: roster, viewer: snapshot.viewer, humanCount: snapshot.game?.humanCount)
        }
        return [GameLanguage.text("你")] + (1..<(local?.seatCount ?? 4)).map { GameLanguage.text("电脑 \($0)") }
    }

    private var content: some View {
        let position = self.position
        let state = feedbackState(for: position)
        return ZStack {
            Color(uiColor: .systemGroupedBackground).ignoresSafeArea()
            if let position {
                table(position, state: state)
                    .modifier(LiveTableDisplay(playing: position.isLive(in: online ? session : nil)))
            } else if mode == .recovery {
                NavigationStack {
                    List {
                        if hostSave.needsReview {
                            CardHostRestore(session: session, state: $hostSave, authorizeHost: authorize,
                                            resumed: { mode = .nearby }, discarded: { mode = .home })
                        } else {
                            Button("创建房间", action: create)
                        }
                    }
                    .navigationTitle("上次创建的牌局")
                    .toolbar {
                        ToolbarItem(placement: .cancellationAction) {
                            Button("返回") { mode = .home; refreshSave() }
                        }
                    }
                }
            } else if online {
                CardLobby(session: session, invitation: $invitation, preferred: selected, authorize: authorize,
                          exit: leave, rules: { rulesGame = $0 })
                    #if DEBUG && targetEnvironment(simulator)
                    .frame(maxWidth: CardTestRun.shortPad && session.snapshot != nil ? 800 : nil,
                           maxHeight: CardTestRun.shortPad && session.snapshot != nil ? 600 : nil)
                    #endif
            } else {
                CardHome(selected: $selected, seats: $seats, access: access, create: create,
                         resumeHost: hostSave.needsReview ? { refreshSave(); mode = .recovery } : nil,
                         resuming: access.practice(for: selected).resuming,
                         nearby: browse,
                         practice: start,
                         purchase: { purchase = true },
                         rules: {
                             if case .saved(let game) = access.practice(for: selected) { rulesGame = game.setup }
                             else { rulesGame = selected.practiceSetup(seats: seats) }
                         })
            }
        }
        .onChange(of: state, initial: true) { old, new in
            if new.landing(after: old, reduced: reduceMotion) == nil { lastLive = new }
            if new == .silent { feedback.stop() }
            else if new != old { feedback.transition(new.cues(after: old)) }
        }
        .onChange(of: reduceMotion) { lastLive = state }
        .onDisappear { feedback.stop() }
    }

    private var presentedContent: some View {
        content.tint(scheme == .dark ? .mint : Color.tableGreen)
        .sheet(isPresented: $purchase, onDismiss: presentInvitation) { CardPurchaseView(access: access) }
        .sheet(item: $rulesGame, onDismiss: presentInvitation) { setup in
            CardRules(setup: setup, practice: mode == .home && !access.practice(for: setup.game).resuming)
        }
        #if DEBUG && targetEnvironment(simulator)
        .onChange(of: showRules) {
            // Closing the rules lets the UI test trigger each edit without timers.
            if !showRules, refreshPreview, session.status == .browsing, let testHost {
                changeLoopbackRules()
                _ = session.discoverLoopback(testHost)
            }
        }
        #endif
        .onChange(of: session.snapshot?.lobbyTitle) {
            if online { rulesGame = nil }
        }
        .onChange(of: session.rooms.first(where: { $0.id == invitation })?.cardSetup) {
            if online && invitation != nil { rulesGame = nil }
        }
        .sheet(item: $preview) { item in
            CardInvitePreview(id: item.id, endsRoom: session.isHost) {
                guard item.id == preview?.id, session.snapshot?.roomID != item.id else { return }
                open(item.id)
            }
            .id(item.id)
            .presentationDetents([.medium, .large])
        }
        .alert("无法读取陪练存档", isPresented: $replacePractice) {
            Button("开始新牌局", role: .destructive) { newPractice() }
            Button("取消", role: .cancel) {}
        } message: {
            Text("新牌局会替换原存档，并按当前方案计入陪练次数。")
        }
        .alert("离开牌局？", isPresented: $confirmLeave) {
            Button("离开", role: .destructive, action: leave)
            Button("取消", role: .cancel) {}
        } message: {
            if session.isHost { Text("离开会结束所有人的牌局。") }
            else { Text("离开后你的座位可能被替换。") }
        }
        .alert("操作未完成", isPresented: Binding(get: { failure != nil }, set: { if !$0 { failure = nil } })) {
            Button("关闭") { failure = nil }
        } message: {
            if let failure { Text(failure) }
        }
    }

    var body: some View {
        presentedContent.task {
            if !hostedTest { CardNickname.prepareStoredName(in: CardTestRun.defaults) }
            if let last = CardTitle.all.first(where: { $0.id == lastGame }) {
                selected = last
                seats = last.range.contains(lastSeats) ? lastSeats : last.seats
            }
            refreshSave()
            if !hostedTest && !CardAccess.isolatedHostFixture { await access.start() }
        }
        .onChange(of: selected) { lastGame = selected.id; lastSeats = seats }
        .onChange(of: seats) { lastSeats = seats }
        .onChange(of: session.hostRoom?.game.setup) { _, setup in
            if let setup { selected = setup.game; seats = setup.seats }
        }
        .onChange(of: phase) {
            if phase == .active {
                session.foreground()
                access.refreshClock()
                if mode == .home || mode == .recovery { refreshSave() }
                if !hostedTest && !CardAccess.isolatedHostFixture { Task { await access.refreshEntitlements() } }
            } else if phase == .background {
                session.background()
            }
            if phase != .active { pending = nil }
        }
        .onChange(of: session.snapshot?.revision) { if online { pending = nil } }
        .onChange(of: session.status) {
            if online && !session.isHost && session.status != .joined { pending = nil }
            #if DEBUG && targetEnvironment(simulator)
            if session.status == .joined && !refreshPreview { changeLoopbackRules() }
            #endif
        }
        .onChange(of: access.busy) { if !access.busy { presentInvitation() } }
        .onChange(of: initialURL, initial: true) { _, url in
            guard let url, let id = CardInvite.id(from: url), id != session.snapshot?.roomID else { return }
            queued = id
            presentInvitation()
        }
        .onOpenURL { url in
            guard let id = CardInvite.id(from: url), session.snapshot?.roomID != id else { return }
            queued = id
            presentInvitation()
        }
    }

    private func table(_ position: CardPosition, state: FeedbackState) -> some View {
        let landing = state.landing(after: lastLive, reduced: reduceMotion)
        #if DEBUG && targetEnvironment(simulator)
        let testSize = CardTestRun.tableSize(position.game.variant)
        #endif
        return VStack(spacing: 6) {
            let bar = HStack {
                Button {
                    pending = nil
                    if online && position.seat != nil { confirmLeave = true }
                    else { leave() }
                } label: { Label("返回", systemImage: "chevron.left") }
                    .accessibilityIdentifier("card-leave")
                Spacer()
                if let pending {
                    QuickUndoButton(pending) {
                        guard self.pending?.id == pending.id else { return }
                        self.pending = nil
                    }
                } else {
                    Text(verbatim: position.game.name).font(.headline)
                }
                Spacer()
                Button { rulesGame = position.setup } label: {
                    Label("玩法", systemImage: "questionmark.circle")
                }
                .accessibilityIdentifier("card-rules")
                .disabled(pending != nil)
            }
            ViewThatFits(in: .horizontal) {
                bar
                bar.labelStyle(.iconOnly)
            }
            .frame(minHeight: 44).padding(.horizontal)
            if online {
                connection
            }
            if let view = position.visible {
                BigTwoTable(view: view, priorScores: landing?.bigTwoScores, names: names,
                            canPlay: ready && view.canAct, pending: pending?.play) { move in
                    guard ready && view.canAct, self.position == position, let currentTurn else { return }
                    switch move {
                    case .play(let cards): guard view.canPlay(cards) else { return }
                    case .pass: guard view.canPass else { return }
                    }
                    pending = MoveWindow(move, context: currentTurn,
                                         duration: UIAccessibility.isVoiceOverRunning ? .seconds(5) : .milliseconds(2_500))
                }
                #if DEBUG && targetEnvironment(simulator)
                .frame(maxWidth: testSize?.width, maxHeight: testSize?.height)
                #endif
            } else if let player = position.player {
                FamilyTable(player: player, names: names, ready: ready, priorTable: landing?.table) { move in
                    guard ready, self.position == position, player.accepts(move) else { return }
                    submit(.action(move))
                }
                #if DEBUG && targetEnvironment(simulator)
                .frame(maxWidth: testSize?.width, maxHeight: testSize?.height)
                #endif
            }
            if position.seat == nil && landing == nil {
                if !online || session.isHost {
                    Button("下一局", action: rematch)
                        .buttonStyle(.borderedProminent).controlSize(.large)
                        .accessibilityIdentifier("card-rematch")
                } else { Text("等待房主发牌").foregroundStyle(.secondary) }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background { TableFelt() }
        .environment(\.cardFeedback, feedback)
        .environment(\.cardRoomRevision, online ? session.snapshot?.revision : nil)
        .preferredColorScheme(.dark)
        .task(id: landing) {
            // Only defer the score layout. The committed game is already saved.
            guard landing != nil else { return }
            do {
                #if DEBUG && targetEnvironment(simulator)
                // Give XCUITest time to query the intermediate layout without racing the animation.
                if CardTestRun.inspectLanding { try await Task.sleep(for: .seconds(4)) }
                #endif
                try await PlayedCards.waitForScoreboard()
                lastLive = state
            } catch { return }
        }
        .task(id: botJob) { await playComputer() }
        .task(id: pending?.id) {
            guard let saved = pending else { return }
            do { try await Task.sleep(until: saved.deadline, clock: .continuous) } catch { return }
            guard !Task.isCancelled, let move = MoveWindow.takeDue(&pending, id: saved.id, context: currentTurn),
                  ready, self.position?.canAct == true else { return }
            submit(CardMove(move))
        }
    }

    @ViewBuilder private var connection: some View {
        if session.canRetry || session.status == .reconnecting {
            if session.error == .checkpointFailed {
                Text("存档不可用。请解锁设备并重试。")
            }
            NearbyReconnectControls(session: session, labels: cardLobbyLabel)
            if session.isHost, session.error == .unavailable, session.snapshot?.phase == .paused,
               !session.replacementRequests.isEmpty {
                VacancyControls(session: session)
            }
        } else if session.snapshot?.phase == .paused {
            Text("牌局暂停，等待牌友返回。")
            if session.isHost { VacancyControls(session: session) }
        } else if session.pendingAction {
            Text("正在确认出牌…")
        } else if session.error == .moveRejected {
            Text("出牌未生效，请重试。")
        }
    }

    private struct ComputerTurn: Equatable {
        let room: UUID?
        let revision: Int
        let hand: Int
        let move: Int
        let seat: Int
    }

    private var currentTurn: ComputerTurn? {
        guard let position, let seat = position.seat else { return nil }
        return ComputerTurn(room: session.snapshot?.roomID, revision: session.snapshot?.revision ?? 0,
                            hand: position.handNumber, move: position.moveCount, seat: seat)
    }

    private var botJob: ComputerTurn? {
        guard ready, !online || session.isHost, let position,
              let turn = currentTurn, turn.seat >= position.humanCount else { return nil }
        return turn
    }

    private func playComputer() async {
        guard let job = botJob, let match = online ? session.hostRoom?.game : local else { return }
        #if DEBUG && targetEnvironment(simulator)
        // Keep the declared lead on screen until the UI test has inspected it.
        if !online && CardTestRun.wildcardLead && match.deal?.table.variant == .guandan { return }
        #endif
        let hand = match.view(for: job.seat)
        do { try await Task.sleep(for: .milliseconds(440)) } catch { return }
        let move = await Task.detached(priority: .userInitiated) { hand.computerMove() }.value
        guard !Task.isCancelled, job == botJob, let move else { return }
        if online {
            do { try session.submitCardComputer(move, at: job.seat, revision: job.revision) }
            catch { failure = "出牌未生效，请重试。" }
        } else {
            submit(move)
        }
    }

    private func submit(_ move: CardMove) {
        do {
            if online {
                try session.submit(move)
            } else if var match = local, case .player(let seat) = match.turn {
                try match.apply(move, by: seat)
                guard access.commitPractice(key: match.setup.game.id, save: try JSONEncoder().encode(match), starting: false)
                else { failure = "存档不可用。请解锁设备并重试。"; return }
                local = match
            }
        } catch { failure = "出牌未生效，请重试。" }
    }

    private func start() {
        switch access.practice(for: selected) {
        case .saved(let saved):
            local = saved
            mode = .practice
        case .fresh:
            #if DEBUG
            let args = ProcessInfo.processInfo.arguments
            if selected.variant == .runFast, CardTestRun.id != nil, args.contains("--run-fast-finish") {
                do {
                    var deal = try Deal(.runFast, seats: 3, seed: 0)
                    for _ in 0..<28 {
                        let actor = deal.table.turn
                        guard let move = deal.view(for: actor).suggestion() else { return }
                        try deal.apply(move, by: actor)
                    }
                    begin(CardMatch(practice: deal))
                } catch { failure = "出牌未生效，请重试。" }
                return
            }
            if selected.variant == nil, args.contains("--isolated-practice"), args.contains("--opening-pair") {
                begin(CardMatch(practiceSeed: 6))
                return
            }
            #endif
            newPractice()
        case .unreadable: replacePractice = true
        }
    }

    private func newPractice() {
        do {
            #if DEBUG && targetEnvironment(simulator)
            if CardTestRun.narrowPad, let variant = selected.variant, variant == .guandan || variant == .tractor {
                begin(try CardMatch(fourPlayerPractice: variant, seed: 128))
                return
            }
            if CardTestRun.narrowPad, selected.variant == .runFast {
                // Computer 1 has two cards left, with a short table and text-only counts.
                var deal = try Deal(.runFast, seats: 3, seed: 3)
                for _ in 0..<18 {
                    let seat = deal.table.turn
                    guard let move = deal.view(for: seat).suggestion() else { throw CardError.invalidDeal }
                    try deal.apply(move, by: seat)
                }
                begin(CardMatch(practice: deal))
                return
            }
            if CardTestRun.shortPad, selected.variant == .fiftyK {
                // Retain a pair and its new-lead caption alongside the turn prompt.
                var deal = try Deal(.fiftyK, seats: 4, seed: 128)
                let player = deal.view(for: 0)
                let pairs = player.hand.flatMap { first in player.hand.map { [first, $0] } }
                guard let pair = pairs.first(where: { $0[0] != $0[1] && player.accepts(.play($0)) }) else {
                    throw CardError.invalidDeal
                }
                try deal.apply(.play(pair), by: 0)
                for seat in 1...3 { try deal.apply(.pass, by: seat) }
                begin(CardMatch(practice: deal))
                return
            }
            if CardTestRun.inspectLanding, selected.variant == nil || selected.variant == .tractor {
                var match = try selected.variant == nil ? CardMatch(practiceSeed: 6)
                    : CardMatch(fourPlayerPractice: .tractor, seed: 274)
                // Stop one move before the computer wins. The normal bot task plays the last card.
                for _ in 0..<(selected.variant == nil ? 53 : 77) {
                    guard case .player(let seat) = match.turn else { throw CardError.invalidDeal }
                    let position = match.view(for: seat)
                    let move: CardMove? = position.player?.table.stage == .trump
                        ? .action(.chooseTrump(2)) : position.computerMove()
                    guard let move else { throw CardError.invalidDeal }
                    try match.apply(move, by: seat)
                }
                begin(match)
                return
            }
            if selected.variant == .guandan, CardTestRun.wildcardLead {
                begin(try CardMatch(fourPlayerPractice: .guandan, seed: 2738))
                return
            }
            if selected.variant == .tractor, CardTestRun.tractorReply {
                begin(try CardMatch(fourPlayerPractice: .tractor, seed: 274))
                return
            }
            if selected.variant == .landlord, CardTestRun.landlordReply {
                begin(try CardMatch(landlordReplySeed: 8))
                return
            }
            #endif
            begin(try CardMatch(setup: selected.practiceSetup(seats: seats)))
        } catch { failure = "无法开始下一局，请确认所有人已连接。" }
    }

    private func refreshSave() {
        hostSave.refresh(session)
    }

    private func browse() {
        #if DEBUG && targetEnvironment(simulator)
        if CardAccess.isolatedHostFixture, ProcessInfo.processInfo.arguments.contains("--ui-test-invite") {
            Task {
                do { try await previewLoopbackRoom() }
                catch { assertionFailure("Loopback fixture failed: \(error)") }
            }
            return
        }
        #endif
        mode = .nearby
    }

    #if DEBUG && targetEnvironment(simulator)
    // Drive the real guest UI and transport without advertising a test table on the LAN.
    @State private var testHost: CardSession?
    private var refreshPreview: Bool { ProcessInfo.processInfo.arguments.contains("--ui-test-refresh-preview") }
    private func previewLoopbackRoom() async throws {
        let host = CardSession.forCards()
        let tractor = ProcessInfo.processInfo.arguments.contains("--ui-test-tractor")
        var setup = CardTitle(tractor ? .tractor : .runFast).standardRoom
        setup.rules = tractor ? .flatBottom : (refreshPreview ? .fullWings : .fullWingsCountLast)
        let room = try CardMatch.room(host: "Lin", setup: setup, computerName: "CPU")
        try host.host(room, name: "Lin", advertise: false)
        testHost = host
        for _ in 0..<100 {
            if session.discoverLoopback(host) { break }
            try await Task.sleep(for: .milliseconds(50))
        }
        mode = .nearby
    }

    private func changeLoopbackRules() {
        guard let testHost, let room = testHost.hostRoom, room.game.setup.game.variant == .runFast else { return }
        var setup = room.game.setup
        setup.rules = setup.rules == .countLast ? .fullWings : .countLast
        try? testHost.configureFixedLobby(CardMatch(setup: setup), expected: room, computers: [])
    }
    #endif

    private func create() {
        refreshSave()
        if hostSave.needsReview { mode = .recovery; return }
        guard authorize() else { return }
        let name = CardNickname.clean(nickname)
        do {
            let setup = TableSetup(game: selected, seats: seats, people: seats)
            let room = try CardMatch.room(host: name, setup: setup, computerName: GameLanguage.text("电脑"))
            try session.host(room, name: name, advertise: !CardAccess.isolatedHostFixture)
            mode = .nearby
        } catch NearbyRoomError.checkpointExists {
            refreshSave()
            mode = .recovery
        } catch NearbyRoomError.checkpointFailed {
            failure = "存档不可用。请解锁设备并重试。"
        } catch { failure = "无法创建牌局，请检查本地网络权限。" }
    }

    private func begin(_ match: CardMatch) {
        guard let save = try? JSONEncoder().encode(match) else { failure = "存档不可用。请解锁设备并重试。"; return }
        guard access.commitPractice(key: match.setup.game.id, save: save, starting: true) else {
            if access.remainingPractice == 0 { purchase = true }
            else { failure = "存档不可用。请解锁设备并重试。" }
            return
        }
        // Resuming a saved game bypasses begin. Rematches use feedbackState.
        if mode != .practice && phase == .active { feedback.send(.deal) }
        local = match
        mode = .practice
    }

    private func rematch() {
        do {
            if online, let room = session.hostRoom {
                guard authorize() else { return }
                try session.rematch(game: room.game.nextRound())
            } else if !online, let local {
                begin(try local.nextRound())
            }
        } catch { failure = "无法开始下一局，请确认所有人已连接。" }
    }

    private func authorize() -> Bool {
        guard access.authorizeHosting() else { purchase = true; return false }
        return true
    }

    private func leave() {
        pending = nil
        guard session.leave() else { failure = "存档不可用。请解锁设备并重试。"; return }
        #if DEBUG && targetEnvironment(simulator)
        testHost?.leave()
        testHost = nil
        #endif
        invitation = nil
        local = nil
        mode = .home
        refreshSave()
    }

    private func presentInvitation() {
        guard let id = queued, !access.busy else { return }
        pending = nil
        if purchase { purchase = false; return }
        if showRules { rulesGame = nil; return }
        confirmLeave = false
        replacePractice = false
        queued = nil
        if mode == .home || (online && session.status == .browsing) { open(id) }
        else { preview = CardInvitation(id: id) }
    }

    private func open(_ id: UUID) {
        pending = nil
        guard session.leave() else { failure = "存档不可用。请解锁设备并重试。"; return }
        invitation = id
        local = nil
        mode = .nearby
        session.browse()
    }
}
