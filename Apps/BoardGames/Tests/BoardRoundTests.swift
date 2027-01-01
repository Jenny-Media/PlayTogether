import BoardKit
import Foundation
import GomokuCore
import JunqiCore
import PlayTogetherAccess
import PlayTogetherKit
@testable import PlayTogetherUI
import SwiftUI
import XCTest
import XiangqiCore
@testable import BoardGames

@MainActor
final class BoardIdleTimerTests: XCTestCase {
    func testOnlyConnectedLiveRoomsKeepTheScreenAwake() {
        for status in [NearbyRoomStatus.hosting, .joined] {
            XCTAssertTrue(LiveTableDisplay.liveRoom(.playing, status))
            for phase in [RoomPhase?.none, .lobby, .paused, .finished] {
                XCTAssertFalse(LiveTableDisplay.liveRoom(phase, status))
            }
        }
        for status in [NearbyRoomStatus.reconnecting, .failed, .closed, .connecting, .idle, .browsing, .awaitingApproval] {
            XCTAssertFalse(LiveTableDisplay.liveRoom(.playing, status))
        }
    }

    func testMultipleTablesAndPriorIdleSetting() {
        let app = UIApplication.shared
        let original = app.isIdleTimerDisabled
        let a = UUID(), b = UUID()
        defer {
            TableIdleTimer.set(a, awake: false)
            TableIdleTimer.set(b, awake: false)
            app.isIdleTimerDisabled = original
        }
        for prior in [false, true] {
            app.isIdleTimerDisabled = prior
            TableIdleTimer.set(a, awake: true)
            TableIdleTimer.set(a, awake: true)
            TableIdleTimer.set(b, awake: true)
            XCTAssertTrue(app.isIdleTimerDisabled)
            TableIdleTimer.set(a, awake: false)
            TableIdleTimer.set(a, awake: false)
            XCTAssertTrue(app.isIdleTimerDisabled)
            TableIdleTimer.set(b, awake: false)
            XCTAssertEqual(app.isIdleTimerDisabled, prior)
        }
    }

    func testVisibleTableReleasesOnBackgroundFinishAndExit() async throws {
        let app = UIApplication.shared
        let original = app.isIdleTimerDisabled
        let scene = try XCTUnwrap(app.connectedScenes.compactMap { $0 as? UIWindowScene }.first)
        let window = UIWindow(windowScene: scene)
        let host = UIHostingController(rootView: AnyView(EmptyView()))
        defer {
            window.isHidden = true
            window.rootViewController = nil
            app.isIdleTimerDisabled = original
        }
        app.isIdleTimerDisabled = false
        window.rootViewController = host
        window.isHidden = false

        let session = GroupSession.forGroups()
        let access = BoardAccess(keychainService: nil)
        let round = BoardTitle.gomoku.newRound()
        var result = round
        try result.apply(.gomoku(.resign), by: 0)
        #if os(visionOS)
        let freeBoard = FreeBoardSpace()
        #endif

        func show(_ phase: ScenePhase, playing: Bool = true) async throws {
            let table = BoardTable(title: .gomoku, mode: .computer, nearby: session, access: access,
                                   initialRound: playing ? round : result, purchase: {}, exit: {})
                .id(playing)
                .environment(\.scenePhase, phase)
                #if os(visionOS)
                .environment(freeBoard)
                #endif
            host.rootView = AnyView(table)
            try await check(playing && phase == .active)
        }
        func check(_ expected: Bool) async throws {
            for _ in 0..<100 {
                if app.isIdleTimerDisabled == expected { return }
                try await Task.sleep(for: .milliseconds(20))
            }
            XCTAssertEqual(app.isIdleTimerDisabled, expected)
        }
        try await show(.active)
        try await show(.inactive)
        try await show(.active)
        try await show(.background)
        try await show(.active)
        try await show(.active, playing: false)
        try await show(.active)
        host.rootView = AnyView(EmptyView())
        try await check(false)
    }
}

final class BoardRoundTests: XCTestCase {
    @MainActor
    func testJunqiInscriptionsUseTheChosenScriptBeforeAbbreviating() {
        let traditional = Locale(identifier: "zh-Hant")
        let ranks = JunqiRank.allCases
        XCTAssertEqual(ranks.map { $0.tileInscription(compact: false, locale: traditional) },
                       ["軍旗", "地雷", "炸彈", "工兵", "排長", "連長", "營長", "團長", "旅長", "師長", "軍長", "司令"])
        XCTAssertEqual(ranks.map { $0.tileInscription(compact: true, locale: traditional) }.joined(),
                       "旗雷炸工排連營團旅師軍司")
        for identifier in ["zh-Hans", "en", "es"] {
            let locale = Locale(identifier: identifier)
            XCTAssertEqual(ranks.map { $0.tileInscription(compact: false, locale: locale) },
                           ["军旗", "地雷", "炸弹", "工兵", "排长", "连长", "营长", "团长", "旅长", "师长", "军长", "司令"])
            XCTAssertEqual(ranks.map { $0.tileInscription(compact: true, locale: locale) }.joined(),
                           "旗雷炸工排连营团旅师军司")
        }
    }

    func testXiangqiWeightsAreAvailableInTheHostApp() {
        XCTAssertTrue(XiangqiGame.hasNeuralEvaluator)
    }

    func testHeatNoticeCoversTheLevelsWithReducedSearchBudgets() {
        for title in BoardTitle.allCases {
            let expected: [BoardDifficulty] = switch title {
            case .chess: [.hard, .expert, .ultimate]
            case .xiangqi: [.medium, .hard, .expert, .ultimate]
            default: [.ultimate]
            }
            let position = title.newRound().view(for: 0)
            let levels = BoardDifficulty.allCases.filter {
                position.reducesSearchWhenHot(at: $0, xiangqiNetworkAvailable: true)
            }
            XCTAssertEqual(levels, expected)
        }
    }

    func testXiangqiMediumHeatNoticeRequiresVerifiedWeights() {
        let position = BoardTitle.xiangqi.newRound().view(for: 0)
        XCTAssertFalse(position.reducesSearchWhenHot(at: .medium))
        let fallback = BoardDifficulty.allCases.filter {
            position.reducesSearchWhenHot(at: $0, xiangqiNetworkAvailable: false)
        }
        XCTAssertEqual(fallback, [.hard, .expert, .ultimate])
        XCTAssertTrue(position.reducesSearchWhenHot(at: .medium, xiangqiNetworkAvailable: true))
    }

    func testHeatNoticeTracksGomokuOpeningAndJunqiDeployment() throws {
        var gomoku = BoardTitle.gomoku.newRound()
        for count in 0...5 {
            let position = gomoku.view(for: 0)
            let levels = BoardDifficulty.allCases.filter { position.reducesSearchWhenHot(at: $0) }
            XCTAssertEqual(levels, count < 5 ? [.ultimate] : [.hard, .expert, .ultimate])
            try gomoku.apply(XCTUnwrap(gomoku.computerMove()), by: XCTUnwrap(position.activeSeat))
        }
        for variant in [JunqiVariant.open, .hidden, .teamOpen, .teamHidden] {
            var game = BoardTitle.junqi.newRound(variant: variant)
            for seat in 0..<variant.seatCount {
                XCTAssertFalse(game.view(for: 0).reducesSearchWhenHot(at: .expert))
                try game.apply(XCTUnwrap(game.computerMove()), by: seat)
            }
            let levels = BoardDifficulty.allCases.filter { game.view(for: 0).reducesSearchWhenHot(at: $0) }
            XCTAssertEqual(levels, variant == .open ? [.hard, .expert, .ultimate] : [.ultimate])
        }
    }

    func testDifficultyIsPerGameAndEveryLevelSubmitsLegalMoves() throws {
        XCTAssertEqual(BoardTitle.chess.difficultyKey, "chess.difficulty")
        XCTAssertEqual(Set(BoardTitle.allCases.map(\.difficultyKey)).count, BoardTitle.allCases.count)
        XCTAssertEqual(BoardDifficulty.allCases, [.easy, .medium, .hard, .expert, .ultimate])
        for title in BoardTitle.allCases {
            for level in BoardDifficulty.allCases {
                var game = title.newRound()
                for _ in 0..<2 {
                    let move = try XCTUnwrap(game.computerMove(difficulty: level))
                    let seat = try XCTUnwrap(game.view(for: 0).activeSeat)
                    try game.apply(move, by: seat)
                }
            }
        }
    }

    func testLevelsMakeDifferentDecisionsFromTheSamePositions() throws {
        // Compare each pair on identical positions rather than attributing the
        // effect of different openings to difficulty. Chess and Junqi have
        // separate tactics and hidden-information fixtures in their engines.
        for title in [BoardTitle.gomoku, .xiangqi, .star, .go] {
            var game = title.newRound()
            var easyDiffers = false
            var hardDiffers = false
            // Allow enough rounds for the two-player Star opening to develop multi-jump routes.
            let limit = title == .star ? 32 : 16
            for _ in 0..<limit {
                let position = game.view(for: 0)
                guard let seat = position.activeSeat else { break }
                let medium = try XCTUnwrap(game.computerMove())
                var standard = game
                try standard.apply(medium, by: seat)
                for level in [BoardDifficulty.easy, .hard] {
                    var copy = game
                    try copy.apply(XCTUnwrap(game.computerMove(difficulty: level)), by: seat)
                    if copy.view(for: 0) != standard.view(for: 0) {
                        if level == .easy { easyDiffers = true } else { hardDiffers = true }
                    }
                }
                game = standard
                if easyDiffers && hardDiffers { break }
            }
            XCTAssertTrue(easyDiffers, title.rawValue)
            XCTAssertTrue(hardDiffers, title.rawValue)
        }
    }

    func testOnlyCurrentButtonAndTurnCanConfirmExactlyOnce() throws {
        let move = BoardMove.gomoku(.place(.init(row: 7, column: 7)))
        let old = BoardMoveDraft(move: move, turn: "room-1:seat-0:revision-7")
        let next = BoardMoveDraft(move: move, turn: old.turn)
        var slot = Optional(next)
        XCTAssertNil(BoardMoveDraft.take(&slot, id: old.id, turn: old.turn))
        XCTAssertEqual(slot?.id, next.id)
        XCTAssertNil(BoardMoveDraft.take(&slot, id: next.id, turn: old.turn, adjusting: true))
        XCTAssertNotNil(BoardMoveDraft.take(&slot, id: next.id, turn: old.turn))
        XCTAssertNil(BoardMoveDraft.take(&slot, id: next.id, turn: old.turn))
        for changed in ["room-2:seat-0:revision-7", "room-1:seat-1:revision-8"] {
            slot = next
            XCTAssertNil(BoardMoveDraft.take(&slot, id: next.id, turn: changed))
            XCTAssertNil(slot)
        }
    }

    func testHoldRequiresReleaseOnSamePieceAfterThreshold() {
        let press = JunqiPress(point: 30, start: 10)
        XCTAssertFalse(press.canReveal(at: 10.349, point: 30))
        XCTAssertTrue(press.canReveal(at: 10.350, point: 30))
        XCTAssertFalse(press.canReveal(at: 11, point: 31))
    }

    #if !os(visionOS)
    @MainActor
    func testMagnifierKeepsOriginalInputUntilLiftOrCancellation() {
        final class Contact: UITouch {
            var device: UITouch.TouchType = .direct
            var stage: UITouch.Phase = .began
            var point = CGPoint(x: 50, y: 50)
            override var type: UITouch.TouchType { device }
            override var phase: UITouch.Phase { stage }
            override func location(in view: UIView?) -> CGPoint { point }
        }

        let probe = BoardInputProbe.Probe(frame: CGRect(x: 0, y: 0, width: 100, height: 100))
        let observer = UITapGestureRecognizer()
        var inputs: [UITouch.TouchType] = []
        probe.onContact = { inputs.append($0) }
        func begin(_ touch: Contact) {
            XCTAssertFalse(probe.gestureRecognizer(observer, shouldReceive: touch))
        }

        let outside = Contact()
        outside.point.x = -10
        begin(outside)
        XCTAssertTrue(inputs.isEmpty)

        let finger = Contact()
        begin(finger)
        finger.stage = .moved
        finger.point.x = 110
        let pencil = Contact()
        pencil.device = .pencil
        begin(pencil)
        XCTAssertEqual(inputs, [.direct])

        finger.stage = .ended
        let nextPencil = Contact()
        nextPencil.device = .pencil
        begin(nextPencil)
        nextPencil.stage = .stationary
        begin(Contact())
        XCTAssertEqual(inputs, [.direct, .pencil])

        nextPencil.stage = .cancelled
        begin(Contact())
        XCTAssertEqual(inputs, [.direct, .pencil, .direct])
    }

    func testMagnifierDistinguishesUntouchedDefaultFromSavedOnAndOff() throws {
        let name = "LoupeTests." + UUID().uuidString
        let defaults = try XCTUnwrap(UserDefaults(suiteName: name))
        defer { defaults.removePersistentDomain(forName: name) }
        XCTAssertEqual(BoardLoupeMode.legacyChoice(in: defaults), .automatic)
        for (saved, expected) in [(true, BoardLoupeMode.always), (false, .off)] {
            defaults.set(saved, forKey: "board.loupe")
            XCTAssertEqual(BoardLoupeMode.legacyChoice(in: defaults), expected)
            XCTAssertEqual(defaults.object(forKey: "board.loupe") as? Bool, saved)
        }
        XCTAssertNotEqual(BoardLoupeMode.key, "board.loupe")
    }

    func testMagnifierFollowsRenderedSpacingAcrossGamesAndResizes() {
        func automatic(_ lines: Int, _ width: CGFloat) -> Bool {
            let grid = BoardGrid(rows: lines, columns: lines, style: .intersections,
                                 size: CGSize(width: width, height: width))
            return BoardLoupeMode.automatic.allowsMagnification(
                cell: CGSize(width: grid.step, height: grid.step), input: .direct, available: true)
        }
        XCTAssertTrue(automatic(15, 390))
        XCTAssertFalse(automatic(15, 700))
        XCTAssertFalse(automatic(9, 700))
        XCTAssertFalse(automatic(13, 700))
        XCTAssertTrue(automatic(19, 700))
        XCTAssertFalse(automatic(19, 850))
        for spacing in [CGFloat(39.99), 40, 60] {
            let cell = CGSize(width: spacing, height: spacing)
            XCTAssertEqual(BoardLoupeMode.automatic.allowsMagnification(cell: cell, input: .direct, available: true),
                           spacing < 40)
            XCTAssertTrue(BoardLoupeMode.always.allowsMagnification(cell: cell, input: .direct, available: true))
            XCTAssertFalse(BoardLoupeMode.off.allowsMagnification(cell: cell, input: .direct, available: true))
        }
    }

    func testMagnifierNeverAppearsForPrecisionInputOrMacEvenWhenAlwaysIsSelected() {
        let cell = CGSize(width: 20, height: 20)
        for mode in BoardLoupeMode.allCases {
            XCTAssertFalse(mode.allowsMagnification(cell: cell, input: .direct, available: false))
            for type: UITouch.TouchType? in [nil, .pencil, .indirectPointer, .indirect] {
                XCTAssertFalse(mode.allowsMagnification(cell: cell, input: type, available: true))
            }
        }
    }
    #endif

    func testMagnifierCentersFlippedTargetsAndStaysInsideBoard() {
        for size in [CGSize(width: 250, height: 242), CGSize(width: 358, height: 358),
                     CGSize(width: 700, height: 810)] {
            for flipped in [false, true] {
                let grid = BoardGrid(rows: 15, columns: 15, style: .intersections, size: size, flipped: flipped)
                for row in [0, 7, 14] {
                    for column in [0, 7, 14] {
                        let target = grid.center(BoardPoint(row: row, column: column))
                        let layout = LoupeLayout(board: size, focus: target,
                                                 cell: CGSize(width: grid.step, height: grid.step))
                        XCTAssertEqual(layout.scale, 2)
                        XCTAssertTrue(CGRect(origin: .zero, size: size).contains(layout.frame))
                        XCTAssertFalse(layout.frame.contains(target))
                        XCTAssertEqual((target.x - size.width / 2) * layout.scale + layout.offset.width, 0)
                        XCTAssertEqual((target.y - size.height / 2) * layout.scale + layout.offset.height, 0)
                        if target.y < 60 { XCTAssertGreaterThan(layout.frame.minY, target.y) }
                        if target.y > size.height - 60 { XCTAssertLessThan(layout.frame.maxY, target.y) }
                    }
                }
            }
        }
    }

    func testMagnifierTracksGapsAndDismissesOutsideIrregularBoards() {
        let board = CGSize(width: 310, height: 350)
        let gap = CGPoint(x: 100, y: 100)
        let hole = CGPoint(x: 105, y: 103)
        XCTAssertEqual(LoupeLayout.dragFocus(gap, snapped: nil, in: board), gap)
        XCTAssertEqual(LoupeLayout.dragFocus(gap, snapped: hole, in: board), hole)
        XCTAssertNil(LoupeLayout.dragFocus(CGPoint(x: -10, y: 12), snapped: nil, in: board))
    }

    func testLargerMagnifierShowsNeighborsAtDoubleScale() {
        let board = CGSize(width: 408, height: 408)
        let grid = BoardGrid(rows: 15, columns: 15, style: .intersections, size: board, flipped: false)
        let lens = LoupeLayout(board: board, focus: CGPoint(x: 204, y: 204),
                               cell: CGSize(width: grid.step, height: grid.step))
        XCTAssertEqual(lens.frame, CGRect(x: 104, y: 16, width: 200, height: 156))
        XCTAssertEqual(lens.scale, 2)
        XCTAssertEqual(lens.marker.width, grid.step * 2)
        XCTAssertEqual(lens.marker.height, grid.step * 2)
    }

    func testMagnifierKeepsFingerClearWhenChangingSides() {
        for side: CGFloat in [180, 250, 320, 358, 408, 700] {
            let size = CGSize(width: side, height: side)
            for count: CGFloat in [8, 9.6, 13, 15.6] {
                let step = side / count
                for y in stride(from: CGFloat.zero, through: side, by: 1) {
                    let point = CGPoint(x: side / 2, y: y)
                    let lens = LoupeLayout(board: size, focus: point, cell: CGSize(width: step, height: step))
                    XCTAssertEqual(lens.scale, 2)
                    XCTAssertLessThan(lens.marker.width, lens.frame.width)
                    XCTAssertLessThan(lens.marker.height, lens.frame.height)
                    XCTAssertTrue(CGRect(origin: .zero, size: size).contains(lens.frame))
                    let gap = max(lens.frame.minY - y, y - lens.frame.maxY)
                    XCTAssertGreaterThanOrEqual(gap + 0.001, min(side * 0.12, 32))
                }
            }
        }
    }

    #if DEBUG && targetEnvironment(simulator)
    /// The initial flip board hides all four team colors. Include the playing
    /// view at phone width as well, with the orange seat facing the camera.
    @MainActor
    func testFourSeatArtworkWithVisibleAndHiddenRanks() throws {
        let game = JunqiGame.artworkPosition()
        XCTAssertFalse(game.deploying)
        let display = JunqiDisplay(view: game.view(for: 3))
        let pieces = display.pieces.compactMap { $0 }
        XCTAssertEqual(Set(pieces.compactMap { $0.owner }), Set(0..<4))
        for piece in pieces {
            let owner = try XCTUnwrap(piece.owner)
            XCTAssertEqual(piece.rank != nil, owner == 1 || owner == 3)
        }
        #if !os(visionOS)
        // RealityView loads asynchronously. Capture the real spatial fixture
        // with YASHI_SCENE=junqiTeamsTilt instead of rendering an empty layer.
        let board = JunqiRailBoard(position: display, flipped: false, tap: { _ in })
            .frame(width: 360, height: 360)
            .background(Color.white)
            .environment(\.displayScale, 3)
        let renderer = ImageRenderer(content: board)
        renderer.scale = 3
        let capture = XCTAttachment(image: try XCTUnwrap(renderer.uiImage))
        capture.name = "playing-set-junqi-teams"
        capture.lifetime = .keepAlways
        add(capture)
        #endif
    }
    #endif

    @MainActor
    func testXiangqiInscriptionsIncludeBothCampsAndRiver() throws {
        let kinds: [XiangqiKind] = [.general, .advisor, .elephant, .horse, .chariot, .cannon, .soldier]
        let labels = [XiangqiSide.red, .black].flatMap { side in
            kinds.map { XiangqiPiece(side: side, kind: $0).glyph }
        }
        XCTAssertEqual(labels.joined(), "帥仕相傌俥炮兵將士象馬車砲卒")
        XCTAssertEqual(XiangqiInk.stamps.count, 16)
        for label in labels + ["楚河", "漢界"] {
            let stamp = try XCTUnwrap(XiangqiInk.stamps[label], label)
            XCTAssertEqual(stamp.width, 512, label)
            XCTAssertEqual(stamp.height, stamp.width, label)
        }
    }

    @MainActor
    func testSharedBoardFinishesAndPieceArtworkAreBundled() throws {
        for name in ["Kaya", "Walnut"] {
            XCTAssertNotNil(Bundle.main.url(forResource: name, withExtension: "png"))
        }
        for wood in [BoardTimber.kaya, BoardTimber.walnut] {
            XCTAssertGreaterThan(try XCTUnwrap(wood.cgImage).width, 800)
        }
        let chess = ["Dark", "Light"].flatMap { side in "KQRBNP".map { side + String($0) } }
        let marbles = (0..<6).map { "Marble\($0)" }
        let tiles = (0..<4).map { "Block\($0)" }
        let pieces = chess + marbles + tiles + ["PearDisk", "Slate", "ShellStone", "Concealed"]
        for name in pieces.map({ "Atelier" + $0 }) + ["GoKaya", "GoShell", "GoSlate"] {
            XCTAssertNotNil(UIImage(named: name)?.cgImage, name)
        }
        XCTAssertNil(Bundle.main.object(forInfoDictionaryKey: "NSWorldSensingUsageDescription"))
    }

    func testEveryBoardLeavesRoomForStatusAndActionsOnCompactAndLargeScreens() {
        for size in [CGSize(width: 288, height: 470), CGSize(width: 358, height: 680),
                     CGSize(width: 700, height: 1160)] {
            for aspect: CGFloat in [0.76, 0.875, 9.6 / 10.6, 1] {
                for online in [false, true] {
                    let slots = BoardTableLayout(size: size, aspect: aspect, online: online)
                    XCTAssertGreaterThan(slots.header, 80)
                    XCTAssertLessThanOrEqual(slots.board * aspect, size.width + 0.01)
                    let available = size.height - slots.board - slots.header - 16
                    XCTAssertGreaterThanOrEqual(available - slots.actionInset, 110)
                    XCTAssertEqual(slots.actionInset, min(14, max(0, available - min(174, size.height * 0.25))), accuracy: 0.001)
                    if size.width == 700 && aspect == 1 { XCTAssertEqual(slots.actionInset, 14) }
                    if size.width == 288 { XCTAssertEqual(slots.actionInset, 0, accuracy: 0.001) }
                }
            }
        }
    }

    func testOnlyPublicValidMovesPreviewWithoutChangingAuthoritativeBoard() throws {
        let view = BoardTitle.gomoku.newRound().view(for: 0)
        let move = BoardMove.gomoku(.place(.init(row: 7, column: 7)))
        let preview = try XCTUnwrap(view.preview(move))
        XCTAssertEqual(view.moveCount, 0)
        XCTAssertEqual(preview.moveCount, 1)
        XCTAssertNil(preview.preview(move))
        let hidden = BoardTitle.junqi.newRound().view(for: 0)
        XCTAssertNil(hidden.preview(.junqi(.flip(0))))
    }

    func testMoveCueOnlySoundsForOneNewLiveMove() throws {
        var game = BoardTitle.gomoku.newRound()
        func cue(live: Bool = true) -> BoardMoveCue {
            BoardMoveCue(game.view(for: 0), live: live)
        }
        let start = cue()
        let muted = cue(live: false)
        XCTAssertFalse(cue().follows(start))
        try game.apply(.gomoku(.place(.init(row: 7, column: 7))), by: 0)
        let first = cue()
        XCTAssertTrue(first.follows(start))
        XCTAssertFalse(first.follows(muted))
        XCTAssertFalse(cue(live: false).follows(start))
        try game.apply(.gomoku(.place(.init(row: 6, column: 7))), by: 1)
        let second = cue()
        XCTAssertTrue(second.follows(first))
        XCTAssertFalse(second.follows(start))
        try game.undoPracticeTurn()
        XCTAssertFalse(cue().follows(second))
        game = BoardTitle.junqi.newRound()
        let opening = cue()
        try game.apply(.junqi(.resign), by: 0)
        XCTAssertFalse(cue().follows(opening))
    }

    func testOnlyReturningPlayersCanKeepDrawOffers() throws {
        for release in [false, true] {
            var room = try GameRoom(game: BoardTitle.xiangqi.newRound(), hostName: "A")
            let first = UUID(), token = UUID()
            try room.join(name: "B", token: token, connection: first)
            try room.start()
            try room.submit(.init(revision: room.revision, move: .xiangqi(.agreement(.request(.draw)))), from: first)
            let offer = try XCTUnwrap(room.hostSnapshot.game?.proposal)
            room.disconnect(first)
            let second = UUID()
            try room.join(name: "B", token: token, connection: second)
            XCTAssertEqual(room.hostSnapshot.game?.proposal, offer)
            room.disconnect(second)
            if release { try room.openSeat(at: 1) }
            try room.replace(at: 1, name: "C", token: UUID(), connection: UUID())
            XCTAssertNil(room.hostSnapshot.game?.proposal)
            XCTAssertThrowsError(try room.submitHost(.init(revision: room.revision, move: .xiangqi(.agreement(.accept(offer.id))))))
            XCTAssertEqual(room.phase, .playing)
        }
    }

    @MainActor
    func testSeparateSavesShareOneDailyAllowanceAndLoadOriginalGomoku() throws {
        let suite = "SavedPractice." + UUID().uuidString
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let access = BoardAccess(defaults: defaults, keychainService: nil)
        var legacy = GomokuMatch()
        try legacy.apply(.place(.init(row: 7, column: 7)), by: 0)
        XCTAssertTrue(try access.beginPractice(key: "gomoku.v1", save: JSONEncoder().encode(legacy)))
        let upgraded = BoardAccess(defaults: defaults, keychainService: nil)
        XCTAssertEqual(upgraded.remainingPractice, 4)
        var xq = BoardTitle.xiangqi.newRound()
        XCTAssertTrue(access.beginRound(xq))
        XCTAssertEqual(access.remainingPractice, 3)
        for title in [BoardTitle.chess, .go, .star] {
            XCTAssertTrue(access.beginRound(title.newRound()))
        }
        XCTAssertFalse(access.beginRound(BoardTitle.junqi.newRound()))
        let first = XiangqiMove(from: .init(row: 6, column: 4), to: .init(row: 5, column: 4))
        try xq.apply(.xiangqi(.play(first)), by: 0)
        try xq.apply(XCTUnwrap(xq.computerMove()), by: 1)
        access.recordRound(xq)
        let restored = BoardAccess(defaults: defaults, keychainService: nil)
        XCTAssertEqual(restored.remainingPractice, 0)
        XCTAssertEqual(restored.practice(.gomoku)?.view(for: 0), .gomoku(legacy.view(for: 0)))
        var saved = try XCTUnwrap(restored.practice(.xiangqi))
        XCTAssertEqual(saved.view(for: 0), xq.view(for: 0))
        try saved.undoPracticeTurn()
        XCTAssertEqual(saved.turn, .player(0))
        XCTAssertEqual(saved.view(for: 0).moveCount, 0)
        XCTAssertFalse(restored.beginRound(BoardTitle.xiangqi.newRound()))
        XCTAssertEqual(restored.practice(.xiangqi)?.view(for: 0), xq.view(for: 0))
    }
}
