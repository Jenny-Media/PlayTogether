/// Local policy for computer players. It never changes a game's rules or save format.
public enum BoardDifficulty: String, Codable, Sendable, CaseIterable {
    case easy, medium, hard, expert

    /// Levels available in every game.
    public static let standard: [Self] = [.easy, .medium, .hard]

    /// Treat an unsupported Expert request as the strongest available level.
    public var standardLevel: Self { self == .expert ? .hard : self }
}
