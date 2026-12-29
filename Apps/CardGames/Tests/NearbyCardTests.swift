import BigTwoCore
import CardKit
import ChineseCards
import Foundation
@testable import PlayTogetherKit
import PlayTogetherUI
import XCTest
@testable import CardGames

final class NearbyCardTests: XCTestCase {
    func testCardPickerOrderAndSeatFiltersCoverEveryGameExactlyOnce() {
        let all = CardTitle.all
        XCTAssertEqual(all.prefix(4).map(\.id), ["landlord", "runFast", "guandan", "big-two"])
        XCTAssertEqual(all.count, Variant.allCases.count + 1)
        XCTAssertEqual(Set(all), Set(Variant.allCases.map { CardTitle($0) } + [CardTitle()]))
        let favorites = CardGameOrder(favorites: "runFast,goldenFlower,big-two")
        for seats in 2...6 {
            let lists = favorites.sections(seats: seats)
            let visible = lists.favorites + lists.others
            let supported = all.filter { $0.range.contains(seats) }
            XCTAssertFalse(visible.isEmpty)
            XCTAssertEqual(visible.count, supported.count)
            XCTAssertEqual(Set(visible), Set(supported))
            XCTAssertEqual(lists.others, supported.filter { !favorites.favorites.contains($0) })
        }
    }

    func testFavoritesRoundTripAndFilteredMovePreserveHiddenPositions() {
        var list = CardGameOrder(favorites: "unknown,landlord,big-two,runFast,landlord,,goldenFlower")
        XCTAssertEqual(list.storedFavorites, "landlord,big-two,runFast,goldenFlower")
        list.move(.favorites, from: [2], to: 0, seats: 3)
        XCTAssertEqual(list.storedFavorites, "goldenFlower,big-two,landlord,runFast")
        list.toggle(CardTitle(.landlord))
        XCTAssertEqual(list.sections(seats: nil).others.first, CardTitle(.landlord))
        list.toggle(CardTitle(.landlord))
        list.move(.favorites, from: [0], to: 4, seats: nil)
        XCTAssertEqual(list.storedFavorites, "big-two,runFast,landlord,goldenFlower")
        XCTAssertEqual(CardGameOrder(favorites: list.storedFavorites).favorites, list.favorites)
    }

    func testReorderingWithoutFavoritesSurvivesPinningAndAddingNewTitles() {
        var list = CardGameOrder(order: "missing,big-two,big-two,runFast")
        XCTAssertEqual(list.order.prefix(2).map(\.id), ["big-two", "runFast"])
        XCTAssertEqual(list.order.count, CardTitle.all.count)
        XCTAssertEqual(Set(list.order), Set(CardTitle.all))
        list.move(.others, from: [2], to: 0, seats: nil)
        XCTAssertEqual(list.order.prefix(3).map(\.id), ["landlord", "big-two", "runFast"])
        let before = list.order
        list.toggle(CardTitle())
        XCTAssertEqual(list.sections(seats: nil).others, before.filter { $0 != CardTitle() })
        list = CardGameOrder(favorites: list.storedFavorites, order: list.storedOrder)
        list.toggle(CardTitle())
        XCTAssertEqual(list.sections(seats: nil).others, before)
    }

    func testFilteredMovesAndResetKeepPinnedAndHiddenSlots() {
        var list = CardGameOrder(favorites: "thirteen,landlord,big-two")
        let original = list
        list.move(.others, from: [1], to: 0, seats: 4)
        XCTAssertEqual(list.order.prefix(6).map(\.id), ["landlord", "runFast", "tractor", "big-two", "thirteen", "guandan"])
        list.move(.favorites, from: [1], to: 0, seats: 4)
        XCTAssertEqual(list.storedFavorites, "big-two,landlord,thirteen")
        XCTAssertEqual(CardGameOrder(favorites: list.storedFavorites, order: list.storedOrder), list)
        list.move(.favorites, from: [1], to: 0, seats: 3)
        list.move(.others, from: [1], to: 0, seats: 3)
        XCTAssertEqual(list.storedFavorites, "big-two,thirteen,landlord")
        XCTAssertEqual(list.order[1], CardTitle(.shangyou))
        list.reset(seats: 3)
        XCTAssertEqual(list.storedFavorites, "big-two,landlord,thirteen")
        XCTAssertEqual(list.order[1], CardTitle(.runFast))
        XCTAssertEqual(list.order[2], CardTitle(.tractor))
        list.reset(seats: nil)
        XCTAssertEqual(list.storedFavorites, "landlord,big-two,thirteen")
        XCTAssertEqual(Set(list.favorites), Set(original.favorites))
        XCTAssertEqual(list.storedOrder, "")
        XCTAssertEqual(list.sections(seats: nil).others, original.sections(seats: nil).others)
    }

    func testCardNicknameUsesChosenLanguageOnceAndKeepsExistingNames() throws {
        let domain = "CardNicknameTests.\(UUID())"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: domain))
        defer { defaults.removePersistentDomain(forName: domain) }
        defaults.set("棋友", forKey: "board.nickname")
        defaults.set("麻将", forKey: "nearby.nickname")
        for language in GameLanguage.allCases {
            defaults.set(" \n", forKey: "card.nickname")
            CardNickname.prepareStoredName(in: defaults, language: language)
            let name = try XCTUnwrap(defaults.string(forKey: "card.nickname"))
            let pool = PlayerNickname.Suggestions(language: language)
            XCTAssertTrue((pool.names + pool.familyTitles).contains(name))
            CardNickname.prepareStoredName(in: defaults, language: .spanish)
            XCTAssertEqual(defaults.string(forKey: "card.nickname"), name)
        }
        let legacy = "123456789012345678"
        defaults.set(legacy, forKey: "card.nickname")
        CardNickname.prepareStoredName(in: defaults)
        XCTAssertEqual(defaults.string(forKey: "card.nickname"), legacy)
        XCTAssertEqual(CardNickname.clean(legacy), legacy)
        XCTAssertNil(PlayerNickname.Draft(legacy, stored: "Alex").valueToSave)
        XCTAssertEqual(defaults.string(forKey: "board.nickname"), "棋友")
        XCTAssertEqual(defaults.string(forKey: "nearby.nickname"), "麻将")
    }

    @MainActor
    func testPracticeKeepsDisplayAwakeDuringOpponentTurnsUntilSettlement() throws {
        var match = CardMatch(humanCount: 1)
        var opponentPlayed = false
        while case .player(let seat) = match.turn {
            let position = match.view(for: 0)
            XCTAssertTrue(position.isLive(in: nil))
            if seat != 0 { opponentPlayed = true }
            try match.apply(XCTUnwrap(match.view(for: seat).computerMove()), by: seat)
        }
        XCTAssertTrue(opponentPlayed)
        XCTAssertFalse(match.view(for: 0).isLive(in: nil))
        XCTAssertTrue(try match.nextRound().view(for: 0).isLive(in: nil))
    }

    func testCardWebsiteUsesTheChosenGameLanguage() {
        let paths: [GameLanguage: String] = [.simplified: "", .traditional: "zh-hant/", .english: "en/", .spanish: "es/"]
        for language in GameLanguage.allCases {
            for page in CardWebsite.allCases {
                XCTAssertEqual(page.url(for: language).absoluteString,
                               "https://cards.jenny.media/\(page.rawValue)/" + (paths[language] ?? "unknown"))
            }
        }
    }

    @MainActor
    func testReturningInvitationNeedsAnExistingSeatAndRejoinsTheSameHand() async throws {
        let directory = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: directory) }
        let host = CardSession.forCards(), guest = CardSession.forCards(), resumed = CardSession.forCards()
        defer { resumed.leave(); guest.leave(); host.leave() }
        let room = try CardMatch.room(host: "A", humanCount: 2, computerName: "CPU")
        try host.host(room, name: "A", advertise: false)
        try await until { host.localAdvertisement != nil }
        let open = try XCTUnwrap(host.localAdvertisement)
        let history = NearbySeatHistory.card
        XCTAssertTrue(history.canSwitch(to: open, directory: directory))
        let token = try history.token(for: open, directory: directory)
        try guest.join(open, name: "Guest", token: token)
        try await until { guest.status == .joined }
        try host.start()
        try await until { guest.snapshot?.phase == .playing }
        XCTAssertFalse(history.canSwitch(to: try XCTUnwrap(host.localAdvertisement), directory: directory))
        let before = try XCTUnwrap(guest.snapshot)
        guest.background()
        try await until { host.snapshot?.phase == .paused }
        let paused = try XCTUnwrap(host.localAdvertisement)
        XCTAssertEqual(paused.admission, .returning)
        let other = directory.appending(path: "new-device")
        XCTAssertFalse(history.canSwitch(to: paused, directory: other))
        XCTAssertThrowsError(try history.token(for: paused, directory: other))
        XCTAssertFalse(FileManager.default.fileExists(atPath: other.path))

        // A previous attempt while the room was open can leave a token the host never accepted.
        _ = try history.token(for: open, directory: other)
        let stale = CardSession.forCards()
        defer { stale.leave() }
        try stale.join(paused, name: "Old seat", token: history.token(for: paused, directory: other))
        try await until { stale.error == .joinRejected }
        XCTAssertNil(stale.rejectedRoomID)
        XCTAssertEqual(host.snapshot?.phase, .paused)

        XCTAssertTrue(history.canSwitch(to: paused, directory: directory))
        try resumed.join(paused, name: "Guest", token: history.token(for: paused, directory: directory))
        try await until { resumed.snapshot?.phase == .playing }
        XCTAssertEqual(resumed.snapshot?.viewer, before.viewer)
        XCTAssertEqual(resumed.snapshot?.game, before.game)
    }

    func testIsolatedGuestHistorySurvivesRelaunchAndStaysSeparate() throws {
        let run = UUID().uuidString
        let directory = CardReservation.historyDirectory(run: run)
        defer { try? FileManager.default.removeItem(at: directory) }
        XCTAssertEqual(CardReservation.historyDirectory(run: nil), URL.applicationSupportDirectory)
        XCTAssertNotEqual(directory, URL.applicationSupportDirectory)
        let key = Data(repeating: 1, count: 32)
        let record = CardInvite.service.record(id: UUID(), name: "Lin", publicKey: key,
                                               metadata: ["join": "open", "game": "runFast.3.3.v1-full-last"])
        let ad = try XCTUnwrap(CardInvite.service.advertisement(from: record, endpoint: .hostPort(host: "localhost", port: 1000)))
        let history = NearbySeatHistory.card
        let token = try history.token(for: ad, directory: directory)
        XCTAssertEqual(try history.savedToken(for: ad, in: CardReservation.historyDirectory(run: run)), token)
        XCTAssertThrowsError(try history.savedToken(for: ad, in: CardReservation.historyDirectory(run: UUID().uuidString)))
    }

    func testCardDropUsesOnlyTheDraggedCardOrItsSelectedGroup() throws {
        let game = BigTwoGame(seed: 6)
        let view = game.view(for: 0)
        let opening = BigTwoRules.openingCard
        let club = PlayingCard(rank: .three, suit: .clubs)
        let target = CGRect(x: 50, y: 30, width: 200, height: 160)
        let inside = CGPoint(x: 150, y: 110)
        var hand = CardHand(view.hand)
        XCTAssertTrue(hand.move(from: 0, to: 12))
        hand.toggle(club)
        let single = try XCTUnwrap(BigTwoDrag(source: opening, hand: hand, view: view, location: .zero))
        XCTAssertEqual(single.drop(at: inside, target: target, view: view, hand: hand, canPlay: true),
                       .play([opening]))
        XCTAssertEqual(hand.selected, [club])

        hand.toggle(opening)
        let order = hand.cards
        XCTAssertNil(single.drop(at: inside, target: target, view: view, hand: hand, canPlay: true))
        for card in [club, opening] {
            let group = try XCTUnwrap(BigTwoDrag(source: card, hand: hand, view: view, location: .zero))
            XCTAssertEqual(group.drop(at: inside, target: target, view: view, hand: hand, canPlay: true),
                           .play([club, opening]))
            XCTAssertNil(group.drop(at: .zero, target: target, view: view, hand: hand, canPlay: true))
            XCTAssertNil(group.drop(at: inside, target: target, view: view, hand: hand, canPlay: false))
        }
        XCTAssertEqual(hand.cards, order)
        XCTAssertEqual(hand.selected, [club, opening])
    }

    func testCardDropRejectsIllegalMovesAndExpiredTurns() throws {
        var game = BigTwoGame(seed: 6)
        let view = game.view(for: 0)
        let hand = CardHand(view.hand)
        let opening = BigTwoRules.openingCard
        let other = PlayingCard(rank: .four, suit: .diamonds)
        let target = CGRect(x: 0, y: 0, width: 80, height: 80)
        let point = CGPoint(x: 30, y: 30)
        let illegal = try XCTUnwrap(BigTwoDrag(source: other, hand: hand, view: view, location: point))
        XCTAssertNil(illegal.drop(at: point, target: target, view: view, hand: hand, canPlay: true))
        let foreign = try XCTUnwrap(game.view(for: 1).hand.first)
        XCTAssertNil(BigTwoDrag(source: foreign, hand: hand, view: view, location: point))
        let original = try XCTUnwrap(BigTwoDrag(source: opening, hand: hand, view: view, location: point))
        let submitted = try XCTUnwrap(original.drop(at: point, target: target, view: view, hand: hand, canPlay: true))
        XCTAssertTrue(game.play(submitted, by: 0))
        XCTAssertNil(BigTwoDrag(source: other, hand: hand, view: game.view(for: 0), location: point))
        for seat in 1...3 { XCTAssertTrue(game.play(.pass, by: seat)) }
        let next = game.view(for: 0)
        XCTAssertTrue(next.canPlay([other]))
        XCTAssertNil(illegal.drop(at: point, target: target, view: next, hand: CardHand(next.hand), canPlay: true))
        XCTAssertNil(original.drop(at: point, target: target, view: next, hand: CardHand(next.hand), canPlay: true))
    }

    func testSeatLabelsUseFinalLocalizedNamesAndFullRoster() throws {
        let setup = TableSetup(game: CardTitle(.goldenFlower), seats: 3, people: 2)
        let name = GameLanguage.text("电脑 \(1)")
        var room = try CardMatch.room(host: name, setup: setup, computerName: "Other language")
        try room.join(name: "Player", token: UUID(), connection: UUID())
        let labels = CardNickname.labels(for: room.seats, viewer: 1, humanCount: 2)
        XCTAssertEqual(labels[0], "1 · \(name)")
        XCTAssertEqual(labels[2], "3 · \(name)")
        XCTAssertEqual(Set(labels).count, 3)

        var lobby = try CardMatch.room(host: "Host", humanCount: 3, computerName: "CPU")
        let first = UUID(), second = UUID()
        try lobby.join(name: "Player", token: UUID(), connection: first)
        try lobby.join(name: "Player", token: UUID(), connection: second)
        try lobby.configureFixedLobby(CardMatch(setup: TableSetup(people: 3, rules: .lowAce)),
                                      expectedRevision: lobby.revision, computers: ["CPU 1"])
        try lobby.confirmLobbyRules(XCTUnwrap(lobby.ruleReview?.id), from: second)
        let roster = CardNickname.labels(for: lobby.seats)
        XCTAssertEqual(lobby.ruleReview?.seats.map { roster[$0] }, ["2 · Player"])
        XCTAssertEqual(roster[2], "3 · Player")
    }

    func testTableNumbersDistinguishNicknamesWithTheSameVisiblePrefix() throws {
        let setup = TableSetup(game: CardTitle(.goldenFlower), seats: 4, people: 4)
        var room = try CardMatch.room(host: "Host", setup: setup, computerName: "CPU")
        let prefix = "福州周末纸牌俱乐部成员"
        for name in [prefix + "甲", "Player", prefix + "乙"] {
            try room.join(name: name, token: UUID(), connection: UUID())
        }
        let table = CardNickname.labels(for: room.seats, viewer: 0, humanCount: 4)
        XCTAssertEqual(table[1], "2 · \(prefix)甲")
        XCTAssertEqual(table[3], "4 · \(prefix)乙")
        XCTAssertEqual(CardNickname.labels(for: room.seats)[1], prefix + "甲")
    }

    func testSeatSetupOwnershipAndPrivateSnapshot() throws {
        for count in [0, 1, 5] {
            XCTAssertThrowsError(try CardMatch.room(host: "A", humanCount: count, computerName: "CPU"))
        }
        let room = try CardMatch.room(host: "A", humanCount: 3, computerName: "CPU")
        XCTAssertEqual(room.seats.map(\.status), [.host, .open, .open, .computer])
        XCTAssertNil(room.hostSnapshot.game)
        var match = room.game
        let seat = try XCTUnwrap(match.board?.turn)
        let other = try XCTUnwrap(match.view(for: (seat + 1) % 4).visible)
        let actor = match.view(for: seat)
        XCTAssertTrue(Set(try XCTUnwrap(actor.visible).hand).isDisjoint(with: other.hand))
        XCTAssertTrue(try XCTUnwrap(match.view(for: -1).visible).hand.isEmpty)
        XCTAssertThrowsError(try match.apply(.pass, by: seat))
        XCTAssertThrowsError(try match.nextRound())
        XCTAssertEqual(match, room.game)
        let encoded = try JSONEncoder().encode(actor)
        XCTAssertFalse(String(decoding: encoded, as: UTF8.self).contains("\"hands\""))
        XCTAssertEqual(try JSONDecoder().decode(CardPosition.self, from: encoded), actor)

        // Every remaining card beats 3♦, but the next player cannot play someone else's card.
        try match.apply(.play([BigTwoRules.openingCard]), by: seat)
        let foreign = try XCTUnwrap(match.view(for: seat).visible?.hand.first)
        let next = try XCTUnwrap(match.board?.turn)
        XCTAssertThrowsError(try match.apply(.play([foreign]), by: next))
        XCTAssertEqual(match.board?.moveCount, 1)
    }

    @MainActor
    func testFourPeopleFinishAndRematchAfterGuestDisconnects() async throws {
        try await playHand(humanCount: 4)
    }

    @MainActor
    func testDiscoveryFailureKeepsCardsLiveUntilAPlayerDisconnects() async throws {
        let host = CardSession.forCards(), guest = CardSession.forCards()
        defer { guest.leave(); host.leave() }
        let room = try CardMatch.room(host: "A", humanCount: 2, computerName: "CPU")
        try host.host(room, name: "A", advertise: false)
        try await until { host.localAdvertisement != nil }
        try guest.join(XCTUnwrap(host.localAdvertisement), name: "B", token: UUID())
        try await until { guest.status == .joined }
        try host.start()
        try await until { guest.snapshot?.phase == .playing }
        host.listener.cancel()
        host.listenerChanged(.failed)
        XCTAssertTrue(host.canRetry)
        XCTAssertTrue(try XCTUnwrap(host.snapshot?.game).isLive(in: host))
        XCTAssertTrue(try XCTUnwrap(guest.snapshot?.game).isLive(in: guest))
        guest.background()
        try await until { host.snapshot?.phase == .paused }
        XCTAssertFalse(try XCTUnwrap(host.snapshot?.game).isLive(in: host))
    }

    @MainActor
    func testTwoPeopleTwoComputersRejectStaleDecisionAndFinish() async throws {
        try await playHand(humanCount: 2)
    }

    @MainActor
    private func playHand(humanCount: Int) async throws {
        let clients = (0..<humanCount).map { _ in CardSession.forCards() }
        let host = clients[0], guest = clients[1]
        defer { for client in clients.reversed() { client.leave() } }
        let room = try CardMatch.room(host: "A", humanCount: humanCount, computerName: "CPU")
        try host.host(room, name: "A", advertise: false)
        try await until { host.localAdvertisement != nil }
        let endpoint = try XCTUnwrap(host.localAdvertisement)
        XCTAssertEqual(endpoint.record["game"], "big-two.\(humanCount)")
        let url = try XCTUnwrap(URL(string: CardInvite.url(for: room.id)))
        let code = NearbyService.shortCode(for: try XCTUnwrap(CardInvite.id(from: url)))
        let invited = try XCTUnwrap(NearbyService.room(for: code, in: [endpoint]))
        for seat in 1..<humanCount {
            try clients[seat].join(invited, name: "Player \(seat)", token: UUID())
            try await until { clients[seat].status == .joined }
            XCTAssertNil(clients[seat].snapshot?.game)
        }
        try host.start()
        try await until { clients.allSatisfy { $0.snapshot?.phase == .playing } }
        var expected = try XCTUnwrap(room.game.board)
        var interrupted = false
        while let seat = expected.turn {
            let move = try XCTUnwrap(expected.view(for: seat).computerMove())
            let computer = seat >= humanCount
            if !interrupted && expected.moveCount > 0 && (computer || humanCount == 4 && seat == 1) {
                let before = try XCTUnwrap(guest.snapshot)
                let hand = try XCTUnwrap(before.game?.visible?.hand)
                var local = CardHand(hand)
                XCTAssertTrue(local.move(from: 0, to: hand.count - 1))
                guest.background()
                try await until { host.snapshot?.phase == .paused }
                guest.foreground()
                try await until {
                    guest.status == .joined && clients.allSatisfy {
                        $0.snapshot?.phase == .playing && $0.snapshot?.revision == host.snapshot?.revision
                    }
                }
                XCTAssertEqual(guest.snapshot?.viewer, before.viewer)
                XCTAssertEqual(guest.snapshot?.game, before.game)
                XCTAssertTrue(local.update(try XCTUnwrap(guest.snapshot?.game?.visible?.hand)))
                XCTAssertEqual(local.cards.last, hand.first)
                if computer {
                    XCTAssertThrowsError(try host.submitCardComputer(CardMove(move), at: seat, revision: before.revision)) {
                        XCTAssertEqual($0 as? RoomError, .staleRevision)
                    }
                }
                interrupted = true
            }

            let revision = try XCTUnwrap(host.snapshot?.revision)
            if computer {
                try host.submitCardComputer(CardMove(move), at: seat, revision: revision)
            } else {
                XCTAssertEqual(clients[seat].snapshot?.canAct, true)
                try clients[seat].submit(CardMove(move))
            }
            guard expected.play(move, by: seat) else { return XCTFail("Invalid computer choice") }
            try await until {
                clients.allSatisfy { !$0.pendingAction && $0.snapshot?.revision == revision + 1 }
            }
            for (viewer, client) in clients.enumerated() {
                XCTAssertEqual(client.snapshot?.game?.visible, expected.view(for: viewer))
            }
        }
        XCTAssertTrue(interrupted)
        XCTAssertNotNil(expected.winner)
        XCTAssertEqual(expected.scores.reduce(0, +), 0)
        XCTAssertTrue(expected.scores.contains { $0 > 0 })
        XCTAssertTrue(clients.allSatisfy { $0.snapshot?.phase == .finished })
        let next = try XCTUnwrap(host.hostRoom?.game).nextRound()
        if humanCount == 2 {
            guest.background()
            try await until { host.snapshot?.seats[1].status == .disconnected }
        }
        try host.rematch(game: next)
        if humanCount == 2 {
            guest.foreground()
            try await until { guest.status == .joined && guest.snapshot?.phase == .lobby }
            let waiting = try XCTUnwrap(host.hostRoom)
            XCTAssertFalse(waiting.canConfigureFixedLobby)
            XCTAssertThrowsError(try host.configureFixedLobby(CardMatch(humanCount: 3), expected: waiting,
                                                             computers: ["CPU"]))
            XCTAssertEqual(host.hostRoom?.revision, waiting.revision)
            XCTAssertEqual(host.hostRoom?.game, next)
            try host.start()
        }
        try await until { clients.allSatisfy { $0.snapshot?.phase == .playing } }
        for (viewer, client) in clients.enumerated() {
            let state = try XCTUnwrap(client.snapshot?.game)
            XCTAssertEqual(state.visible, next.board?.view(for: viewer))
            XCTAssertEqual(state.visible?.handNumber, 2)
            XCTAssertEqual(state.visible?.scores, expected.scores)
            XCTAssertEqual(state.visible?.hand.count, 13)
            XCTAssertEqual(state.humanCount, humanCount)
        }
    }

    @MainActor
    func testFreshHostSessionRestoresPrivateHandsAndCurrentTurn() async throws {
        let service = "CardGames.host.tests." + UUID().uuidString
        let recovery = NearbyHostRecovery.keychain(service: service, rulesVersion: "1")
        var original: CardSession? = .forCards(recovery: recovery)
        let restored = CardSession.forCards(recovery: recovery)
        let guest = CardSession.forCards(), returning = CardSession.forCards()
        defer {
            guest.leave()
            returning.leave()
            original?.leave()
            restored.leave()
            try? restored.discardSavedHost()
        }
        let room = try CardMatch.room(host: "A", humanCount: 2, computerName: "CPU")
        let token = UUID()
        try original?.host(room, name: "A", advertise: false)
        try await until { original?.localAdvertisement != nil }
        let endpoint = try XCTUnwrap(original?.localAdvertisement)
        try guest.join(endpoint, name: "B", token: token)
        try await until { guest.status == .joined }
        try original?.start()
        try await until { guest.snapshot?.phase == .playing }
        let first = try XCTUnwrap(room.game.board?.turn)
        let move = try XCTUnwrap(room.game.board?.computerMove())
        if first == 0 { try original?.submit(CardMove(move)) }
        else if first == 1 { try guest.submit(CardMove(move)) }
        else { try original?.submitComputer(CardMove(move), at: first) }
        try await until { !guest.pendingAction && guest.snapshot?.game?.visible?.moveCount == 1 }
        let before = try XCTUnwrap(guest.snapshot)
        let deal = try XCTUnwrap(original?.hostRoom?.game)
        guest.background()
        original?.background()
        let released = { [weak previous = original] in previous == nil }
        original = nil
        try await until { released() }
        XCTAssertEqual(try restored.savedHost()?.gameID, "big-two.2")
        try restored.restoreHost(advertise: false)
        try await until { restored.localAdvertisement != nil }
        let invitation = try XCTUnwrap(restored.localAdvertisement)
        XCTAssertEqual(endpoint.id, invitation.id)
        XCTAssertEqual(endpoint.publicKey, invitation.publicKey)
        XCTAssertEqual(restored.snapshot?.phase, .paused)
        try returning.join(invitation, name: "B", token: token)
        try await until { returning.snapshot?.phase == .playing }
        XCTAssertEqual(returning.snapshot?.viewer, before.viewer)
        XCTAssertEqual(returning.snapshot?.game, before.game)
        XCTAssertEqual(restored.hostRoom?.game, deal)
        XCTAssertTrue(restored.leave())
        XCTAssertNil(try restored.savedHost())
    }

    @MainActor
    func testEveryNewGameSwitchesFromBigTwoAndPlaysOverLoopback() async throws {
        let setups = TableSetup.available.filter {
            $0.game.variant != nil && $0.seats == $0.game.range.upperBound && $0.people == 2
        }
        for setup in setups {
            let host = CardSession.forCards(), guest = CardSession.forCards()
            defer { guest.leave(); host.leave() }
            let room = try CardMatch.room(host: "A", humanCount: 4, computerName: "CPU")
            try host.host(room, name: "A", advertise: false)
            try await until { host.localAdvertisement != nil }
            let first = try XCTUnwrap(host.localAdvertisement)
            try guest.join(first, name: "B", token: UUID())
            try await until { guest.status == .joined }
            let n = setup.seats
            let match = try CardMatch(setup: setup)
            let bots = Array(repeating: "Bot", count: n - 2)
            XCTAssertThrowsError(try host.configureFixedLobby(match, expected: room, computers: bots))
            try host.configureFixedLobby(match, expected: XCTUnwrap(host.hostRoom), computers: bots)
            try await until { guest.snapshot?.lobbyTitle == setup.advertisement }
            XCTAssertEqual(host.localAdvertisement?.id, first.id)
            XCTAssertEqual(host.localAdvertisement?.record["game"], setup.advertisement)
            XCTAssertEqual(guest.snapshot?.seats.count, n)
            XCTAssertEqual(guest.snapshot?.viewer, 1)
            XCTAssertNil(guest.snapshot?.game)
            let review = try XCTUnwrap(guest.snapshot?.ruleReview)
            XCTAssertThrowsError(try host.start())
            try guest.confirmRules(review.id)
            try await until { host.snapshot?.ruleReview == nil }
            try host.start()
            try await until { guest.snapshot?.phase == .playing }
            XCTAssertTrue(try XCTUnwrap(guest.snapshot?.game).isLive(in: guest))
            var step = 0
            while let latest = host.hostRoom, case .player(let seat) = latest.game.turn {
                step += 1
                guard step < 700 else { return XCTFail("Stuck \(setup.id)") }
                XCTAssertEqual(guest.snapshot?.game, latest.game.view(for: 1))
                if step == 3 {
                    let before = try XCTUnwrap(guest.snapshot?.game)
                    guest.background()
                    try await until { host.snapshot?.phase == .paused }
                    XCTAssertFalse(try XCTUnwrap(host.snapshot?.game).isLive(in: host))
                    guest.foreground()
                    try await until { guest.status == .joined && guest.snapshot?.phase == .playing }
                    XCTAssertEqual(guest.snapshot?.game, before)
                    XCTAssertTrue(before.isLive(in: guest))
                    continue
                }
                let action = try XCTUnwrap(latest.game.view(for: seat).computerMove())
                switch seat {
                case 0: try host.submit(action)
                case 1: try guest.submit(action)
                default: try host.submitCardComputer(action, at: seat, revision: latest.revision)
                }
                try await until { !guest.pendingAction && guest.snapshot?.revision == latest.revision + 1 }
            }
            XCTAssertEqual(guest.snapshot?.phase, .finished)
            XCTAssertFalse(try XCTUnwrap(guest.snapshot?.game).isLive(in: guest))
            let scores = try XCTUnwrap(guest.snapshot?.game?.player?.table.scores)
            XCTAssertEqual(scores.reduce(0, +), 0)
            let next = try XCTUnwrap(host.hostRoom).game.nextRound()
            try host.rematch(game: next)
            try await until { guest.snapshot?.phase == .playing }
            XCTAssertTrue(try XCTUnwrap(guest.snapshot?.game).isLive(in: guest))
            XCTAssertEqual(guest.snapshot?.game?.player?.table.scores, scores)
            XCTAssertEqual(guest.snapshot?.game?.player?.table.number, 2)
            XCTAssertEqual(guest.snapshot?.game?.setup, setup)
        }
    }

    func testRuleReviewBindsToGuestAndChangeAcrossRestoration() throws {
        let setup = CardTitle(.runFast).standardRoom
        var room = try CardMatch.room(host: "A", setup: setup, computerName: "CPU")
        let token = UUID(), first = UUID(), second = UUID()
        try room.join(name: "B", token: token, connection: first)
        var custom = setup
        custom.rules = .fullWings
        try room.configureFixedLobby(CardMatch(setup: custom), expectedRevision: room.revision, computers: [])
        let original = try XCTUnwrap(room.ruleReview)
        XCTAssertEqual(original.seats, [1])
        try room.join(name: "C", token: UUID(), connection: second)
        XCTAssertThrowsError(try room.confirmLobbyRules(original.id, from: second))
        XCTAssertThrowsError(try room.start())
        custom.rules = .fullWingsCountLast
        try room.configureFixedLobby(CardMatch(setup: custom), expectedRevision: room.revision, computers: [])
        XCTAssertThrowsError(try room.confirmLobbyRules(original.id, from: first))
        let current = try XCTUnwrap(room.ruleReview)
        XCTAssertEqual(current.seats, [1, 2])
        try room.confirmLobbyRules(current.id, from: second)
        XCTAssertThrowsError(try room.start())
        var saved = try JSONDecoder().decode(GameRoom<CardMatch>.self, from: JSONEncoder().encode(room))
        XCTAssertTrue(saved.validCheckpoint)
        XCTAssertEqual(saved.ruleReview?.id, current.id)
        XCTAssertEqual(saved.ruleReview?.seats, [1])
        let returning = UUID()
        XCTAssertEqual(try saved.join(name: "B", token: token, connection: returning), 1)
        try saved.confirmLobbyRules(current.id, from: returning)
        XCTAssertNil(saved.ruleReview)

        try room.leave(first)
        XCTAssertNil(room.ruleReview)
        try room.join(name: "D", token: UUID(), connection: UUID())
        try room.start()
        XCTAssertEqual(room.hostSnapshot.game?.setup, custom)
        XCTAssertThrowsError(try room.configureFixedLobby(CardMatch(setup: setup), expectedRevision: room.revision, computers: []))
    }

    @MainActor
    func testCustomPreviewRejectsStaleSettingsAndIncompatibleGuest() async throws {
        let host = CardSession.forCards(), guest = CardSession.forCards()
        let old = CardSession(service: CardInvite.service, gameID: "big-two.2")
        defer { guest.leave(); old.leave(); host.leave() }
        let initial = try CardMatch.room(host: "A", humanCount: 2, computerName: "CPU")
        try host.host(initial, name: "A", advertise: false)
        try await until { host.localAdvertisement != nil }
        let original = try XCTUnwrap(host.localAdvertisement)
        try old.join(original, name: "Old", token: UUID())
        try await until { old.status == .joined }
        let custom = TableSetup(people: 2, rules: .lowAce)
        let next = try CardMatch(setup: custom)
        let bots = ["CPU 1", "CPU 2"]
        XCTAssertThrowsError(try host.configureFixedLobby(next, expected: XCTUnwrap(host.hostRoom), computers: bots))
        old.leave()
        try await until { host.snapshot?.seats[1].status == .open }
        try host.configureFixedLobby(next, expected: XCTUnwrap(host.hostRoom), computers: bots)
        let endpoint = try XCTUnwrap(host.localAdvertisement)
        XCTAssertEqual(endpoint.id, original.id)
        XCTAssertEqual(endpoint.cardSetup, custom)
        XCTAssertThrowsError(try old.join(endpoint, name: "Old", token: UUID()))
        let token = UUID()
        try guest.join(original, name: "B", token: token)
        try await until { guest.error == .joinRejected }
        XCTAssertEqual(guest.rejectedRoomID, original.id)
        XCTAssertEqual(host.snapshot?.seats[1].status, .open)
        try guest.join(endpoint, name: "B", token: token)
        try await until { guest.status == .joined }
        XCTAssertNil(host.snapshot?.ruleReview)
        try host.configureFixedLobby(initial.game, expected: XCTUnwrap(host.hostRoom), computers: bots)
        try await until { guest.snapshot?.ruleReview != nil }
        let outdated = try XCTUnwrap(guest.snapshot?.ruleReview)
        try host.configureFixedLobby(next, expected: XCTUnwrap(host.hostRoom), computers: bots)
        try await until { guest.snapshot?.ruleReview?.id != outdated.id }
        XCTAssertThrowsError(try guest.confirmRules(outdated.id))
        XCTAssertThrowsError(try host.start())
        try guest.confirmRules(XCTUnwrap(guest.snapshot?.ruleReview?.id))
        try await until { host.snapshot?.ruleReview == nil }
        try host.start()
        try await until { guest.snapshot?.phase == .playing }
        XCTAssertEqual(guest.snapshot?.game?.setup, custom)
        guest.background()
        try await until { host.snapshot?.phase == .paused }
        guest.foreground()
        try await until { guest.status == .joined }
        XCTAssertEqual(guest.snapshot?.game?.setup, custom)
    }

    func testLobbyShrinkPreservesGuestReservationAndPendingReviewAcrossRestore() throws {
        var room = try CardMatch.room(host: "A", humanCount: 4, computerName: "Bot")
        let bo = UUID(), chen = UUID(), token = UUID()
        try room.join(name: "Bo", token: UUID(), connection: bo)
        try room.join(name: "Chen", token: token, connection: chen)
        try room.leave(bo)
        var setup = TableSetup(people: 3, rules: .lowAce)
        try room.configureFixedLobby(CardMatch(setup: setup), expectedRevision: room.revision, computers: ["Bot"])
        let review = try XCTUnwrap(room.ruleReview)
        XCTAssertEqual(review.seats, [2]) // The guest still fits without moving.
        setup.people = 2
        try room.configureFixedLobby(CardMatch(setup: setup), expectedRevision: room.revision, computers: ["X", "Y"])
        XCTAssertEqual(room.seats.map(\.name), ["A", "Chen", "X", "Y"])
        XCTAssertEqual(try room.snapshot(for: chen).viewer, 1)
        XCTAssertThrowsError(try room.snapshot(for: bo))
        XCTAssertEqual(room.ruleReview?.id, review.id)
        XCTAssertEqual(room.ruleReview?.seats, [1])
        XCTAssertThrowsError(try room.start())
        var restored = try JSONDecoder().decode(GameRoom<CardMatch>.self, from: JSONEncoder().encode(room))
        XCTAssertTrue(restored.validCheckpoint)
        let returning = UUID()
        XCTAssertEqual(try restored.join(name: "Chen", token: token, connection: returning), 1)
        try restored.confirmLobbyRules(review.id, from: returning)
        try restored.start()
        XCTAssertEqual(try restored.snapshot(for: returning).game, restored.game.view(for: 1))
    }

    @MainActor
    func testSwitchWithMiddleVacancyMovesLiveGuestsAndTheirConfirmations() async throws {
        let host = CardSession.forCards(), bo = CardSession.forCards()
        let chen = CardSession.forCards(), di = CardSession.forCards()
        defer { bo.leave(); chen.leave(); di.leave(); host.leave() }
        let room = try CardMatch.room(host: "A", humanCount: 4, computerName: "Bot")
        try host.host(room, name: "A", advertise: false)
        try await until { host.localAdvertisement != nil }
        for (guest, name) in [(bo, "Bo"), (chen, "Chen"), (di, "Di")] {
            try guest.join(XCTUnwrap(host.localAdvertisement), name: name, token: UUID())
            try await until { guest.status == .joined }
        }
        bo.leave()
        try await until { host.snapshot?.seats[1].status == .open }
        let setup = CardTitle(.runFast).standardRoom
        try host.configureFixedLobby(CardMatch(setup: setup), expected: XCTUnwrap(host.hostRoom), computers: [])
        try await until { chen.snapshot?.viewer == 1 && di.snapshot?.viewer == 2 }
        XCTAssertEqual(host.snapshot?.seats.map(\.name), ["A", "Chen", "Di"])
        let review = try XCTUnwrap(host.snapshot?.ruleReview)
        XCTAssertEqual(review.seats, [1, 2])
        try di.confirmRules(review.id)
        try await until { host.snapshot?.ruleReview?.seats == [1] }
        XCTAssertThrowsError(try host.start())
        try chen.confirmRules(review.id)
        try await until { host.snapshot?.ruleReview == nil }
        try host.start()
        try await until { chen.snapshot?.phase == .playing && di.snapshot?.phase == .playing }
        XCTAssertEqual(chen.snapshot?.game, host.hostRoom?.game.view(for: 1))
        XCTAssertEqual(di.snapshot?.game, host.hostRoom?.game.view(for: 2))
    }

    func testLobbyNeverEvictsGuestsWhenChangingGames() throws {
        var room = try CardMatch.room(host: "A", humanCount: 4, computerName: "Bot")
        for name in ["B", "C", "D"] { try room.join(name: name, token: UUID(), connection: UUID()) }
        let setup = TableSetup(game: CardTitle(.landlord), seats: 3, people: 3)
        let original = room.seats
        XCTAssertThrowsError(try room.configureFixedLobby(CardMatch(setup: setup), expectedRevision: room.revision,
                                                          computers: []))
        XCTAssertEqual(room.seats, original)
        XCTAssertEqual(room.game.advertisedTitle, "big-two.4")
    }

    @MainActor
    func testRediscoveryBeforeFirstJoinRequiresTheReviewedSetup() async throws {
        let host = CardSession.forCards(), guest = CardSession.forCards()
        defer { guest.leave(); host.leave() }
        let room = try CardMatch.room(host: "A", humanCount: 4, computerName: "CPU")
        try host.host(room, name: "A", advertise: false)
        try await until { host.localAdvertisement != nil }
        let original = try XCTUnwrap(host.localAdvertisement)
        guard case .hostPort(_, let port) = original.endpoint else { return XCTFail("Expected loopback") }
        // Two addresses for one listener model rediscovery on another interface.
        let preview = try XCTUnwrap(CardInvite.service.advertisement(
            from: original.record, endpoint: .hostPort(host: "localhost", port: port)))
        XCTAssertNotEqual(preview.endpoint, original.endpoint)
        try guest.join(preview, name: "B", token: UUID())
        guest.background()
        let setup = TableSetup(game: CardTitle(.landlord), seats: 3, people: 3)
        try host.configureFixedLobby(CardMatch(setup: setup), expected: room, computers: [])
        guest.foreground()
        guest.discovered([try XCTUnwrap(host.localAdvertisement)])
        try await until { guest.status == .joined || guest.status == .failed }
        XCTAssertEqual(guest.status, .failed)
        XCTAssertEqual(guest.error, .joinRejected)
        XCTAssertNil(guest.snapshot)
        XCTAssertEqual(host.hostRoom?.seats[1].status, .open)
        try guest.join(XCTUnwrap(host.localAdvertisement), name: "B", token: UUID())
        try await until { guest.status == .joined }
        XCTAssertEqual(guest.snapshot?.lobbyTitle, setup.advertisement)
    }

    @MainActor
    func testManualReturnRequiresCurrentPreviewEvenWithAReservedSeat() async throws {
        for people in [3, 2] {
            let host = CardSession.forCards(), first = CardSession.forCards(), manual = CardSession.forCards()
            defer { manual.leave(); first.leave(); host.leave() }
            let room = try CardMatch.room(host: "Host", humanCount: 4, computerName: "CPU")
            try host.host(room, name: "Host", advertise: false)
            try await until { host.localAdvertisement != nil }
            let old = try XCTUnwrap(host.localAdvertisement)
            let token = UUID()
            try first.join(old, name: "Guest", token: token)
            try await until { first.status == .joined }
            let setup = TableSetup(game: CardTitle(.runFast), seats: 3, people: people, rules: .fullWingsCountLast)
            try host.configureFixedLobby(CardMatch(setup: setup), expected: XCTUnwrap(host.hostRoom),
                                         computers: people == 2 ? ["CPU"] : [])
            try await until { first.snapshot?.ruleReview != nil }
            try first.confirmRules(XCTUnwrap(first.snapshot?.ruleReview?.id))
            try await until { host.snapshot?.ruleReview == nil && first.snapshot?.ruleReview == nil }
            first.background()
            try await until { host.snapshot?.seats[1].status == .disconnected }

            // A live session keeps its seat even though it first discovered Big Two.
            first.foreground()
            try await until { first.status == .joined }
            XCTAssertEqual(first.snapshot?.lobbyTitle, setup.advertisement)
            first.background()
            try await until { host.snapshot?.seats[1].status == .disconnected }
            XCTAssertEqual(host.localAdvertisement?.admission, people == 2 ? .returning : .open)

            try manual.join(old, name: "Guest", token: token)
            if people == 2 {
                // Drop the first rejection so the transport retries the same preview.
                var missed = false
                try XCTUnwrap(manual.guest).received = { _, _ in missed = true }
                try await until { missed }
            }
            try await until { manual.status == .failed || manual.status == .joined }
            XCTAssertEqual(manual.error, .joinRejected)
            XCTAssertEqual(manual.rejectedRoomID, room.id)
            XCTAssertNil(manual.snapshot)
            XCTAssertEqual(host.snapshot?.seats[1].status, .disconnected)
            // Editing the nickname only affects new seats. This token reclaims the old one.
            try manual.join(XCTUnwrap(host.localAdvertisement), name: "New name", token: token)
            try await until { manual.status == .joined }
            XCTAssertEqual(manual.snapshot?.viewer, 1)
            XCTAssertEqual(manual.snapshot?.seats[1].name, "Guest")
            XCTAssertEqual(host.snapshot?.seats[1].name, "Guest")
            XCTAssertEqual(manual.snapshot?.lobbyTitle, setup.advertisement)
        }
    }

    @MainActor
    func testReleasedGuestMustReviewAgainBeforeTakingAnOpenSeat() async throws {
        for rediscover in [false, true] {
            let host = CardSession.forCards(), guest = CardSession.forCards()
            defer { guest.leave(); host.leave() }
            let initial = try CardMatch.room(host: "A", humanCount: 2, computerName: "CPU")
            try host.host(initial, name: "A", advertise: false)
            try await until { host.localAdvertisement != nil }
            let first = try XCTUnwrap(host.localAdvertisement)
            let token = UUID()
            try guest.join(first, name: "B", token: token)
            try await until { guest.status == .joined }
            let bots = ["CPU 1", "CPU 2"]
            if !rediscover {
                let lowAce = try CardMatch(setup: TableSetup(people: 2, rules: .lowAce))
                try host.configureFixedLobby(lowAce, expected: XCTUnwrap(host.hostRoom), computers: bots)
                try await until { guest.snapshot?.ruleReview != nil }
                try guest.confirmRules(XCTUnwrap(guest.snapshot?.ruleReview?.id))
                try await until { host.snapshot?.ruleReview == nil && guest.snapshot?.ruleReview == nil }
            }
            guest.background()
            try await until { host.snapshot?.seats[1].status == .disconnected }
            try host.openSeat(at: 1)
            let setup = rediscover
                ? TableSetup(game: CardTitle(.runFast), seats: 3, people: 2, rules: .fullWingsCountLast)
                : initial.game.setup
            try host.configureFixedLobby(CardMatch(setup: setup), expected: XCTUnwrap(host.hostRoom),
                                         computers: rediscover ? ["CPU"] : bots)
            let latest = try XCTUnwrap(host.localAdvertisement)
            guest.foreground()
            if rediscover {
                guard case .hostPort(_, let port) = latest.endpoint else { return XCTFail("Expected loopback") }
                let alternate = try XCTUnwrap(CardInvite.service.advertisement(
                    from: latest.record, endpoint: .hostPort(host: "localhost", port: port)))
                guest.discovered([alternate])
            }
            try await until { guest.status == .failed || guest.status == .joined }
            XCTAssertEqual(guest.error, .joinRejected)
            XCTAssertEqual(guest.rejectedRoomID, first.id)
            XCTAssertNil(guest.snapshot)
            XCTAssertEqual(host.snapshot?.seats[1].status, .open)
            XCTAssertThrowsError(try host.start())
            try guest.join(latest, name: "B", token: token)
            try await until { guest.status == .joined }
            XCTAssertNil(guest.rejectedRoomID)
            try host.start()
            try await until { guest.snapshot?.phase == .playing }
            XCTAssertEqual(guest.snapshot?.game?.setup, setup)
        }
    }

    @MainActor
    func testReleasedLegacyGuestNeedsApprovalAfterRediscovery() async throws {
        let host = CardSession.forCards()
        let old = CardSession(service: CardInvite.service, gameID: "big-two.4",
                              additionalGameIDs: ["big-two.2", "big-two.3"])
        defer { old.leave(); host.leave() }
        let room = try CardMatch.room(host: "Host", humanCount: 4, computerName: "CPU")
        try host.host(room, name: "Host", advertise: false)
        try await until { host.localAdvertisement != nil }
        let token = UUID()
        try old.join(XCTUnwrap(host.localAdvertisement), name: "Bo", token: token)
        try await until { old.status == .joined }
        old.background()
        try await until { host.snapshot?.seats[1].status == .disconnected }
        try host.openSeat(at: 1)
        try host.configureFixedLobby(CardMatch(humanCount: 3), expected: XCTUnwrap(host.hostRoom), computers: ["CPU 1"])
        let latest = try XCTUnwrap(host.localAdvertisement)
        guard case .hostPort(_, let port) = latest.endpoint else { return XCTFail("Expected loopback") }
        let alternate = try XCTUnwrap(CardInvite.service.advertisement(
            from: latest.record, endpoint: .hostPort(host: "localhost", port: port)))
        old.foreground()
        old.discovered([alternate])
        try await until { old.status == .awaitingApproval }
        XCTAssertNil(old.snapshot)
        XCTAssertEqual(host.snapshot?.seats[1].status, .open)
        let request = try XCTUnwrap(host.replacementRequests.first)
        XCTAssertEqual(old.replacementNumber, request.number)
        try host.configureFixedLobby(CardMatch(humanCount: 2), expected: XCTUnwrap(host.hostRoom),
                                     computers: ["CPU 1", "CPU 2"])
        try await until { old.error == .joinRejected }
        XCTAssertNil(old.rejectedRoomID)
        XCTAssertThrowsError(try host.admitReplacement(request.id, at: 1))
        try old.join(XCTUnwrap(host.localAdvertisement), name: "Bo", token: token)
        try await until { old.status == .awaitingApproval }
        try host.admitReplacement(XCTUnwrap(host.replacementRequests.first).id, at: 1)
        try await until { old.status == .joined }
        XCTAssertEqual(old.snapshot?.lobbyTitle, "big-two.2")
        old.background()
        try await until { host.snapshot?.seats[1].status == .disconnected }
        old.foreground()
        try await until { old.status == .joined }
        XCTAssertTrue(host.replacementRequests.isEmpty)
    }

    @MainActor
    func testReplacedGuestSeesRejectionInsteadOfAnotherSettingsReview() async throws {
        let host = CardSession.forCards(), bo = CardSession.forCards(), chen = CardSession.forCards()
        defer { bo.leave(); chen.leave(); host.leave() }
        let room = try CardMatch.room(host: "Host", humanCount: 2, computerName: "CPU")
        try host.host(room, name: "Host", advertise: false)
        try await until { host.localAdvertisement != nil }
        let token = UUID()
        try bo.join(XCTUnwrap(host.localAdvertisement), name: "Bo", token: token)
        try await until { bo.status == .joined }
        bo.background()
        try await until { host.snapshot?.seats[1].status == .disconnected }
        try host.openSeat(at: 1)
        try chen.join(XCTUnwrap(host.localAdvertisement), name: "Chen", token: UUID())
        try await until { chen.status == .joined }
        chen.background()
        try await until { host.snapshot?.seats[1].status == .disconnected }
        XCTAssertEqual(host.localAdvertisement?.admission, .returning)
        bo.foreground()
        try await until { bo.error == .joinRejected }
        XCTAssertNil(bo.rejectedRoomID)
        try bo.join(XCTUnwrap(host.localAdvertisement), name: "Bo", token: token)
        try await until { bo.error == .joinRejected }
        XCTAssertNil(bo.rejectedRoomID)
        XCTAssertEqual(host.snapshot?.seats[1].name, "Chen")
    }

    @MainActor
    func testLostFirstSnapshotOnlyRejoinsAReservedSeat() async throws {
        for release in [false, true] {
            let host = CardSession.forCards(), guest = CardSession.forCards()
            defer { guest.leave(); host.leave() }
            let setup = TableSetup(game: CardTitle(.runFast), seats: 3, people: 2, rules: .fullWingsCountLast)
            let room = try CardMatch.room(host: "A", setup: setup, computerName: "CPU")
            try host.host(room, name: "A", advertise: false)
            try await until { host.localAdvertisement != nil }
            let token = UUID()
            try guest.join(XCTUnwrap(host.localAdvertisement), name: "B", token: token)
            // Lose the first reply after the host accepts the join, before the guest knows its seat.
            var missed = false
            try XCTUnwrap(guest.guest).received = { _, _ in missed = true }
            try await until { missed && host.snapshot?.seats[1].status == .connected }
            XCTAssertNil(guest.snapshot)
            guest.background()
            try await until { host.snapshot?.seats[1].status == .disconnected }
            if release { try host.openSeat(at: 1) }
            guest.foreground()
            try await until { guest.status == .failed || guest.status == .joined }
            if release {
                XCTAssertEqual(guest.error, .joinRejected)
                XCTAssertEqual(guest.rejectedRoomID, room.id)
                XCTAssertEqual(host.snapshot?.seats[1].status, .open)
                XCTAssertThrowsError(try host.start())
                try guest.join(XCTUnwrap(host.localAdvertisement), name: "B", token: token)
                try await until { guest.status == .joined }
            }
            XCTAssertEqual(guest.snapshot?.viewer, 1)
            try host.start()
            try await until { guest.snapshot?.phase == .playing }
            XCTAssertEqual(guest.snapshot?.game?.setup, setup)
        }
    }

    func testReplacementBeforeRematchClearsTributeAndLevelsButRejoinKeepsDeal() throws {
        for variant in [Variant.shangyou, .guandan, .tractor] {
            let count = variant.seats.lowerBound
            let setup = TableSetup(game: CardTitle(variant), seats: count, people: count,
                                   rules: variant == .shangyou ? .standard : variant.rulesets[1])
            var room = try CardMatch.room(host: "A", setup: setup, computerName: "CPU")
            let connections = (0..<count).map { _ in UUID() }
            let tokens = (0..<count).map { _ in UUID() }
            for i in 1..<count {
                try room.join(name: "Guest\(i)", token: tokens[i], connection: connections[i])
            }
            try room.start()
            while case .player(let seat) = room.game.turn {
                guard room.revision < 600 else { return XCTFail("Stuck in \(variant)") }
                let move = try XCTUnwrap(room.game.view(for: seat).computerMove())
                let action = RoomAction(revision: room.revision, move: move)
                if seat == 0 { try room.submitHost(action) }
                else { try room.submit(action, from: connections[seat]) }
            }
            room.disconnect(connections[1])
            try room.rematch(game: room.game.nextRound())
            XCTAssertEqual(room.phase, .lobby)
            XCTAssertNil(room.hostSnapshot.game)
            let saved = room.game
            XCTAssertEqual(saved.deal?.table.number, 2)
            var returning = try JSONDecoder().decode(GameRoom<CardMatch>.self, from: JSONEncoder().encode(room))
            XCTAssertTrue(returning.validCheckpoint)
            for i in 1..<count {
                try returning.join(name: "Guest\(i)", token: tokens[i], connection: connections[i])
            }
            XCTAssertFalse(returning.canConfigureFixedLobby)
            var changed = setup
            changed.rules = setup.rules == .standard ? variant.rulesets[1] : .standard
            XCTAssertThrowsError(try returning.configureFixedLobby(CardMatch(setup: changed),
                                                                  expectedRevision: returning.revision, computers: []))
            XCTAssertNil(returning.ruleReview)
            try returning.start()
            XCTAssertEqual(returning.game, saved)
            // Even a live takeover before the first move must preserve the exposed cards.
            let visible = returning.game.view(for: 0).player
            returning.disconnect(connections[2])
            try returning.replace(at: 2, name: "New", token: UUID(), connection: UUID())
            XCTAssertEqual(returning.game.view(for: 0).player?.hand, visible?.hand)
            XCTAssertEqual(returning.game.deal?.table.tribute, visible?.table.tribute)
            XCTAssertEqual(returning.game.deal?.table.levels, visible?.table.levels)

            try room.openSeat(at: 1)
            XCTAssertFalse(room.canConfigureFixedLobby)
            try room.join(name: "New", token: UUID(), connection: UUID())
            try room.start()
            let table = try XCTUnwrap(room.game.deal?.table)
            XCTAssertEqual(table.number, 1)
            XCTAssertEqual(table.scores, Array(repeating: 0, count: count))
            XCTAssertTrue(table.tribute.isEmpty)
            XCTAssertEqual(table.levels, [2, 2])
            XCTAssertEqual(table.dealer, 0)
            XCTAssertEqual(table.rules, setup.rules)
            XCTAssertEqual(try JSONDecoder().decode(CardMatch.self, from: JSONEncoder().encode(room.game)), room.game)
        }
    }

    func testRestoredFourHumanBigTwoLobbyCanAddComputers() throws {
        let old = try GameRoom(game: CardMatch(humanCount: 4), hostName: "A", allowsComputers: false)
        let data = try JSONEncoder().encode(old)
        var room = try JSONDecoder().decode(GameRoom<CardMatch>.self, from: data)
        XCTAssertFalse(room.allowsComputers)
        XCTAssertTrue(room.canConfigureFixedLobby)
        try room.configureFixedLobby(CardMatch(humanCount: 2), expectedRevision: room.revision,
                                     computers: ["C", "D"])
        XCTAssertEqual(room.seats.map(\.status), [.host, .open, .computer, .computer])
        XCTAssertEqual(room.id, old.id)
        let updated = try JSONDecoder().decode(GameRoom<CardMatch>.self, from: JSONEncoder().encode(room))
        XCTAssertTrue(updated.allowsComputers)
        XCTAssertEqual(updated.game.advertisedTitle, "big-two.2")
    }

    func testGuestReplacementKeepsTheCurrentHandsResultOnRematch() throws {
        let setup = TableSetup(game: CardTitle(.goldenFlower), seats: 2, people: 2)
        var room = try CardMatch.room(host: "A", setup: setup, computerName: "CPU")
        let guest = UUID()
        try room.join(name: "B", token: UUID(), connection: guest)
        try room.start()
        try room.submitHost(.init(revision: room.revision, move: .action(.peek)))
        room.disconnect(guest)
        try room.openSeat(at: 1)
        try room.replace(at: 1, name: "C", token: UUID(), connection: UUID())
        try room.submitHost(.init(revision: room.revision, move: .action(.fold)))
        XCTAssertEqual(room.game.deal?.table.scores, [-1, 1])
        try room.rematch(game: room.game.nextRound())
        XCTAssertEqual(room.game.deal?.table.scores, [-1, 1])
        XCTAssertEqual(room.game.deal?.table.number, 2)
    }

    @MainActor
    private func until(file: StaticString = #filePath, line: UInt = #line,
                       _ ready: () -> Bool) async throws {
        let deadline = ContinuousClock.now + .seconds(6)
        while !ready() {
            guard ContinuousClock.now < deadline else {
                XCTFail("Big Two clients did not converge", file: file, line: line)
                throw NearbyRoomError.unavailable
            }
            try await Task.sleep(for: .milliseconds(12))
        }
    }
}
