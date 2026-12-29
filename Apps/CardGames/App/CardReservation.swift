import Foundation
import PlayTogetherKit
import PlayTogetherUI

enum CardNickname {
    static let storageKey = "card.nickname"

    static func prepareStoredName(in defaults: UserDefaults, language: GameLanguage = .current) {
        PlayerNickname.prepareStoredName(key: storageKey, in: defaults, language: language)
    }

    /// Localize first. A translated computer name or "You" can match a nickname
    /// even when all of the names stored by the host are distinct.
    static func labels(for seats: [RoomSeat], viewer: Int? = nil, humanCount: Int? = nil) -> [String] {
        let names = seats.map { seat in
            if seat.id == viewer { return GameLanguage.text("你") }
            if seat.status == .computer, let humanCount {
                return GameLanguage.text("电脑 \(seat.id - humanCount + 1)")
            }
            guard let name = seat.name, !name.isEmpty else { return GameLanguage.text("玩家 \(seat.id + 1)") }
            return name
        }
        // In a game, even distinct names can truncate to the same text on narrow
        // seats. Use the same leading seat number on the table and in actions.
        guard viewer != nil || Set(names).count < names.count else { return names }
        // Number the whole roster so another nickname cannot impersonate a numbered entry.
        return zip(seats, names).map { seat, name in "\(seat.id + 1) · \(name)" }
    }

    static func clean(_ raw: String) -> String {
        let name = PlayerNickname.roomName(raw)
        return name.isEmpty ? GameLanguage.text("牌友") : name
    }
}

enum CardReservation {
    static func historyDirectory(run: String?) -> URL {
        guard let run else { return .applicationSupportDirectory }
        return URL.temporaryDirectory.appending(path: "CardGames.UITests").appending(path: run)
    }

    @MainActor static func canSwitch(to room: NearbyService.Advertisement) -> Bool {
        NearbySeatHistory.card.canSwitch(to: room, directory: historyDirectory(run: CardTestRun.id))
    }

    @MainActor static func token(for room: NearbyService.Advertisement) throws -> UUID {
        try NearbySeatHistory.card.token(for: room, directory: historyDirectory(run: CardTestRun.id))
    }

    static func token(room: UUID, hostKey: Data, directory: URL) throws -> UUID {
        try NearbySeatHistory.card.token(room: room, hostKey: hostKey, directory: directory)
    }
}
