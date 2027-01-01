#if DEBUG && targetEnvironment(simulator)
import SwiftUI
import GoCore
import GomokuCore
import JunqiCore
@_spi(Testing) import PlayTogetherKit

// Exercise the real practice write and retry path. Only the first completed
// round is dropped, in a disposable simulator-only store.
private final class ScoringDefaults: UserDefaults {
    private var failed = false

    override func set(_ value: Any?, forKey name: String) {
        if !failed, name == BoardAccess.archiveKey, let data = value as? Data,
           let archive = try? JSONDecoder().decode(BoardAccess.Archive.self, from: data),
           let save = archive.saves.values.first,
           let game = try? JSONDecoder().decode(BoardRound.self, from: save),
           game.turn == .finished {
            failed = true
            return
        }
        super.set(value, forKey: name)
    }
}

struct YashiCapture: View {
    let frame: String
    let access: BoardAccess
    @Environment(\.dynamicTypeSize) private var systemSize
    @Environment(FreeBoardSpace.self) private var space
    @State private var host = GroupSession.forGroups()
    @State private var other = GroupSession.forGroups()
    @State private var guest = GroupSession.forGroups()
    @State private var history: BoardHistory?
    @State private var show = false
    @State private var entered = false
    @State private var closed = false
    @State private var scoringAccess: BoardAccess?

    // Keep the live Home flow for tests that need to look down at the
    // attached strip. The same Tilt fixture is used for direct game launches.
    private var home: Bool { frame == "home" || frame == "homeTilt" }
    private var watchingXiangqi: Bool { frame == "watchXiangqi" || frame == "watchXiangqiTilt" }
    private var watchedGame: BoardTitle? {
        if watchingXiangqi { return .xiangqi }
        if frame == "watch" || frame == "watchTilt" { return .go }
        guard frame.hasPrefix("watch-") else { return nil }
        return BoardTitle(rawValue: frame.dropFirst(6).replacingOccurrences(of: "Tilt", with: ""))
    }
    private var watching: Bool { watchedGame != nil }
    private var deploymentRoom: Bool { frame == "junqiWaiting" || frame == "junqiDeploy" }
    private var armyTeams: Bool { frame == "junqiTeamsTilt" }
    private var title: BoardTitle {
        if armyTeams { return .junqi }
        if frame.hasPrefix("xiangqi") { return .xiangqi }
        return BoardTitle(rawValue: frame.replacingOccurrences(of: "Tilt", with: "")) ?? .go
    }
    private var size: GoSize {
        if frame == "goScoringTilt" || frame == "goRetryTilt" { return .nine }
        return frame == "dense" ? .nineteen : .thirteen
    }
    private let points = [14,15,27,16,28,29,41,30,42,53,22,37,62,49,76,63,75,89,118,102,132,120,131,145,144,133,68,140,35,154]

    private var practice: Bool { ProcessInfo.processInfo.arguments.contains("--practice-view") }

    private var round: BoardRound {
        if title == .go {
            var game = GoGame(size: size)
            if frame == "goScoringTilt" || frame == "goRetryTilt" {
                for move in [GoMove.place(58), .place(67), .pass, .pass, .mark(58)] {
                    if let side = game.turn { _ = game.play(move, by: side) }
                }
            } else if size == .thirteen {
                for i in points { if let side = game.turn { _ = game.play(.place(i), by: side) } }
            }
            return .go(GoMatch(board: game))
        }
        if title == .gomoku {
            var game = BoardTitle.gomoku.newRound()
            for (n, i) in [112,113,97,96,127,128,98,99,142,82,126,141].enumerated() {
                try? game.apply(.gomoku(.place(.init(row: i / 15,column: i % 15))), by: n % 2)
            }
            return game
        }
        if frame == "xiangqiResume" {
            var game = BoardTitle.xiangqi.newRound()
            try? game.apply(.xiangqi(.play(.init(from: .init(row: 6, column: 4),
                                                to: .init(row: 5, column: 4)))), by: 0)
            return game
        }
        if armyTeams { return .junqi(.artworkPosition()) }
        return title.newRound(players: 6, computers: practice ? 5 : 0)
    }

    var body: some View {
        Group {
            if home, BoardAccess.isolatedHostFixture,
               ProcessInfo.processInfo.arguments.contains("--sample-save"), !show {
                ProgressView().task {
                    let game = ProcessInfo.processInfo.environment["YASHI_CASE"].flatMap(BoardTitle.init(rawValue:)) ?? .go
                    _ = access.beginRound(game.newRound(players: 2, computers: 1))
                    show = true
                }
            } else if closed || home {
                let compact = ProcessInfo.processInfo.arguments.contains("--compact")
                BoardGamesRoot(access: access, preview: ProcessInfo.processInfo.environment["YASHI_CASE"].flatMap(BoardTitle.init(rawValue:)))
                    .frame(width: compact ? 960 : nil, height: compact ? 660 : nil)
            } else if frame == "goRetryTilt", BoardAccess.isolatedHostFixture {
                if let scoringAccess {
                    BoardTable(title: .go, mode: .computer, players: 2, variant: .flip, goSize: size,
                               nearby: host, access: scoringAccess, initialRound: round, history: $history,
                               purchase: {}, exit: { closed = true })
                } else {
                    ProgressView().task {
                        guard let store = ScoringDefaults(suiteName: "BoardGames.UITests." + UUID().uuidString) else { return }
                        let isolated = BoardAccess(defaults: store, keychainService: nil)
                        if isolated.beginRound(round) { scoringAccess = isolated }
                    }
                }
            } else if frame == "lineup" || frame == "goRequest" {
                if show {
                    // Use the app's real per-room and per-round view identities.
                    BoardGamesRoot(access: access, room: host)
                } else { ProgressView() }
            } else if deploymentRoom {
                if show {
                    BoardTable(title: .junqi, mode: .nearby, players: 2, variant: .hidden,
                               nearby: frame == "junqiWaiting" ? other : host, access: access,
                               history: $history, purchase: {}, exit: { closed = true })
                } else { ProgressView() }
            } else if watching {
                if show, let position = guest.snapshot?.game?.spectator {
                    // In a real room the guest enters after launch. Let UI
                    // tests attach to the lobby before opening a second scene.
                    if ProcessInfo.processInfo.arguments.contains("--enter-from-room") && !entered {
                        Button("观战") { entered = true }
                            .accessibilityIdentifier("fixture-watch")
                    } else {
                        BoardSpectator(session: guest, access: access, position: position) { closed = true }
                    }
                } else { ProgressView() }
            } else {
                BoardTable(title: title, mode: (armyTeams || practice) ? .computer : .local,
                           players: armyTeams ? 4 : (title == .star ? 6 : 2), variant: armyTeams ? .teamOpen : .flip,
                           goSize: size, nearby: host, access: access,
                           initialRound: round, history: $history, purchase: {}, exit: { closed = true })
                .sheet(item: $history) { $0.replay }
            }
        }
        .frame(width: compactBoard ? BoardWindowSizing.minimumWidth(compact: space.owner == nil) : nil,
               height: compactBoard ? 660 : nil)
        .environment(\.dynamicTypeSize, ProcessInfo.processInfo.arguments.contains("--largest-text") ? .accessibility5 : systemSize)
        .task {
            if watching || frame == "lineup" || frame == "goRequest" || deploymentRoom {
                do {
                    try await seatRoom(start: frame != "lineup")
                    show = true
                } catch { print("Yashi scene failed", error) }
            }
        }
    }

    private var compactBoard: Bool {
        !closed && !home && ProcessInfo.processInfo.arguments.contains("--compact")
    }

    private func waitFor(_ ready: () -> Bool) async throws {
        let deadline = ContinuousClock.now + .seconds(8)
        while !ready() {
            if ContinuousClock.now > deadline { throw NearbyRoomError.unavailable }
            try await Task.sleep(for: .milliseconds(20))
        }
    }

    private func seatRoom(start: Bool) async throws {
        let rules = deploymentRoom ? GroupSetup(.junqi, variant: .hidden)
            : GroupSetup(watchedGame ?? .go, goSize: .thirteen)
        try host.host(.gathering(rules.round, host: "青禾"), name: "青禾", advertise: false)
        try await waitFor { other.discoverLoopback(host) }
        guard let ad = other.rooms.first else { throw NearbyRoomError.unavailable }
        try other.join(ad, name: "云舟", token: UUID())
        try await waitFor { other.status == .joined }
        if start {
            guard let room = host.hostRoom else { throw NearbyRoomError.unavailable }
            try host.startUnified(setup: rules, members: [0,1], expected: room)
            if frame == "goRequest" {
                // White wants to undo a pass. Declining and passing as Black
                // leaves the host waiting for White to review the score.
                try host.submitBoardMove(.go(.play(.place(0))))
                try await waitFor { other.snapshot?.canAct == true }
                try other.submitBoardMove(.go(.play(.pass)))
                try await waitFor { !other.pendingAction && other.snapshot?.game?.position?.moveCount == 2 }
                try other.submitBoardMove(.go(.agreement(.request(.undo))))
                try await waitFor { host.snapshot?.game?.position?.proposal != nil }
                return
            }
            if deploymentRoom {
                try await waitFor { other.snapshot?.phase == .playing }
                return
            }
        }
        try guest.join(ad, name: "小静", token: UUID())
        try await waitFor { guest.status == .joined }
        guard start else { return }
        if rules.title != .go && rules.title != .xiangqi {
            // Use the live host to choose a legal opening even with shuffled
            // ranks. The observer gets only the public projection over loopback.
            try await waitFor { host.snapshot?.canAct == true }
            guard let move = host.hostRoom?.game.round.computerMove(difficulty: .easy) else {
                throw NearbyRoomError.unavailable
            }
            try host.submitBoardMove(move)
            try await waitFor { guest.snapshot?.game?.spectator?.moveCount == 1 }
            return
        }
        if rules.title == .xiangqi {
            for (i, row) in [6, 3].enumerated() {
                let player = i == 0 ? host : other
                try await waitFor { player.snapshot?.canAct == true && player.snapshot?.game?.position?.moveCount == i }
                try player.submitBoardMove(.xiangqi(.play(.init(from: .init(row: row, column: 4),
                                                               to: .init(row: 5 - i, column: 4)))))
            }
            try await waitFor { guest.snapshot?.game?.spectator?.moveCount == 2 }
            return
        }
        for (i,point) in points.enumerated() {
            let player = i % 2 == 0 ? host : other
            try await waitFor { player.snapshot?.canAct == true && player.snapshot?.game?.position?.moveCount == i }
            try player.submitBoardMove(.go(.play(.place(point))))
        }
        try await waitFor { guest.snapshot?.game?.spectator?.moveCount == points.count }
    }
}
#endif
