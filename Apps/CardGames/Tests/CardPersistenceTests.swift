import BigTwoCore
import CardKit
import PlayTogetherKit
import XCTest
@testable import CardGames

final class CardPersistenceTests: XCTestCase {
    @MainActor
    func testRelaunchKeepsPracticeAndProtectsUnreadableData() throws {
        let suite = "cards.test." + UUID().uuidString
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        func load() -> CardAccess { CardAccess(defaults: defaults, keychainService: nil) }
        let access = load()
        let match = CardMatch(humanCount: 1)
        XCTAssertTrue(access.beginPractice(key: "big-two", save: try JSONEncoder().encode(match)))
        let resumed = load()
        guard case .saved(let restored) = resumed.practice else { return XCTFail("Lost deal") }
        XCTAssertEqual(restored, match)
        XCTAssertEqual(resumed.remainingPractice, access.remainingPractice)
        let invalid = Data([0, 4, 1])
        resumed.savePractice(key: "big-two", save: invalid)
        guard case .unreadable = load().practice else { return XCTFail("Replaced unknown save") }
        defaults.set(invalid, forKey: CardAccess.archiveKey)
        guard case .unreadable = load().practice else { return XCTFail("Replaced unknown archive") }
        XCTAssertEqual(defaults.data(forKey: CardAccess.archiveKey + ".unreadable"), invalid)
    }

    @MainActor
    func testEachGameKeepsItsOwnPracticeSlotAndSharesTheAllowance() throws {
        let suite = "cards.test." + UUID().uuidString
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let access = CardAccess(defaults: defaults, keychainService: nil)
        let games = [CardTitle(.landlord), CardTitle(.runFast)]
        for game in games {
            let match = try CardMatch(setup: TableSetup(game: game, seats: game.seats, people: 1))
            XCTAssertTrue(access.commitPractice(key: game.id, save: try JSONEncoder().encode(match), starting: true))
        }
        let resumed = CardAccess(defaults: defaults, keychainService: nil)
        XCTAssertEqual(resumed.remainingPractice, 0)
        XCTAssertFalse(resumed.commitPractice(key: "big-two", save: Data(), starting: true))
        for game in games {
            guard case .saved(let value) = resumed.practice(for: game) else { return XCTFail("Missing practice") }
            XCTAssertEqual(value.setup.game, game)
            XCTAssertTrue(resumed.commitPractice(key: game.id, save: try JSONEncoder().encode(value), starting: false))
        }
        XCTAssertEqual(resumed.remainingPractice, 0)
    }

    func testCatalogAndAdvertisedRoomSizes() throws {
        XCTAssertEqual(CardTitle.all.count, 10)
        let setups = TableSetup.available
        XCTAssertEqual(Set(setups.map(\.advertisement)).count, setups.count)
        for setup in setups {
            XCTAssertEqual(TableSetup(advertisement: setup.advertisement), setup)
            let match = try CardMatch(setup: setup)
            XCTAssertEqual(match.setup, setup)
            let view = match.view(for: 1)
            XCTAssertEqual(view.setup, setup)
            XCTAssertEqual(try JSONDecoder().decode(CardPosition.self, from: JSONEncoder().encode(view)).setup, setup)
            XCTAssertEqual(match.advertisedTitle, setup.advertisement)
            XCTAssertEqual(try JSONDecoder().decode(CardMatch.self, from: JSONEncoder().encode(match)), match)
        }
        for value in ["landlord.3.1", "runFast.4.3", "goldenFlower.7.2", "unknown.2.2",
                      "runFast.3.3.v2-last", "big-two.4.v1-full", "runFast.3.3.standard"] {
            XCTAssertNil(TableSetup(advertisement: value))
        }
    }

    func testEveryEditorCombinationHasExactlyOneSupportedIdentifier() throws {
        for title in CardTitle.all {
            XCTAssertEqual(title.standardRoom.rules, .standard)
            let options = title.options.map(\.id)
            XCTAssertEqual(options.count, title.variant == .runFast ? 2 : 1)
            var reached = Set<CardRuleset>()
            for flags in 0..<(1 << options.count) {
                var setup = title.standardRoom
                for (index, option) in options.enumerated() {
                    setup.set(option, enabled: flags & (1 << index) != 0)
                }
                reached.insert(setup.rules)
                XCTAssertEqual(TableSetup(advertisement: setup.advertisement), setup)
                for (index, option) in options.enumerated() {
                    XCTAssertEqual(setup.rules.includes(option), flags & (1 << index) != 0)
                    setup.set(option, enabled: false)
                }
                XCTAssertEqual(setup, title.standardRoom)
            }
            XCTAssertEqual(reached, Set(title.rulesets))
            for invalid in CardRuleset.allCases where !reached.contains(invalid) {
                var setup = title.standardRoom
                setup.rules = invalid
                XCTAssertNil(TableSetup(advertisement: setup.advertisement))
                XCTAssertThrowsError(try CardMatch(setup: setup))
            }
        }
    }

    func testKeepValidGuestSeatAndBackupDamagedEntries() throws {
        let directory = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: directory) }
        let room = UUID()
        func token(_ key: UInt8) throws -> UUID {
            try CardReservation.token(room: room, hostKey: Data([key]), directory: directory)
        }
        let original = try token(1)
        let url = directory.appending(path: "card-seats-v1.json")
        let data = try Data(contentsOf: url)
        let broken = Data(data.dropLast()) + Data(",{}]".utf8)
        try broken.write(to: url)
        XCTAssertEqual(try token(1), original)
        let backup = try XCTUnwrap(try FileManager.default.contentsOfDirectory(at: directory,
            includingPropertiesForKeys: nil).first { $0.lastPathComponent.hasPrefix("card-seats-unreadable-") })
        XCTAssertEqual(try Data(contentsOf: backup), broken)
        XCTAssertNotEqual(try token(2), original)
        XCTAssertEqual(try token(1), original)
    }

    func testOnlyCardLinksAndRecognizedSeatCountsAreAccepted() throws {
        let id = UUID()
        XCTAssertEqual(CardInvite.id(from: try XCTUnwrap(URL(string: CardInvite.url(for: id)))), id)
        for scheme in ["board-games", "fuzhou-mahjong", "https"] {
            XCTAssertNil(CardInvite.id(from: try XCTUnwrap(URL(string: "\(scheme)://join/\(id)"))))
        }
        for count in 2...4 { XCTAssertEqual(TableSetup(advertisement: "big-two.\(count)")?.people, count) }
        XCTAssertNil(TableSetup(advertisement: "big-two.1"))
        XCTAssertNil(TableSetup(advertisement: "big-two.5"))
    }

    func testPermanentReplacementResetsScoresAndRejoinKeepsThem() throws {
        var room = try CardMatch.room(host: "A", humanCount: 2, computerName: "CPU")
        let token = UUID(), guest = UUID()
        try room.join(name: "A", token: token, connection: guest)
        let labels = room.seats.map { CardNickname.label(for: $0, among: room.seats) }
        XCTAssertEqual(Set(labels).count, 4)
        try room.start()
        while let seat = room.game.board?.turn {
            let action = RoomAction(revision: room.revision, move: CardMove(try XCTUnwrap(room.game.board?.computerMove())))
            if seat == 0 { try room.submitHost(action) }
            else if seat == 1 { try room.submit(action, from: guest) }
            else { try room.submitComputer(action, at: seat) }
        }
        let next = try room.game.nextRound()
        var left = room
        try left.leave(guest)
        let data = try JSONEncoder().encode(left)
        left = try JSONDecoder().decode(GameRoom<CardMatch>.self, from: data)
        let result = try XCTUnwrap(left.hostSnapshot.resultSeats)
        XCTAssertEqual(result.map { CardNickname.label(for: $0, among: result) }, labels)
        XCTAssertEqual(left.game.board?.winner, room.game.board?.winner)
        XCTAssertEqual(left.game.board?.scores, room.game.board?.scores)
        XCTAssertEqual(left.hostSnapshot.seats[1].status, .open)
        try left.rematch(game: next)
        XCTAssertNil(left.hostSnapshot.resultSeats)
        try left.join(name: "B", token: UUID(), connection: UUID())
        XCTAssertEqual(left.game.board?.handNumber, 1)
        XCTAssertEqual(left.game.board?.scores, [0, 0, 0, 0])
        try room.rematch(game: next)
        room.disconnect(guest)
        try room.join(name: "A", token: token, connection: guest)
        XCTAssertEqual(room.game, next)
        XCTAssertNotEqual(room.game.board?.scores, [0, 0, 0, 0])
        room.disconnect(guest)
        try room.replace(at: 1, name: "B", token: UUID(), connection: UUID())
        XCTAssertEqual(room.game.board?.scores, [0, 0, 0, 0])
        XCTAssertEqual(room.game.board?.turn, next.board?.turn)
        for seat in 0..<4 {
            XCTAssertEqual(room.game.view(for: seat).visible?.hand, next.view(for: seat).visible?.hand)
        }
    }
}
