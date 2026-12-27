import Foundation

public enum RoomTurn: Equatable, Sendable {
    case player(Int)
    /// All participants may submit once against the same starting revision.
    case simultaneous(Set<Int>)
    case finished
}

/// A host-owned value with independent copies. Reject illegal moves by throwing.
/// In a simultaneous turn, keep decisions private until all participants have acted.
public protocol RoomGame: Codable, Sendable {
    associatedtype Move: Codable & Sendable
    associatedtype View: Codable & Sendable

    var seatCount: Int { get }
    /// Public title and rules identifier. This is visible while the board is still private.
    var lobbyTitle: String? { get }
    /// Fixed lobbies may require seated guests to approve changes to this value.
    /// Exclude changes that only resize the room.
    var lobbyRulesID: String? { get }
    /// A fixed table whose earlier saves disabled bots when every seat was human
    /// can opt into changing that choice while editing its waiting room.
    var canEnableLobbyComputers: Bool { get }
    /// A room with drop-in players can fill active vacancies before waiting seats.
    /// Fixed rosters keep their original arrival order.
    var fillActiveSeatsFirst: Bool { get }
    /// Required throughout the round, even between turns. Only waiting members may be absent.
    func requiresPlayer(at seat: Int) -> Bool
    var turn: RoomTurn { get }
    /// Change this ID between simultaneous decisions if resolution can occur before everyone acts.
    /// The default expects the whole group to finish choosing before another decision begins.
    var decisionID: Int? { get }
    func view(for seat: Int) -> View
    /// Games supporting fresh arrivals may supply a redacted view after seat reuse.
    var unseatedView: View? { get }
    var publicResult: View? { get }
    var publicOutcome: RoomOutcome? { get }
    /// Opt in for game-specific actions such as resignation.
    func allowsOutOfTurn(_ move: Move, by seat: Int) -> Bool
    /// Expire offers made by or addressed to a different player. A temporary
    /// disconnect keeps both the reservation and the current offers.
    mutating func cancelOffers(involving seat: Int)
    /// A waiting rematch can still discard its private deal when the roster changes.
    mutating func changeLobbyOccupant(at seat: Int) throws
    mutating func apply(_ move: Move, by seat: Int) throws
}

public extension RoomGame {
    var unseatedView: View? { nil }
    var publicResult: View? { nil }
    var publicOutcome: RoomOutcome? { nil }
    var lobbyTitle: String? { nil }
    var lobbyRulesID: String? { nil }
    var fillActiveSeatsFirst: Bool { false }
    var canEnableLobbyComputers: Bool { false }
    func requiresPlayer(at seat: Int) -> Bool { true }
    var decisionID: Int? { nil }
    func allowsOutOfTurn(_ move: Move, by seat: Int) -> Bool { false }
    mutating func cancelOffers(involving seat: Int) {}
    mutating func changeLobbyOccupant(at seat: Int) throws { cancelOffers(involving: seat) }
}

public enum RoomPhase: String, Codable, Sendable {
    case lobby, playing, paused, finished
}

public struct RoomSeat: Identifiable, Equatable, Codable, Sendable {
    public enum Status: String, Codable, Sendable {
        case host, open, connected, disconnected, computer
    }

    public let id: Int
    public let team: Int?
    public let name: String?
    public let status: Status
    /// A public identity, independent of the private reservation credential.
    public internal(set) var membershipID: UUID?
}

/// A guest never chooses the acting seat. The host derives it from the receiving channel.
public struct RoomAction<Move: Codable & Sendable>: Codable, Sendable {
    public let id: UUID
    public let revision: Int
    public let move: Move

    public init(id: UUID = UUID(), revision: Int, move: Move) {
        self.id = id
        self.revision = revision
        self.move = move
    }
}

public struct RoomReceipt: Equatable, Codable, Sendable {
    public let id: UUID
    public let revision: Int
}

/// A new choice invalidates confirmations in flight, even on a change back to the original rules.
public struct LobbyRuleReview: Codable, Sendable {
    public let id: UUID
    public fileprivate(set) var seats: Set<Int>
}

public struct RoomSnapshot<View: Codable & Sendable>: Codable, Sendable {
    public let roomID: UUID
    public let revision: Int
    public let phase: RoomPhase
    public let seats: [RoomSeat]
    /// Public roster at the finish, for results only. Use seats for live reservations.
    public let resultSeats: [RoomSeat]?
    public let viewer: Int
    public let canAct: Bool
    public let lastReceipt: RoomReceipt?
    public let lobbyTitle: String?
    public let waitingSeats: [Int]?
    /// Hidden until the host commits the seating arrangement.
    public let game: View?
    public internal(set) var unified: UnifiedRoomState?
    public internal(set) var publicResult: View?
    public internal(set) var ruleReview: LobbyRuleReview?
}

public enum RoomError: Error, Equatable {
    case invalidConfiguration, unavailableSeat, alreadyConnected, unknownConnection
    case computersDisabled, notReady, notPlaying, duplicateAction, staleRevision, outOfTurn
}

/// Keep this value and its encoded save on the host. Send only the snapshot for each connection.
/// Seat zero is the host. All other seats may be held by guests or, if enabled, computers.
public struct GameRoom<Game: RoomGame>: Codable, Sendable {
    public let id: UUID
    public private(set) var allowsComputers: Bool
    public private(set) var game: Game
    public private(set) var revision = 0
    public private(set) var ruleReview: LobbyRuleReview?
    public private(set) var unified: UnifiedRoomState?

    private enum Occupant: Codable, Sendable {
        case host(String), open, guest(String, UUID), computer(String)
    }

    private var occupants: [Occupant]
    private var teams: [Int?]
    private var started = false
    private var resultSeats: [RoomSeat]?
    // Only the host keeps this history. An older fixed-table guest sends the
    // same request for an automatic retry and for a deliberate new join.
    private var releasedTokens: Set<UUID>?
    private var connections: [Int: UUID] = [:]
    private var accepted: Set<UUID> = []
    private var receipts: [Int: RoomReceipt] = [:]
    private var submitted: Set<Int> = []
    private var turnRevision = 0

    // Connections are process-local. Restoring a host save reserves every guest seat offline.
    private enum CodingKeys: CodingKey {
        case id, allowsComputers, game, revision, occupants, teams, started
        case accepted, receipts, submitted, turnRevision, resultSeats, unified, ruleReview, releasedTokens
    }

    public init(id: UUID = UUID(), game: Game, hostName: String, teams: [Int?]? = nil,
                allowsComputers: Bool = false, humanCapacity: Int? = nil) throws {
        guard game.seatCount >= 2, (teams?.count ?? game.seatCount) == game.seatCount,
              Self.validTurn(game, seats: game.seatCount), game.turn != .finished else {
            throw RoomError.invalidConfiguration
        }
        self.id = id
        self.game = game
        if let humanCapacity {
            guard (2...game.seatCount).contains(humanCapacity), game.unseatedView != nil else {
                throw RoomError.invalidConfiguration
            }
            unified = UnifiedRoomState(capacity: humanCapacity)
        }
        self.allowsComputers = allowsComputers
        self.teams = teams ?? Array(repeating: nil, count: game.seatCount)
        occupants = [.host(hostName)] + Array(repeating: .open, count: game.seatCount - 1)
    }

    private static func validTurn(_ game: Game, seats: Int) -> Bool {
        guard game.seatCount == seats else { return false }
        func isPlayer(_ seat: Int) -> Bool {
            (0..<seats).contains(seat) && game.requiresPlayer(at: seat)
        }
        switch game.turn {
        case .player(let seat): return isPlayer(seat)
        case .simultaneous(let players): return !players.isEmpty && players.allSatisfy(isPlayer)
        case .finished: return true
        }
    }

    /// Check structural invariants before deriving any views from a decoded save.
    var validCheckpoint: Bool {
        guard occupants.count >= 2, teams.count == occupants.count, connections.isEmpty,
              Self.validTurn(game, seats: occupants.count), case .host = occupants[0],
              revision >= 0, revision < Int.max - occupants.count, (0...revision).contains(turnRevision),
              accepted.count <= revision, submitted.allSatisfy(occupants.indices.contains),
              started || (game.turn != .finished && submitted.isEmpty) else { return false }
        if let ruleReview {
            guard !started, unified == nil, game.lobbyRulesID != nil, !ruleReview.seats.isEmpty,
                  ruleReview.seats.allSatisfy({ index in
                      guard occupants.indices.contains(index), case .guest = occupants[index] else { return false }
                      return true
                  }) else { return false }
        }
        if let resultSeats {
            guard phase == .finished, resultSeats.map(\.id) == Array(occupants.indices),
                  resultSeats.map(\.team) == teams else { return false }
        }
        if let unified {
            guard (2...occupants.count).contains(unified.capacity),
                  unified.valid(seats: seats, revision: revision), game.unseatedView != nil else { return false }
        }
        var tokens = Set<UUID>()
        for occupant in occupants.dropFirst() {
            switch occupant {
            case .host: return false
            case .computer where !allowsComputers: return false
            case .guest(_, let token) where !tokens.insert(token).inserted: return false
            default: break
            }
        }
        if let releasedTokens {
            guard unified == nil, game.lobbyRulesID != nil, releasedTokens.isDisjoint(with: tokens) else { return false }
        }
        return receipts.allSatisfy { seat, receipt in
            occupants.indices.contains(seat) && accepted.contains(receipt.id)
                && receipt.revision > 0 && receipt.revision <= revision
        }
    }

    public var seats: [RoomSeat] {
        occupants.enumerated().map { index, occupant in
            let name: String?
            let status: RoomSeat.Status
            switch occupant {
            case .host(let label): (name, status) = (label, .host)
            case .open: (name, status) = (nil, .open)
            case .guest(let label, _):
                (name, status) = (label, connections[index] == nil ? .disconnected : .connected)
            case .computer(let label): (name, status) = (label, .computer)
            }
            return RoomSeat(id: index, team: teams[index], name: name, status: status,
                            membershipID: unified?.members[index])
        }
    }

    private var ready: Bool {
        !seats.contains { seat in
            (seat.status == .open || seat.status == .disconnected) && game.requiresPlayer(at: seat.id)
        }
    }

    public var phase: RoomPhase {
        guard started else { return .lobby }
        if game.turn == .finished { return .finished }
        return ready ? .playing : .paused
    }

    /// A guest generates and persists a fresh token for this room before sending its first join.
    @discardableResult
    public mutating func join(name: String, token: UUID, connection: UUID) throws -> Int {
        guard !connections.values.contains(connection) else { throw RoomError.alreadyConnected }
        if let seat = reservation(for: token) {
            guard connections[seat] == nil else { throw RoomError.alreadyConnected }
            connections[seat] = connection
            seatingChanged(at: seat)
            return seat
        }
        if let unified {
            guard let vacancy = seats.prefix(unified.capacity).first(where: canAdmit) else {
                throw RoomError.unavailableSeat
            }
            let seat = vacancy.id
            occupants[seat] = .guest(name, token)
            self.unified?.members[seat] = UUID()
            connections[seat] = connection
            seatingChanged(at: seat)
            return seat
        }
        let vacant = seats.filter { $0.status == .open }
        let active = game.fillActiveSeatsFirst ? vacant.first(where: { game.requiresPlayer(at: $0.id) }) : nil
        guard !started, let seat = active ?? vacant.first else {
            throw RoomError.unavailableSeat
        }
        try replace(at: seat.id, name: name, token: token, connection: connection)
        return seat.id
    }

    func canAdmit(_ seat: RoomSeat) -> Bool {
        guard let state = unified, seat.id < state.capacity, seat.status == .open else { return false }
        return !started || phase == .finished || !game.requiresPlayer(at: seat.id)
    }

    mutating func setWish(_ wish: RoomWish, epoch: UUID, from connection: UUID) throws {
        let id = try seat(for: connection)
        guard let state = unified, state.epoch == epoch,
              !started || phase == .finished || !game.requiresPlayer(at: id) else {
            throw RoomError.staleRevision
        }
        var entry = state.preferences[id] ?? RoomPreference()
        switch wish {
        case .play(let yes):
            entry.wantsSeat = yes
            if yes { entry.resting = false }
        case .rest(let yes):
            entry.resting = yes
            if yes { entry.wantsSeat = false }
        case .suggest(let title):
            guard (title?.utf8.count ?? 0) <= 32 else { throw RoomError.invalidConfiguration }
            entry.suggestion = title
        }
        unified?.preferences[id] = entry
        revision += 1
    }

    /// A waiting rematch is also a lobby. Every completed hand has an accepted
    /// move, and those IDs survive rematches, seat releases and host restores.
    public var canConfigureFixedLobby: Bool {
        unified == nil && !started && accepted.isEmpty
    }

    /// Change the initial fixed-seat table without dropping guests or their reservations.
    mutating func configureFixedLobby(_ next: Game, expectedRevision: Int, computers: [String]) throws {
        let humans = next.seatCount - computers.count
        let members = occupants.indices.filter { index in
            switch occupants[index] {
            case .host, .guest: true
            case .open, .computer: false
            }
        }
        guard canConfigureFixedLobby, revision == expectedRevision, humans >= 2,
              teams.allSatisfy({ $0 == nil }), computers.isEmpty || allowsComputers || game.canEnableLobbyComputers,
              next.turn != .finished, Self.validTurn(next, seats: next.seatCount), members.count <= humans
        else { throw RoomError.notReady }
        // Keep seat numbers unless a guest would fall outside the new human seats.
        // In that case close gaps in order, moving all per-seat state together.
        let compact = members.contains { $0 >= humans }
        var updated = [Occupant](repeating: .open, count: humans)
        var newConnections = [Int: UUID]()
        var newReceipts = [Int: RoomReceipt]()
        var pending = Set<Int>()
        let changed = game.lobbyRulesID != next.lobbyRulesID
        for (offset, old) in members.enumerated() {
            let seat = compact ? offset : old
            updated[seat] = occupants[old]
            newConnections[seat] = connections[old]
            newReceipts[seat] = receipts[old]
            if old != 0 && (changed || ruleReview?.seats.contains(old) == true) {
                pending.insert(seat)
            }
        }
        if game.canEnableLobbyComputers { allowsComputers = true }
        occupants = updated + computers.map(Occupant.computer)
        teams = Array(repeating: nil, count: next.seatCount)
        connections = newConnections
        receipts = newReceipts
        if changed {
            ruleReview = pending.isEmpty ? nil : LobbyRuleReview(id: UUID(), seats: pending)
        } else {
            ruleReview?.seats = pending
        }
        game = next
        seatingChanged()
    }

    mutating func confirmLobbyRules(_ id: UUID, from connection: UUID) throws {
        let seat = try seat(for: connection)
        guard !started, ruleReview?.id == id, ruleReview?.seats.contains(seat) == true else {
            throw RoomError.staleRevision
        }
        clearReview(at: seat)
        seatingChanged()
    }

    private mutating func clearReview(at seat: Int) {
        ruleReview?.seats.remove(seat)
        if ruleReview?.seats.isEmpty == true { ruleReview = nil }
    }

    /// Change a waiting room's rules without starting a round or changing any membership.
    public mutating func configureUnifiedLobby(_ next: Game, expectedRevision: Int) throws {
        guard let state = unified, phase == .lobby, revision == expectedRevision,
              next.unseatedView != nil, Self.validTurn(next, seats: occupants.count), next.turn != .finished,
              !occupants.indices.dropFirst(state.capacity).contains(where: { next.requiresPlayer(at: $0) })
        else { throw RoomError.notReady }
        // A stopped round can still have computer seats. New bots are chosen at start.
        for index in occupants.indices.dropFirst(state.capacity) {
            occupants[index] = .open
            receipts[index] = nil
        }
        game = next
        unified?.epoch = UUID()
        unified?.stopped = false
        seatingChanged()
    }

    /// Validate the entire selection before discarding the previous result, even for a rematch.
    public mutating func startUnifiedRound(_ next: Game, expectedRevision: Int,
                                           computers: [String]) throws {
        guard let state = unified, revision == expectedRevision, phase == .lobby || phase == .finished,
              next.unseatedView != nil, Self.validTurn(next, seats: occupants.count), next.turn != .finished,
              computers.isEmpty || allowsComputers, computers.count <= occupants.count - state.capacity else {
            throw RoomError.notReady
        }
        let selected = seats.prefix(state.capacity).filter { next.requiresPlayer(at: $0.id) }
        guard selected.count >= 2, selected.allSatisfy({ seat in
            (seat.status == .host || seat.status == .connected) &&
                state.preferences[seat.id]?.resting != true
        }) else { throw RoomError.notReady }
        let bots = occupants.indices.dropFirst(state.capacity).filter { next.requiresPlayer(at: $0) }
        guard Array(bots) == Array(state.capacity..<(state.capacity + computers.count)) else {
            throw RoomError.invalidConfiguration
        }
        for index in occupants.indices.dropFirst(state.capacity) {
            let offset = index - state.capacity
            occupants[index] = offset < computers.count ? .computer(computers[offset]) : .open
            receipts[index] = nil
        }
        for (id, value) in state.preferences {
            var entry = value
            entry.suggestion = nil
            if next.requiresPlayer(at: id) { entry.wantsSeat = false; entry.waited = 0 }
            unified?.preferences[id] = entry
        }
        game = next
        resultSeats = nil
        submitted.removeAll()
        receipts[0] = nil
        started = true
        unified?.stopped = false
        unified?.epoch = UUID()
        seatingChanged()
    }

    /// End only this round. The old position stays private and cannot be restarted.
    public mutating func stopUnifiedRound(epoch: UUID) throws {
        guard unified?.epoch == epoch, started, phase != .finished else { throw RoomError.staleRevision }
        started = false
        submitted.removeAll()
        unified?.epoch = UUID()
        unified?.stopped = true
        seatingChanged()
    }

    var needsLobbyProtection: Bool { ruleReview != nil || releasedTokens != nil }

    func wasReleased(_ token: UUID) -> Bool { releasedTokens?.contains(token) == true }

    private mutating func recordRelease(at seat: Int) {
        guard unified == nil, game.lobbyRulesID != nil, case .guest(_, let token) = occupants[seat] else { return }
        if releasedTokens == nil { releasedTokens = [] }
        releasedTokens?.insert(token)
    }

    func reservation(for token: UUID) -> Int? {
        occupants.firstIndex { occupant in
            if case .guest(_, let saved) = occupant { return saved == token }
            return false
        }
    }

    private func seat(for connection: UUID) throws -> Int {
        guard let seat = connections.first(where: { $0.value == connection })?.key else {
            throw RoomError.unknownConnection
        }
        return seat
    }

    public mutating func disconnect(_ connection: UUID) {
        guard let seat = try? seat(for: connection) else { return }
        connections[seat] = nil
        seatingChanged(at: seat)
    }

    public mutating func leave(_ connection: UUID) throws {
        try release(seat(for: connection))
    }

    /// Explicit host decision to release an offline guest's reservation.
    public mutating func openSeat(at seat: Int) throws {
        guard occupants.indices.contains(seat), seats[seat].status == .disconnected,
              unified == nil || phase == .lobby || phase == .finished else {
            throw RoomError.unavailableSeat
        }
        try release(seat, byHost: true)
    }

    private mutating func changingOccupant(at seat: Int) throws {
        if started { game.cancelOffers(involving: seat) }
        else { try game.changeLobbyOccupant(at: seat) }
    }

    private mutating func release(_ seat: Int, byHost: Bool = false) throws {
        // Checkpoints from earlier builds may predate the frozen result roster.
        if phase == .finished, resultSeats == nil { resultSeats = seats }
        if unified == nil || (started && phase != .finished && game.requiresPlayer(at: seat)) {
            try changingOccupant(at: seat)
        }
        if byHost { recordRelease(at: seat) }
        unified?.members[seat] = nil
        unified?.preferences[seat] = nil
        connections[seat] = nil
        clearReview(at: seat)
        occupants[seat] = .open
        receipts[seat] = nil
        seatingChanged(at: seat)
    }

    /// Only the host may deliberately transfer a vacant or disconnected player's position.
    public mutating func replace(at seat: Int, name: String, token: UUID, connection: UUID) throws {
        try checkReplacement(at: seat)
        guard reservation(for: token) == nil, !connections.values.contains(connection) else {
            throw RoomError.alreadyConnected
        }
        try changingOccupant(at: seat)
        recordRelease(at: seat)
        clearReview(at: seat)
        releasedTokens?.remove(token)
        if releasedTokens?.isEmpty == true { releasedTokens = nil }
        occupants[seat] = .guest(name, token)
        connections[seat] = connection
        receipts[seat] = nil
        seatingChanged()
    }

    public mutating func addComputer(at seat: Int, name: String) throws {
        guard allowsComputers else { throw RoomError.computersDisabled }
        try checkReplacement(at: seat)
        try changingOccupant(at: seat)
        recordRelease(at: seat)
        clearReview(at: seat)
        occupants[seat] = .computer(name)
        receipts[seat] = nil
        seatingChanged()
    }

    private func checkReplacement(at seat: Int) throws {
        guard unified == nil, occupants.indices.contains(seat), phase != .finished,
              [RoomSeat.Status.open, .disconnected].contains(seats[seat].status) else {
            throw RoomError.unavailableSeat
        }
    }

    public mutating func start() throws {
        guard unified == nil, !started, ruleReview == nil, ready, game.turn != .finished else { throw RoomError.notReady }
        started = true
        seatingChanged()
    }

    /// Keep reservations and teams. Missing players in the next game return the room to the lobby.
    public mutating func rematch(game next: Game) throws {
        guard unified == nil, phase == .finished, next.lobbyRulesID == game.lobbyRulesID else { throw RoomError.notReady }
        guard Self.validTurn(next, seats: occupants.count), next.turn != .finished else {
            throw RoomError.invalidConfiguration
        }
        game = next
        resultSeats = nil
        started = ready
        submitted.removeAll()
        // A guest may still be waiting for the final action's acknowledgement when reconnecting.
        for seat in seats where seat.status == .host || seat.status == .computer { receipts[seat.id] = nil }
        seatingChanged()
    }

    private mutating func seatingChanged(at seat: Int? = nil) {
        revision += 1
        if unified != nil, let seat, started, !game.requiresPlayer(at: seat) { return }
        turnRevision = revision
        unified?.playRevision = revision
    }

    public var hostSnapshot: RoomSnapshot<Game.View> { snapshot(viewer: 0) }

    public func snapshot(for connection: UUID) throws -> RoomSnapshot<Game.View> {
        try snapshot(viewer: seat(for: connection))
    }

    private func snapshot(viewer: Int) -> RoomSnapshot<Game.View> {
        let waiting = occupants.indices.filter { !game.requiresPlayer(at: $0) }
        let roster = seats
        let differentMember = unified != nil && resultSeats != nil &&
            resultSeats?.first(where: { $0.id == viewer })?.membershipID != roster[viewer].membershipID
        var state = unified
        if phase == .playing, case .player(let member) = game.turn { state?.turnMember = member }
        if phase == .finished { state?.outcome = game.publicOutcome }
        return RoomSnapshot(roomID: id, revision: revision, phase: phase, seats: roster,
                     resultSeats: resultSeats, viewer: viewer,
                     canAct: phase == .playing && canAct(viewer), lastReceipt: receipts[viewer],
                     lobbyTitle: game.lobbyTitle, waitingSeats: waiting.isEmpty ? nil : waiting,
                     game: !started ? nil : differentMember ? game.unseatedView : game.view(for: viewer),
                     unified: state, publicResult: phase == .finished && state != nil &&
                        (differentMember || !game.requiresPlayer(at: viewer)) ? game.publicResult : nil,
                     ruleReview: ruleReview)
    }

    @discardableResult
    public mutating func submitHost(_ action: RoomAction<Game.Move>) throws -> RoomReceipt {
        try submit(action, by: 0)
    }

    @discardableResult
    public mutating func submit(_ action: RoomAction<Game.Move>, from connection: UUID) throws -> RoomReceipt {
        let seat = try seat(for: connection)
        return try submit(action, by: seat)
    }

    @discardableResult
    public mutating func submitComputer(_ action: RoomAction<Game.Move>, at seat: Int) throws -> RoomReceipt {
        guard occupants.indices.contains(seat), case .computer = occupants[seat] else {
            throw RoomError.unavailableSeat
        }
        return try submit(action, by: seat)
    }

    private func canAct(_ seat: Int) -> Bool {
        switch game.turn {
        case .player(let active): active == seat
        case .simultaneous(let players): players.contains(seat) && !submitted.contains(seat)
        case .finished: false
        }
    }

    private mutating func submit(_ action: RoomAction<Game.Move>, by seat: Int) throws -> RoomReceipt {
        guard !accepted.contains(action.id) else { throw RoomError.duplicateAction }
        guard phase == .playing else { throw RoomError.notPlaying }
        guard turnRevision <= action.revision, action.revision <= revision else { throw RoomError.staleRevision }
        guard canAct(seat) || game.allowsOutOfTurn(action.move, by: seat) else {
            throw RoomError.outOfTurn
        }

        var next = game
        try next.apply(action.move, by: seat)
        guard Self.validTurn(next, seats: occupants.count) else { throw RoomError.invalidConfiguration }
        revision += 1
        if case .simultaneous(let players) = game.turn, case .simultaneous(let following) = next.turn,
           game.decisionID == next.decisionID {
            submitted.insert(seat)
            // Rules may report the full group or just the players still choosing.
            let remaining = players.subtracting(submitted)
            if remaining.isEmpty || following.subtracting(submitted) != remaining {
                submitted.removeAll()
                turnRevision = revision
            }
        } else {
            submitted.removeAll()
            turnRevision = revision
        }
        game = next
        unified?.playRevision = revision
        if next.turn == .finished {
            resultSeats = seats
            if let state = unified {
                for id in state.members.keys where !game.requiresPlayer(at: id) && connections[id] != nil {
                    unified?.preferences[id, default: RoomPreference()].waitOneRound()
                }
            }
        }
        let receipt = RoomReceipt(id: action.id, revision: revision)
        accepted.insert(action.id)
        receipts[seat] = receipt
        return receipt
    }
}
