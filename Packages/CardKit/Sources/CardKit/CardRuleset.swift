/// Stable identifiers shared by the rule engines, room advertisements and saves.
/// Each engine accepts only the presets supported by the selected game.
public enum CardRuleset: String, Codable, CaseIterable, Sendable {
    case standard
    case lowAce = "v1-wheel"
    case distinctKickers = "v1-distinct"
    case fullWings = "v1-full"
    case countLast = "v1-last"
    case fullWingsCountLast = "v1-full-last"
    case higherTribute = "v1-high"
    case flatBottom = "v1-double"
    case noSweepBonus = "v1-rows"
    case noTribute = "v1-none"
    case equalSuits = "v1-equal"
    case openTeams = "v1-open"
    case shortGame = "v1-short"

    /// The two independent Run Fast options have a single stable ID when combined.
    public func includes(_ option: Self) -> Bool {
        self == option || (self == .fullWingsCountLast && (option == .fullWings || option == .countLast))
    }
}
