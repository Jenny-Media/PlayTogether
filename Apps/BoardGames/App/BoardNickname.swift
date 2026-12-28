import Foundation
import PlayTogetherUI

enum BoardNickname {
    static let storageKey = "board.nickname"
    typealias Draft = PlayerNickname.Draft
    typealias Suggestions = PlayerNickname.Suggestions

    static func prepareStoredName(in defaults: UserDefaults = .standard, language: GameLanguage = .current) {
        PlayerNickname.prepareStoredName(key: storageKey, in: defaults, language: language)
    }

    static func clean(_ raw: String) -> String {
        let name = PlayerNickname.roomName(raw)
        return name.isEmpty ? GameLanguage.text("棋友") : name
    }
}
