import GoCore
import BoardKit
import GomokuCore
import XiangqiCore
import StarCore
import JunqiCore
import ChessCore
import PlayTogetherAccess
import PlayTogetherKit
import PlayTogetherUI
import SwiftUI

/// The selected level is local to the device running the computer players.
/// A nearby guest's own practice preference is unrelated to the room.
struct ComputerLevel: View {
    let level: BoardDifficulty
    var expanded = false

    var body: some View {
        HStack(spacing: 5) {
            if expanded { Text("陪练难度") }
            else { Image(systemName: "cpu") }
            Text(level.homeName).fontWeight(.semibold)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("陪练难度")
        .accessibilityValue(Text(level.homeName))
        .accessibilityIdentifier("match-computer-level")
    }
}

/// Only a single new move between two live positions makes a sound. Returning
/// from review, restoring a room and undoing a turn are silent.
struct BoardMoveCue: Equatable {
    let count: Int
    let live: Bool

    init(_ position: BoardPosition, live: Bool) {
        count = position.moveCount
        if case .junqi(let view) = position, case .resigned = view.lastMove {
            self.live = false
        } else {
            self.live = live
        }
    }

    func follows(_ previous: Self) -> Bool {
        live && previous.live && count == previous.count + 1
    }
}

struct PracticeHeatNotice: View {
    var body: some View {
        Label {
            Text("设备过热，已暂时降低电脑难度。")
        } icon: {
            Image(systemName: "thermometer.high").foregroundStyle(.orange)
        }
        .font(.caption.weight(.semibold))
        .padding(.horizontal, 10).padding(.vertical, 4)
        .background(.orange.opacity(0.14), in: RoundedRectangle(cornerRadius: 9))
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("practice-heat-notice")
    }
}

struct BoardTable: View {
    let title: BoardTitle
    let mode: MatchMode
    let nearby: GroupSession
    let access: BoardAccess
    let launch: (MatchMode, BoardRound) -> Void
    let purchase: () -> Void
    @State private var roundUI = RoundPresentation()
    #if os(visionOS)
    @State private var showingRecord = false
    #endif
    @State private var roomDetails = false
    @State private var chooseNext = false
    @State private var changeTitle: BoardTitle
    @State private var changeVariant: JunqiVariant
    @State private var changeSize: GoSize
    @State private var changePlayers: Int
    @State private var changePurchase = false
    let exit: () -> Void

    @State private var local: BoardRound
    @State private var cue = TableCue(.stone)
    @AppStorage("board.sounds") private var sounds = true

    init(title: BoardTitle, mode: MatchMode, players: Int = 2, variant: JunqiVariant = .flip, goSize: GoSize = .nine, nearby: GroupSession, access: BoardAccess,
         initialRound: BoardRound? = nil, launch: @escaping (MatchMode, BoardRound) -> Void = { _, _ in },
         history: Binding<BoardHistory?> = .constant(nil),
         purchase: @escaping () -> Void, exit: @escaping () -> Void) {
        self.title = title
        self.launch = launch
        _history = history
        _changeTitle = State(initialValue: title)
        _changeVariant = State(initialValue: variant)
        _changeSize = State(initialValue: goSize)
        _changePlayers = State(initialValue: players)
        _difficulty = AppStorage(wrappedValue: .medium, title.difficultyKey)
        self.mode = mode
        self.nearby = nearby
        self.access = access
        self.purchase = purchase
        self.exit = exit
        let saved = mode == .computer && initialRound == nil ? access.practice(title, variant: variant, goSize: goSize) : nil
        _local = State(initialValue: initialRound ?? saved ?? title.newRound(players: players,
            computers: mode == .computer ? players - 1 : 0, variant: variant, goSize: goSize))
    }

    @State private var prompt: Prompt?
    @State private var resignRevision: Int?
    @State private var moveFailed = false
    @State private var manuallyFlipped = false
    @State private var selection = XiangqiSelection()
    @State private var chessSelection = ChessSelection()
    @AppStorage private var difficulty: BoardDifficulty
    @Environment(\.practiceHeatLimited) private var heatLimited
    @State private var xiangqiNetworkAvailable: Bool?
    @Binding private var history: BoardHistory?
    @State private var saveFailed = false
    @State private var retryTurn = 0
    @State private var route = StarSelection()
    @State private var deployment: JunqiDraft?
    @State private var rotation = 0
    @AppStorage(BoardMoveMode.key + ".tabletop.play") private var placement = TabletopPlacement.automatic
    @AppStorage(BoardMoveMode.key) private var moveMode = BoardMoveMode.instant
    @GestureState private var adjusting = false
    @State private var pending: BoardMoveDraft<Turn>?
    @State private var pick = JunqiPick()
    @State private var lastLocalStar: BoardRound?
    #if os(visionOS)
    @Environment(\.yashiCovered) private var covered
    @State private var focus = YashiFocus.board
    @BoardDisplayChoice private var display
    #endif

    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.dynamicTypeSize) private var textSize

    private enum Prompt { case leave, resign }
    private struct Turn: Equatable {
        let room: UUID?
        let revision: Int?
        let seat: Int?
        let count: Int
    }
    private var turn: Turn {
        Turn(room: nearby.snapshot?.roomID, revision: playRevision,
             seat: activeSeat, count: position.moveCount)
    }
    private var playRevision: Int? { nearby.snapshot?.unified?.playRevision ?? nearby.snapshot?.revision }
    private var unified: Bool { online && nearby.snapshot?.unified != nil }
    private var online: Bool { mode == .nearby }
    private var position: BoardPosition {
        if online, let state = nearby.snapshot?.game?.position { return state }
        if mode == .local, case .junqi(let game) = local { return .junqi(game.view(for: game.turn)) }
        return local.view(for: 0)
    }
    private var viewer: Int? {
        guard let snapshot = nearby.snapshot else { return nil }
        return snapshot.game?.playerSeat(for: snapshot.viewer)
    }
    private var starOrientation: Int {
        guard case .star(let match) = position else { return 0 }
        let seat = online ? viewer ?? 0 : (mode == .local ? activeSeat ?? 0 : 0)
        guard (0..<match.seatCount).contains(seat) else { return 0 }
        return rotation - match.board.homeCamp(for: seat)
    }
    private var flipped: Bool {
        let seat = online ? viewer : (mode == .local ? activeSeat : 0)
        let facesBlack = (title == .xiangqi || title == .chess) && (seat ?? position.firstSeat) != position.firstSeat
        return manuallyFlipped != facesBlack
    }
    private var proposal: BoardAgreement.Proposal? { position.proposal }
    private var supportsUndo: Bool {
        guard online, case .gomoku(let view) = position else { return true }
        return nearby.isHost ? nearby.allGuestsSupport(GomokuMatch.undoFeature) : view.supportsUndo
    }
    private var activeSeat: Int? { position.activeSeat }
    private var finished: Bool { activeSeat == nil }
    private var computerTurn: Bool {
        guard let seat = activeSeat else { return false }
        if mode == .computer { return seat != 0 }
        guard online, case .star(let game) = position else { return false }
        return seat >= game.humanCount
    }
    private var controlsComputer: Bool {
        if mode == .computer { return true }
        guard online, nearby.isHost, case .star(let match) = position else { return false }
        return match.computers > 0
    }
    private var needsXiangqiHeatCheck: Bool {
        heatLimited && title == .xiangqi && mode == .computer && difficulty == .medium && !finished
    }
    private var botJob: String? {
        guard !unified, computerTurn, scenePhase == .active, connected, !online || nearby.isHost else { return nil }
        return "\(difficulty.rawValue):\(position.moveCount):\(activeSeat ?? -1):\(playRevision ?? 0):\(retryTurn)"
    }
    private var connected: Bool {
        !online || ((nearby.isHost || nearby.status == .joined) && nearby.snapshot?.phase == .playing)
    }
    private var moveCue: BoardMoveCue {
        let present = !online || ((nearby.isHost || nearby.status == .joined) &&
            (nearby.snapshot?.phase == .playing || nearby.snapshot?.phase == .finished))
        return BoardMoveCue(position, live: sounds && present && scenePhase == .active && history == nil)
    }
    private var canPlay: Bool {
        guard prompt == nil, scenePhase == .active, !finished, connected, !computerTurn, history == nil else { return false }
        return !online || (nearby.snapshot?.canAct == true && !nearby.pendingAction)
    }

    private var pendingStar: StarMove? {
        if case .star(.play(let move)) = pending?.move { return move }
        return nil
    }

    private var pendingPoint: Int? {
        switch pending?.move {
        case .junqi(.flip(let point)), .junqi(.move(_, let point)): point
        default: nil
        }
    }

    private var revealing: Bool {
        if case .junqi(.flip) = pending?.move { return true }
        return false
    }

    private func toolbar(tabletop: Bool = false) -> some View {
        HStack(spacing: 6) {
            Button {
                cancelMove()
                if unified { roomDetails = true }
                else if mode == .computer || (finished && !nearby.isHost) || (!online && position.moveCount == 0) { exit() }
                else { prompt = .leave }
            } label: {
                Label(unified ? "房间" : "返回", systemImage: unified ? "person.3" : "chevron.left").frame(minHeight: 44)
            }
            .accessibilityIdentifier("match-leave")
            Spacer()
            if tabletop { TabletopPicker(placement: $placement) }
            Group {
                if controlsComputer {
                    ViewThatFits(in: .horizontal) {
                        HStack(spacing: 8) {
                            Text(mode.label)
                            ComputerLevel(level: difficulty)
                        }.fixedSize()
                        ComputerLevel(level: difficulty)
                    }
                } else { Text(mode.label) }
            }
            .font(.subheadline.weight(.medium)).foregroundStyle(.secondary)
            .lineLimit(1).minimumScaleFactor(0.7)
            Spacer()
            if !tabletop || !sideTools { moveMenu }
            Button {
                cancelMove()
                if title == .star { rotation = (rotation + 1) % 6 }
                else { manuallyFlipped.toggle() }
            } label: {
                Label("翻转棋盘", systemImage: "arrow.triangle.2.circlepath")
                    .labelStyle(.iconOnly).frame(minWidth: 44, minHeight: 44)
            }
            .accessibilityIdentifier("flip-board")
            Button { history = BoardHistory(position: position, flipped: flipped, orientation: starOrientation) } label: {
                Label("复盘", systemImage: "clock.arrow.circlepath")
                    .labelStyle(.iconOnly).frame(minWidth: 44, minHeight: 44)
            }
            .accessibilityIdentifier("review-board")
            .disabled(position.moveCount == 0 || pending != nil)
        }
    }

    private var moveMenu: some View {
        Menu {
            ForEach(BoardMoveMode.allCases, id: \.self) { option in
                Button {
                    moveMode = option
                } label: {
                    if option == moveMode { Label(option.label, systemImage: "checkmark") }
                    else { Text(option.label) }
                }
                .accessibilityIdentifier("move-mode-" + option.rawValue)
            }
            if controlsComputer {
                Divider()
                DifficultyPicker(title: title).id(title).pickerStyle(.menu)
            }
            #if !os(visionOS)
            if title != .junqi && BoardLoupeMode.available {
                Divider()
                BoardLoupePicker()
            }
            #endif
        } label: {
            Label("落子方式", systemImage: moveMode == .confirm ? "checkmark.circle.fill" : "hand.tap")
                .labelStyle(.iconOnly).frame(minWidth: 44, minHeight: 44)
        }
        .accessibilityIdentifier("move-mode")
        .accessibilityValue(Text(moveMode.label))
    }

    private var sideTools: Bool {
        !placement.boardFirst(watching: false) && moveMode == .instant && !finished && !deploying && !scoringGo
    }

    private var aspect: CGFloat { position.boardAspect }

    private var hasConfirmation: Bool {
        moveMode == .confirm && !finished && !deploying && !scoringGo
    }

    @ViewBuilder private func confirmation(flanking: Bool = false) -> some View {
        if hasConfirmation {
            let id = pending?.id
            BoardConfirmationBar(revealing: revealing, enabled: canPlay && !adjusting && pending?.turn == turn,
                                 cancel: cancelMove, confirm: { confirmMove(id) }, flanking: flanking)
        }
    }

    private var scoringGo: Bool {
        if case .go(let match) = position { return match.board.scoring }
        return false
    }

    private var deploying: Bool {
        if case .junqi(let view) = position { return view.deploying }
        return false
    }

    private var panel: some View {
        VStack(spacing: 8) {
            ScrollView { status }.scrollBounceBehavior(.basedOnSize)
            confirmation()
            ScrollView { VStack(spacing: 10) { actions() } }.scrollBounceBehavior(.basedOnSize)
        }
    }

    private var singlePane: some View {
        VStack(spacing: 4) {
            toolbar()
            GeometryReader { bounds in
                let size = bounds.size
                if size.width > size.height * 1.25 && size.width > 560 {
                    HStack(spacing: 20) {
                        surface.frame(width: min(size.width * 0.62, size.height * aspect), height: size.height)
                        panel.frame(maxWidth: 420)
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                } else {
                    let width = min(700, size.width)
                    let slots = BoardTableLayout(size: CGSize(width: width, height: size.height),
                                                 aspect: aspect, online: online, compactTitle: title == .junqi)
                    VStack(spacing: 8) {
                        ScrollView { status }
                            .scrollBounceBehavior(.basedOnSize)
                            .frame(height: slots.header)
                        surface.frame(width: width, height: slots.board)
                        VStack(spacing: 8) {
                            confirmation()
                            ScrollView {
                                VStack(spacing: 12) { actions() }.frame(maxWidth: .infinity)
                            }
                            .scrollBounceBehavior(.basedOnSize)
                        }
                        .padding(.top, slots.actionInset)
                    }
                    .frame(width: width, height: size.height, alignment: .top)
                    .frame(maxWidth: .infinity)
                }
            }
        }
        .padding(.horizontal, 16)
    }

    @ViewBuilder private var layout: some View {
        #if os(visionOS)
        // One mounted table across text sizes, results, requests and reconnection.
        // Additional controls can sit beside it without replacing the board.
        HStack(spacing: 16) {
            spatialPlay
            if windowNeedsPanel {
                // Keep the source and return grid in the same column. In
                // immersion the controls themselves live only on the rim.
                Group {
                    if display == .free {
                        Color.clear.allowsHitTesting(false).accessibilityHidden(true)
                    } else {
                        panel.padding(22)
                            .glassBackgroundEffect(in: .rect(cornerRadius: 40))
                            .accessibilityIdentifier("yashi-details")
                    }
                }
                .frame(width: 410)
                .frame(maxHeight: 680)
            }
        }
        #else
        MatchPanes(placement: placement, watching: false) {
            singlePane
        } board: { fold in
            let adjacent = fold == .tabletop && !placement.boardFirst(watching: false)
            ZStack {
                FittedBoard(aspect: aspect) { surface.id(fold) }
                    .padding(.horizontal, adjacent ? 68 : 0)
                if adjacent && sideTools {
                    HStack {
                        if proposal == nil {
                            roundUndo
                                .buttonStyle(.bordered).controlSize(.large).labelStyle(.iconOnly)
                                .disabled(!connected || (online && nearby.pendingAction))
                        }
                        Spacer()
                        moveMenu.buttonStyle(.bordered)
                    }
                } else if adjacent {
                    confirmation(flanking: true).labelStyle(.iconOnly)
                }
            }
        } controls: { fold in
            let tabletop = fold == .tabletop
            let columns = tabletop ? AnyLayout(HStackLayout(spacing: 20)) : AnyLayout(VStackLayout(spacing: 20))
            VStack(spacing: 10) {
                toolbar(tabletop: tabletop)
                ScrollView {
                    VStack(spacing: 18) {
                        columns {
                            status
                            BoardRecentMoves(position: position, through: position.moveCount,
                                             starOrientation: starOrientation, flipped: flipped)
                        }
                        VStack(spacing: 10) { actions(undoBesideBoard: tabletop && sideTools && proposal == nil) }
                    }
                    .frame(maxWidth: .infinity)
                }
                .scrollBounceBehavior(.basedOnSize)
                if !tabletop || placement.boardFirst(watching: false) { confirmation() }
            }
        }
        #endif
    }

    var body: some View {
        layout
        .modifier(LiveTableDisplay(playing: online
            ? LiveTableDisplay.liveRoom(nearby.snapshot?.phase, nearby.status)
            : !finished))
        .modifier(RoundSheets(session: nearby, access: access, presentation: roundUI))
        // A fold can replace the entire board pane while the choice is open.
        .sheet(isPresented: Binding(
            get: { !chessSelection.promotionChoices.isEmpty && canPlay },
            set: { if !$0 && !chessSelection.promotionChoices.isEmpty { chessSelection.cancel() } }
        )) {
            if case .chess(let match) = position, let side = match.board.turn {
                ChessPromotionPicker(side: side) { kind in
                    guard canPlay, case .chess(let current) = position,
                          let move = chessSelection.promote(kind, in: current.board) else { return }
                    makeMove(.chess(.play(move)))
                } cancel: { chessSelection.cancel() }
            }
        }
        .sheet(isPresented: $roomDetails) {
            UnifiedRoomHall(session: nearby, access: access, exit: exit, fromTable: true, history: $history)
        }
        .sheet(isPresented: $chooseNext) {
            HomeGameSetup(title: $changeTitle, players: $changePlayers, variant: $changeVariant,
                          goSize: $changeSize, mode: .constant(mode), access: access, changingFrom: local,
                          cancel: { chooseNext = false }, purchase: { changePurchase = true }) { choice, round in
                chooseNext = false
                #if os(visionOS)
                // Changing only the difficulty is still a rematch. Setup
                // already started this round, so reuse the current table.
                if choice == .computer, mode == .computer, HomeRules(round) == HomeRules(local) {
                    lastLocalStar = nil
                    local = round
                    moveFailed = false
                    return
                }
                #endif
                launch(choice, round)
            }
            .sheet(isPresented: $changePurchase) { BoardPurchaseView(access: access) }
        }
        #if os(visionOS)
        .onChange(of: turn) { focus = .board }
        .onChange(of: flipped) { focus = .board }
        .onChange(of: spatialNeedsPanel) { focus = .board }
        #endif
        .onChange(of: moveMode) { cancelMove() }
        .onChange(of: turn) { cancelMove() }
        .onChange(of: scenePhase) { if scenePhase != .active { cancelMove() } }
        .onChange(of: nearby.status) { if online && !connected { cancelMove() } }
        .onOpenURL { url in
            if let id = BoardInvite.id(from: url), id != nearby.snapshot?.roomID {
                #if os(visionOS)
                showingRecord = false
                prompt = nil
                focus = .board
                #endif
                roomDetails = false
                history = nil
                chooseNext = false
                cancelMove()
            }
        }
        .onChange(of: moveCue) { previous, next in
            if next.follows(previous) { cue.tap() }
        }
        .onChange(of: playRevision) {
            if online && prompt == .resign { prompt = nil }
        }
        .onChange(of: position.moveCount) {
            guard UIAccessibility.isVoiceOverRunning, history == nil else { return }
            let row: Int, column: Int
            switch position {
            case .gomoku(let view):
                guard let last = view.board.lastMove else { return }
                (row, column) = (last.row, last.column)
            case .junqi, .star:
                guard let seat = position.activeSeat else { return }
                let label = GameLanguage.text("棋手 \(seat + 1)")
                UIAccessibility.post(notification: .announcement, argument: label)
                return
            case .go(let match):
                guard case .place(let p) = match.board.moves.last else { return }
                let n = match.board.size.rawValue
                (row, column) = (p / n, p % n)
            case .chess(let match):
                guard let last = match.board.lastMove else { return }
                UIAccessibility.post(notification: .announcement, argument: last.to.notation)
                return
            case .xiangqi(let match):
                guard let last = match.board.notation(at: match.board.moves.count - 1) else { return }
                UIAccessibility.post(notification: .announcement, argument: last.spokenText)
                return
            }
            let label = GameLanguage.text("第 \(row + 1) 行，第 \(column + 1) 列")
            UIAccessibility.post(notification: .announcement, argument: label)
        }
        .alert("确认认输？", isPresented: showing(.resign)) {
            Button("认输", role: .destructive) {
                guard !finished, !online || playRevision == resignRevision else { return }
                play(position.offer(.resign), localSeat: mode == .computer ? 0 : nil)
            }
            .accessibilityIdentifier("confirm-resign")
            Button("取消", role: .cancel) {}
        }
        .alert("离开棋局？", isPresented: showing(.leave)) {
            Button("离开", role: .destructive, action: exit)
            Button("取消", role: .cancel) {}
        } message: {
            if online && nearby.isHost { Text("离开会结束所有人的棋局。") }
            else { Text("离开后将无法继续这局棋。") }
        }
        .task(id: needsXiangqiHeatCheck) {
            // The first lookup verifies and decodes the weights. Keep it off
            // the main actor, and leave the notice hidden until it succeeds.
            guard needsXiangqiHeatCheck, xiangqiNetworkAvailable == nil else { return }
            let available = await Task.detached { XiangqiGame.hasNeuralEvaluator }.value
            guard !Task.isCancelled else { return }
            xiangqiNetworkAvailable = available
        }
        .task(id: botJob) {
            guard let job = botJob, let seat = activeSeat else { return }
            let revision = playRevision
            let start = online ? nearby.hostRoom?.game.round : local
            guard let start else { return }
            do { try await Task.sleep(for: .milliseconds(420)) } catch { return }
            let level = difficulty
            let worker = Task.detached(priority: .userInitiated) { start.computerMove(difficulty: level) }
            let decision = await withTaskCancellationHandler {
                await worker.value
            } onCancel: {
                worker.cancel()
            }
            guard !Task.isCancelled, job == botJob, let decision else { return }
            if online {
                do { try nearby.submitBoardComputer(decision, at: seat, revision: revision) }
                catch { moveFailed = true }
            } else if start.view(for: 0) == local.view(for: 0) {
                play(decision)
            }
        }
    }

    private func showing(_ value: Prompt) -> Binding<Bool> {
        Binding { prompt == value } set: { if !$0 { prompt = nil } }
    }

    private var status: some View {
        VStack(spacing: 5) {
            if online {
                if nearby.canRetry || nearby.status == .reconnecting {
                    if nearby.error == .checkpointFailed {
                        Text("存档操作失败，棋局已暂停。请解锁设备后重试。")
                    } else if !nearby.isHost && nearby.canRetry {
                        Text("未找到房主。请让房主在附近恢复棋局后重试。")
                    }
                    NearbyReconnectControls(session: nearby, labels: boardLobbyLabel)
                    if nearby.isHost, nearby.error == .unavailable, nearby.snapshot?.phase == .paused,
                       !nearby.replacementRequests.isEmpty {
                        VacancyControls(session: nearby)
                    }
                } else if let snapshot = nearby.snapshot, snapshot.phase == .paused {
                    Text(snapshot.pauseMessage)
                    if nearby.isHost { VacancyControls(session: nearby) }
                } else if !finished && nearby.pendingAction {
                    Text("正在确认落子…")
                } else if !finished && title != .star && title != .junqi {
                    Text(canPlay ? "轮到你了" : "等待对方落子")
                }
            }
            if saveFailed {
                Text("无法保存进度，请检查存储空间后重试。")
                if computerTurn {
                    Button("重试") { saveFailed = false; retryTurn += 1 }
                        .accessibilityIdentifier("retry-practice-turn")
                }
            } else if moveFailed || (online && nearby.error == .moveRejected) {
                Text("操作未生效，请根据当前棋盘重试。").foregroundStyle(.secondary)
            }
            if heatLimited && controlsComputer && connected && !finished && !scoringGo &&
                !deploying && history == nil &&
                position.reducesSearchWhenHot(at: difficulty, xiangqiNetworkAvailable: xiangqiNetworkAvailable == true) {
                PracticeHeatNotice()
            } else if title != .junqi {
                Text(title.name).font(.subheadline.bold()).foregroundStyle(.secondary)
            }
            switch position {
            case .gomoku(let view):
                if finished {
                    Text(result(view.board))
                        .font(.title.bold()).accessibilityIdentifier("gomoku-outcome")
                        .accessibilityValue(stoneName(view.board.winner))
                } else {
                    Text(view.board.turn == .black ? "黑棋落子" : "白棋落子")
                        .font(.title.bold()).accessibilityIdentifier("gomoku-turn")
                        .accessibilityValue(stoneName(view.board.turn))
                }
            case .go(let match):
                GoStatus(game: match.board)
            case .chess(let game):
                ChessStatus(board: game.board)
            case .xiangqi(let game):
                XiangqiStatus(board: game.board)
            case .junqi(let view):
                JunqiStatus(view: view, mode: mode, snapshot: nearby.snapshot, canPlay: canPlay)
            case .star(let match):
                StarStatus(match: match, mode: mode, snapshot: nearby.snapshot, canPlay: canPlay)
            }
            if title != .star && title != .junqi {
                ViewThatFits(in: .horizontal) {
                    HStack(spacing: 16) {
                        participant(first: true)
                        boardProgress
                        participant(first: false)
                    }
                    .fixedSize(horizontal: true, vertical: false)
                    VStack(spacing: 4) {
                        HStack(spacing: 12) {
                            participant(first: true)
                            participant(first: false)
                        }
                        boardProgress
                    }
                }
                .font(.subheadline)
            }
        }
        .multilineTextAlignment(.center)
        .frame(maxWidth: .infinity)
    }

    private func result(_ board: GomokuGame) -> LocalizedStringKey {
        switch board.outcome {
        case .won(let color): color == .black ? "黑棋获胜" : "白棋获胜"
        case .resigned(let color): color == .black ? "黑棋认输，白棋获胜" : "白棋认输，黑棋获胜"
        case .draw: "和棋"
        case .playing: "对弈中"
        }
    }

    private func stoneName(_ stone: GomokuStone?) -> Text {
        switch stone {
        case .black: Text("黑子")
        case .white: Text("白子")
        case nil: Text("和棋")
        }
    }

    @ViewBuilder private var boardProgress: some View {
        if case .go(let match) = position {
            Text(verbatim: match.board.size.label).monospacedDigit().foregroundStyle(.secondary)
        } else {
            Text("第 \(position.moveCount) 手").monospacedDigit().foregroundStyle(.secondary)
        }
    }

    private func participant(first: Bool) -> some View {
        let seat = first ? position.firstSeat : 1 - position.firstSeat
        return HStack(spacing: 6) {
            if title == .chess {
                Text(first ? "白方" : "黑方")
            } else if title == .xiangqi {
                Text(first ? "红方" : "黑方")
                    .foregroundStyle(first ? Color.red : Color.primary)
            } else {
                Circle().fill(first ? Color.black : .white)
                    .overlay(Circle().stroke(.gray, lineWidth: 0.6))
                    .frame(width: 15, height: 15)
                    .accessibilityLabel(stoneName(first ? .black : .white))
            }
            switch mode {
            case .nearby:
                Text(verbatim: nearby.snapshot?.boardPlayerLabel(at: seat) ?? "—")
            case .local: Text("棋手 \(seat + 1)")
            case .computer: Text(seat == 0 ? "你" : "电脑")
            }
        }
        .lineLimit(1)
        .fontWeight(activeSeat == seat ? .bold : .regular)
        .accessibilityElement(children: .combine)
    }

    #if os(visionOS)
    private var xiangqiPreview: XiangqiMove? {
        if case .xiangqi(.play(let move)) = pending?.move { return move }
        return nil
    }

    private func clearReplacedPreview() {
        if selection.origin != xiangqiPreview?.from { pending = nil }
    }

    #endif

    private var surface: some View {
        Group {
            switch position {
            case .gomoku(let view):
                let point = if case .gomoku(.place(let p)) = pending?.move { p } else { nil as GomokuPoint? }
                GomokuBoard(game: view.board, enabled: canPlay, flipped: flipped, pendingPoint: point) { point in
                    guard canPlay else { return }
                    makeMove(.gomoku(.place(point)))
                }
            case .junqi(let view):
                JunqiTableContent(view: view, canAct: canPlay, flipped: flipped, queuedPoint: pendingPoint,
                                  holdToFlip: moveMode == .instant, draft: $deployment, pick: $pick) { move in
                    makeMove(.junqi(move))
                }
                .onChange(of: pick.origin) {
                    if case .junqi(.move(let from, _)) = pending?.move, from != pick.origin { pending = nil }
                    if revealing && pick.origin != nil { pending = nil }
                }
            case .star(let match):
                StarBoardView(game: match.board, orientation: starOrientation, allowsInput: canPlay,
                              selection: $route, queuedMove: pendingStar) { move in
                    guard canPlay else { return }
                    makeMove(.star(.play(move)))
                }
                .onChange(of: route.path) {
                    if route.path.first != pendingStar?.path.first { pending = nil }
                }
            case .go(let match):
                let point = if case .go(.play(.place(let p))) = pending?.move { p } else { nil as Int? }
                GoBoard(game: match.board, flipped: flipped, enabled: canPlay, pending: point) { move in
                    guard canPlay else { return }
                    if case .place = move { makeMove(.go(.play(move))) }
                    else { play(.go(.play(move))) }
                }
            case .chess(let game):
                let preview = if case .chess(.play(let m)) = pending?.move { m } else { nil as ChessMove? }
                ChessBoard(game: game.board, flipped: flipped, allowsInput: canPlay,
                           selection: $chessSelection, pendingMove: preview) { move in
                    guard canPlay else { return }
                    makeMove(.chess(.play(move)))
                }
                .onChange(of: chessSelection) {
                    if chessSelection.origin != preview?.from || chessSelection.destination != nil { pending = nil }
                }
            case .xiangqi(let game):
                let preview = if case .xiangqi(.play(let m)) = pending?.move { m } else { nil as XiangqiMove? }
                XiangqiBoard(game: game.board, flipped: flipped, allowsInput: canPlay,
                             selection: $selection, pendingMove: preview) { move in
                    guard canPlay else { return }
                    makeMove(.xiangqi(.play(move)))
                }
                .onChange(of: selection.origin) {
                    if selection.origin != preview?.from { pending = nil }
                }
            }
        }
        .simultaneousGesture(
            LongPressGesture(minimumDuration: .infinity, maximumDistance: .infinity)
                .updating($adjusting) { _, state, _ in state = true },
            including: moveMode == .confirm ? .all : .subviews
        )
        #if !os(visionOS)
        .shadow(color: .black.opacity(0.15), radius: 9, y: 5)
        #endif
    }

    private var showPlayHint: Bool {
        #if os(visionOS)
        // The details panel already explains why the computer is paused.
        if saveFailed && computerTurn { return false }
        #endif
        return title != .junqi || computerTurn
    }

    @ViewBuilder private func actions(undoBesideBoard: Bool = false) -> some View {
        if deploying { junqiControls }
        if finished {
            if unified {
                UnifiedRoundActions(session: nearby, access: access, presentation: roundUI)
            } else if !online || nearby.isHost {
                Button("再来一局") {
                    do {
                        if online, let game = nearby.hostRoom?.game {
                            guard access.authorizeHosting() else { purchase(); return }
                            try nearby.rematch(game: game.rematchRound())
                        } else if !online {
                            let next = try local.nextRound()
                            if mode == .computer && !access.beginRound(next) {
                                if access.canBeginPractice { moveFailed = true } else { purchase() }
                                return
                            }
                            lastLocalStar = nil
                            local = next
                        }
                        moveFailed = false
                    } catch { moveFailed = true }
                }
                .buttonStyle(.borderedProminent).controlSize(.large)
                .accessibilityIdentifier(title.rawValue + "-rematch")
                if title == .star || title == .junqi {
                    Text("下一局轮换先手").font(.footnote).foregroundStyle(.secondary)
                } else {
                    Text(title == .xiangqi ? "下一局交换红黑" : "下一局交换黑白").font(.footnote).foregroundStyle(.secondary)
                }
                if !online {
                    Button("更换游戏") { chooseNext = true }
                        .buttonStyle(.bordered)
                        .accessibilityIdentifier("change-game")
                }
                if online {
                    VacancyControls(session: nearby)
                    GroupNextGame(session: nearby) {
                        guard access.authorizeHosting() else { purchase(); return false }
                        return true
                    } failed: { moveFailed = true }
                }
            } else if nearby.status == .joined {
                Text("等待房主再开一局").foregroundStyle(.secondary)
            }
        } else {
            ViewThatFits(in: .horizontal) {
                if proposal == nil && !textSize.isAccessibilitySize {
                    if title != .go {
                        HStack(spacing: 8) { playButtons(undoBesideBoard: undoBesideBoard) }
                            .fixedSize(horizontal: true, vertical: false)
                    }
                    HStack(spacing: 8) { playButtons(undoBesideBoard: undoBesideBoard) }
                        .controlSize(.regular)
                        .fixedSize(horizontal: true, vertical: false)
                        .frame(minHeight: 44)
                }
                VStack(spacing: 8) { playButtons(undoBesideBoard: undoBesideBoard) }
            }
            .buttonStyle(.bordered).controlSize(title == .go ? .regular : .large)
            .disabled(!connected || pending != nil || (online && nearby.pendingAction))
            if case .star(let match) = position, !computerTurn {
                StarRouteControls(game: match.board, allowsInput: canPlay, selection: $route)
            } else if case .go(let match) = position, !computerTurn {
                Text(goHint(match.board))
                    .font(.callout).foregroundStyle(.secondary)
            } else if showPlayHint {
                Text(computerTurn ? "电脑思考中…" : (title == .gomoku ? "轻点落子，或拖到交叉点后松开" : "轻点棋子再点目标，或直接拖动。"))
                    .font(.callout).foregroundStyle(.secondary)
            }
        }
        if !deploying { junqiControls }
    }

    @ViewBuilder private func playButtons(undoBesideBoard: Bool) -> some View {
        if case .go(let match) = position {
            if match.board.scoring {
                Button("确认计分") { play(.go(.play(.accept))) }
                    .buttonStyle(.borderedProminent)
                    .accessibilityIdentifier("go-accept").disabled(!canPlay)
                Button("继续对弈") { play(.go(.play(.resume))) }
                    .accessibilityIdentifier("go-resume").disabled(!canPlay)
            } else {
                if proposal == nil {
                    Button("停一手") { play(.go(.play(.pass))) }
                        .accessibilityIdentifier("go-pass").disabled(!canPlay)
                }
            }
        }
        if !undoBesideBoard { roundUndo.labelStyle(.titleOnly) }
        if (title == .xiangqi || title == .chess) && proposal == nil && mode != .computer {
            Button("提议和棋") { play(position.offer(.request(.draw))) }
                .accessibilityIdentifier("offer-draw")
        }
        Button("认输", role: .destructive) {
            resignRevision = playRevision
            prompt = .resign
        }
        .disabled(title == .junqi && !canPlay)
        .accessibilityIdentifier(title.rawValue + "-resign")
    }

    private func goHint(_ game: GoGame) -> LocalizedStringKey {
        if game.scoring { return "点选死子，双方确认。白棋已加 7.5 目。" }
        guard game.passed else { return "轻点落子，或拖到交叉点后松开" }
        if online && viewer != activeSeat { return "你已停一手，等待对方落子。" }
        return "对方停一手。再次停一手将开始计分。"
    }

    @ViewBuilder private var junqiControls: some View {
        if case .junqi(let view) = position {
            JunqiControls(view: view, canAct: canPlay, holdToFlip: moveMode == .instant,
                          draft: $deployment, pick: $pick) { move in
                if canPlay { play(.junqi(move)) }
            }
        }
    }

    @ViewBuilder private var roundUndo: some View {
        if title == .star && mode == .local {
            Button {
                if let previous = lastLocalStar {
                    lastLocalStar = nil
                    local = previous
                }
            } label: { Label("悔棋", systemImage: "arrow.uturn.backward") }
            .disabled(lastLocalStar == nil)
            .accessibilityIdentifier("undo-move")
        } else if case .go(let match) = position {
            if !match.board.scoring { undoControls().disabled(!match.board.canUndo) }
        } else if title != .junqi && (title != .star || mode == .computer) {
            undoControls()
        }
    }

    @ViewBuilder private func undoControls(strip: Bool = false) -> some View {
        if mode == .computer {
            Button {
                do {
                    var next = local
                    try next.undoPracticeTurn()
                    guard access.recordRound(next) else { saveFailed = true; return }
                    saveFailed = false
                    local = next
                    moveFailed = false
                } catch { moveFailed = true }
            } label: { Label("悔棋", systemImage: "arrow.uturn.backward") }
            .disabled(computerTurn || !local.canUndoPractice)
            .accessibilityIdentifier(strip ? "strip-undo" : "undo-move")
        } else if let proposal {
            let draw = proposal.kind == .draw
            if online && viewer == proposal.requester {
                Button("撤回请求") { play(position.offer(.decline(proposal.id))) }
                    .accessibilityIdentifier("withdraw-undo")
            } else {
                Text(draw ? "对方提议和棋。" : "对方想撤回上一手。")
                HStack {
                    Button(draw ? "同意和棋" : "同意悔棋") {
                        play(position.offer(.accept(proposal.id)), localSeat: 1 - proposal.requester)
                    }
                        .accessibilityIdentifier(draw ? "accept-draw" : "accept-undo")
                    Button("拒绝") { play(position.offer(.decline(proposal.id))) }
                        .accessibilityIdentifier("decline-undo")
                }
            }
        } else if let activeSeat, supportsUndo {
            Button { play(position.offer(.request(.undo)), localSeat: 1 - activeSeat) } label: {
                Label("请求悔棋", systemImage: "arrow.uturn.backward")
            }
                .disabled(position.moveCount == 0 || (online && viewer == activeSeat))
                .accessibilityIdentifier(strip ? "strip-undo" : "request-undo")
        }
    }

    private func cancelMove() {
        pending = nil
        selection.cancel()
        chessSelection.cancel()
        route.cancel()
        pick = JunqiPick()
    }

    private func confirmMove(_ id: UUID?) {
        guard moveMode == .confirm, canPlay,
              let move = BoardMoveDraft.take(&pending, id: id, turn: turn, adjusting: adjusting) else { return }
        cancelMove()
        play(move)
    }

    private func makeMove(_ move: BoardMove) {
        guard canPlay else { return }
        guard moveMode == .confirm else { play(move); return }
        // Keep hit testing on the real position. The origin stays selected so
        // another legal landing replaces the preview without playing either.
        cancelMove()
        switch (move, position) {
        case (.xiangqi(.play(let m)), .xiangqi(let match)): _ = selection.tap(m.from, in: match.board)
        case (.chess(.play(let m)), .chess(let match)): _ = chessSelection.tap(m.from, in: match.board)
        case (.star(.play(let m)), .star(let match)):
            if let from = m.path.first { route.tap(from, in: match.board) }
        case (.junqi(.move(let from, _)), _): pick = JunqiPick(origin: from)
        default: break
        }
        pending = BoardMoveDraft(move: move, turn: turn)
    }

    private func play(_ move: BoardMove?, localSeat: Int? = nil) {
        guard let move else { return }
        do {
            if online {
                try nearby.submitBoardMove(move)
            } else if let activeSeat {
                var next = local
                try next.apply(move, by: localSeat ?? activeSeat)
                if mode == .computer && !access.recordRound(next) { saveFailed = true; return }
                saveFailed = false
                if mode == .local && title == .star { lastLocalStar = local }
                local = next
            }
            moveFailed = false
        } catch { moveFailed = true }
    }
}

#Preview {
    BoardTable(title: .gomoku, mode: .local, nearby: .forGroups(),
                access: BoardAccess(keychainService: nil), purchase: {}, exit: {})
        #if os(visionOS)
        .environment(FreeBoardSpace())
        #endif
}

#if os(visionOS)
private extension BoardTable {
    var windowNeedsPanel: Bool {
        // Only the active player has a formation to edit. Keep recovery and
        // error panels available even while another player is setting up.
        (deploying && (!online || activeSeat == viewer)) || finished ||
        saveFailed || moveFailed ||
        !connected || (online && (nearby.yashiRecovery.needsPanel || nearby.error == .moveRejected))
    }

    var spatialNeedsPanel: Bool {
        windowNeedsPanel || (proposal != nil && display != .window)
    }

    var canMagnify: Bool {
        if case .go(let game) = position { return game.board.size.rawValue >= 13 }
        return title == .gomoku
    }

    @ViewBuilder var spatialSurface: some View {
        if case .detail(let sector) = focus {
            YashiPrecision(position: position, sector: sector, flipped: flipped, enabled: canPlay) { move in
                guard canPlay else { return }
                focus = .board
                if case .go(.play(.mark)) = move {
                    guard scoringGo else { return }
                    play(move)
                } else if !scoringGo {
                    makeMove(move)
                }
            }
        } else {
            ZStack {
                FittedBoard(aspect: aspect) { surface }
                    .disabled(focus == .picking)
                    .allowsHitTesting(focus != .picking)
                    .accessibilityHidden(focus == .picking)
                if focus == .picking { YashiPicker(focus: $focus) }
            }
        }
    }

    var magnify: some View {
        Button {
            if focus == .board {
                cancelMove()
                focus = .picking
            } else { focus = .board }
        } label: {
            if focus == .board {
                Label { Text("放大局部", tableName: "Yashi") } icon: { Image(systemName: "plus.magnifyingglass") }
                    .labelStyle(.iconOnly)
            } else {
                Label { Text("全盘", tableName: "Yashi") } icon: { Image(systemName: "minus.magnifyingglass") }
            }
        }.accessibilityIdentifier("yashi-focus")
    }

    var freeBoard: FreeBoardInputs {
        FreeBoardInputs(position: position, flipped: flipped, orientation: starOrientation,
                        playable: canPlay, focus: focus, selection: selection, chess: chessSelection,
                        route: route, pick: pick, deployment: deployment, pending: pending?.id,
                        revision: online ? playRevision : nil,
                        difficulty: controlsComputer ? difficulty : nil,
                        requiresPanel: spatialNeedsPanel || deploying || scoringGo,
                        saveFailed: saveFailed, moveFailed: moveFailed,
                        recovery: online ? nearby.yashiRecovery : .none,
                        awaitingMove: online && nearby.pendingAction)
    }

    var canUndoOnBoard: Bool {
        if case .go(let match) = position { return match.board.canUndo }
        return true
    }

    func leaveSpatialBoard() {
        cancelMove()
        if unified { roomDetails = true }
        else if mode == .computer || (!online && position.moveCount == 0) { exit() }
        else { prompt = .leave }
    }

    @ViewBuilder var spatialPlayer: some View {
        if let activeSeat {
            StarSeatBadge(seat: activeSeat)
            if online {
                Text(verbatim: nearby.snapshot?.boardPlayerLabel(at: activeSeat) ?? "—")
            } else if mode == .computer {
                Text(activeSeat == 0 ? "你" : "电脑")
            } else { Text("棋手 \(activeSeat + 1)") }
        }
    }

    var waitingForDeployment: some View {
        HStack {
            spatialPlayer
            Text("正在布阵")
        }
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("waiting-deployment")
    }

    @ViewBuilder var windowTurn: some View {
        if title == .junqi || title == .star {
            if let activeSeat {
                let local = mode.isLocalPlayer(activeSeat, in: nearby.snapshot)
                if local && canPlay {
                    StarSeatBadge(seat: activeSeat)
                    Text("轮到你了")
                        .accessibilityIdentifier(title.rawValue + "-turn")
                } else {
                    spatialPlayer
                    if !local { Text("走棋").fixedSize() }
                }
            }
        } else if case .go(let game) = position, scoringGo {
            Text(game.board.turn == .black ? "黑棋确认计分" : "白棋确认计分")
                .accessibilityIdentifier("go-turn")
        } else if online && !canPlay { Text("等待对方落子") }
        else if case .go(let game) = position, game.board.passed, proposal == nil {
            Text(goHint(game.board)).font(.headline).lineLimit(2)
        } else if title == .go || title == .gomoku {
            Text(activeSeat == position.firstSeat ? "黑棋落子" : "白棋落子")
                .accessibilityIdentifier(title.rawValue + "-turn")
        } else if title == .xiangqi || title == .chess {
            let first = activeSeat == position.firstSeat
            if title == .xiangqi {
                Text(first ? "红方走棋" : "黑方走棋").accessibilityIdentifier("xiangqi-turn")
            } else {
                Text(first ? "白方走棋" : "黑方走棋").accessibilityIdentifier("chess-turn")
            }
            if case .chess(let game) = position, game.board.inCheck { Text("将军") }
            if case .xiangqi(let game) = position, game.board.inCheck { Text("将军") }
        }
    }

    var spatialReview: some View {
        Button { history = BoardHistory(position: position, flipped: flipped, orientation: starOrientation) } label: {
            Label("复盘", systemImage: "clock.arrow.circlepath").labelStyle(.iconOnly)
        }
        .accessibilityIdentifier("review-board")
        .disabled(position.moveCount == 0 || pending != nil)
    }

    var spatialPlay: some View {
        YashiTable(title: title, watching: false,
                   backTitle: unified ? "房间" : mode == .computer ? "返回首页" : "返回",
                   back: leaveSpatialBoard,
                   session: online ? nearby : nil, freeBoard: freeBoard, display: $display, compact: !windowNeedsPanel) {
            spatialSurface
        } header: {
            HStack(spacing: 16) {
                Button(action: leaveSpatialBoard) {
                    Label(unified ? "房间" : "返回", systemImage: unified ? "person.3" : "chevron.left")
                        .labelStyle(.iconOnly)
                }
                .accessibilityIdentifier("match-leave")
                .buttonStyle(YashiRoundButton())
                HStack(spacing: 12) {
                    if spatialNeedsPanel {
                        Text(title.name).font(.headline)
                    } else if deploying {
                        waitingForDeployment
                    } else if case .go(let match) = position, scoringGo {
                        GoStatus(game: match.board)
                        Group {
                            if online && nearby.pendingAction { Text("正在确认落子…") }
                            else if computerTurn { Text("电脑思考中…") }
                            else if online && !canPlay { Text("等待对方落子") }
                            else { Text(goHint(match.board)) }
                        }.font(.title3).lineLimit(2)
                    } else if title == .star || title == .junqi {
                        Text(title.name).font(.headline)
                        HStack { spatialPlayer }.fixedSize()
                        boardProgress
                    } else {
                        participant(first: true)
                        Group {
                            if online && nearby.pendingAction { Text("正在确认落子…") }
                            else if computerTurn { Text("电脑思考中…") }
                            else if online && !canPlay { Text("等待对方落子") }
                            else if case .go(let match) = position, match.board.passed { Text(goHint(match.board)) }
                            else if title == .go || title == .gomoku {
                                Text(activeSeat == position.firstSeat ? "黑棋落子" : "白棋落子")
                                    .accessibilityIdentifier(title.rawValue + "-turn")
                            } else if case .chess(let match) = position {
                                ChessStatus(board: match.board)
                            } else if case .xiangqi(let match) = position {
                                XiangqiStatus(board: match.board)
                            }
                        }
                        .font(.headline).padding(.horizontal, 12).frame(minHeight: 52)
                        .background(Color.jade.opacity(0.83), in: Capsule())
                        .layoutPriority(1)
                        participant(first: false)
                    }
                }
                .padding(.horizontal, 16).frame(minHeight: 52)
                .lineLimit(1).allowsTightening(true).minimumScaleFactor(0.75)
                .dynamicTypeSize(...DynamicTypeSize.accessibility1)
                spatialReview.buttonStyle(YashiRoundButton())
            }
        } accessory: {
            spatialReview
        } tools: { windowed in
            if canMagnify && !finished && (windowed || freeBoard.needsDetails) { magnify }
            if !spatialNeedsPanel && !deploying { spatialTurnActions(windowed: windowed) }
            if !scoringGo && !finished { moveMenu }
        } status: { windowed in
            if finished { Text("终局", tableName: "Yashi") }
            else if saveFailed || (online && nearby.snapshot?.phase == .paused) { Text("棋局暂停", tableName: "Yashi") }
            else if !connected { Text("连接中断", tableName: "Yashi") }
            else if online && nearby.pendingAction { Text("正在确认落子…") }
            else if deploying {
                if canPlay { Text("请布阵") }
                else { waitingForDeployment }
            }
            else if computerTurn { Text("电脑思考中…") }
            else if windowed { windowTurn }
            else { Text(canPlay ? "轮到你了" : "等待对方落子") }
        } strip: {
            HStack(spacing: 10) {
                Group {
                    if finished { Text("终局", tableName: "Yashi") }
                    else if !connected || saveFailed { Text("棋局暂停", tableName: "Yashi") }
                    else if online && nearby.pendingAction { Text("正在确认落子…") }
                    else if computerTurn { Text("电脑思考中…") }
                    else if deploying { Text("正在布阵") }
                    else if case .go(let game) = position, scoringGo {
                        Text(game.board.turn == .black ? "黑棋确认计分" : "白棋确认计分")
                            .accessibilityIdentifier("strip-go-turn")
                    }
                    else { Text(canPlay ? "轮到你了" : "等待对方落子") }
                }
                .frame(minWidth: 128).padding(.horizontal, 8)
                if canMagnify && !finished && !freeBoard.needsDetails { magnify }
                if case .go = position, !spatialNeedsPanel && !scoringGo {
                    Button { play(.go(.play(.pass))) } label: {
                        Label("停一手", systemImage: "forward.end")
                    }.accessibilityIdentifier("go-pass").disabled(!canPlay || pending != nil)
                }
                if !spatialNeedsPanel && !deploying && !scoringGo && title != .junqi &&
                    (title != .star || mode == .computer) {
                    undoControls(strip: true)
                        .disabled(pending != nil || (online && nearby.pendingAction) || !canUndoOnBoard)
                }
            }
        } more: {
            Menu {
                FreeBoardCommands()
                Button {
                    cancelMove()
                    if title == .star { rotation = (rotation + 1) % 6 }
                    else { manuallyFlipped.toggle() }
                } label: { Label("翻转棋盘", systemImage: "arrow.triangle.2.circlepath") }
                .accessibilityIdentifier("flip-board")
                Button { showingRecord = true } label: { Label("最近落子", systemImage: "list.number") }
                if !spatialNeedsPanel {
                    if display == .free { spatialDrawOffer }
                    Button("认输", role: .destructive) {
                        resignRevision = playRevision
                        prompt = .resign
                    }.disabled((title == .junqi && !canPlay) || pending != nil || (online && nearby.pendingAction))
                    .accessibilityIdentifier(title.rawValue + "-resign")
                }
            } label: {
                Label { Text("更多", tableName: "Yashi") } icon: { Image(systemName: "ellipsis") }.labelStyle(.iconOnly)
            }
            .accessibilityIdentifier("yashi-more")
        } panel: {
            if spatialNeedsPanel { panel.frame(height: 280) }
        }
        .onChange(of: selection.origin) { if title == .xiangqi { clearReplacedPreview() } }
        .environment(\.yashiCovered, covered || history != nil || roomDetails || prompt != nil || chooseNext ||
                     roundUI.editing != nil || roundUI.purchase || showingRecord || !chessSelection.promotionChoices.isEmpty)
        .onChange(of: covered) { if covered { showingRecord = false } }
        .sheet(isPresented: $showingRecord) {
            ScrollView {
                if controlsComputer { ComputerLevel(level: difficulty, expanded: true) }
                status
                BoardRecentMoves(position: position, through: position.moveCount,
                                 starOrientation: starOrientation, flipped: flipped)
                Button("关闭") { showingRecord = false }
            }.padding(30)
        }
    }

    @ViewBuilder var spatialDrawOffer: some View {
        if (title == .xiangqi || title == .chess) && mode != .computer {
            Button("提议和棋") { play(position.offer(.request(.draw))) }
                .disabled(pending != nil || (online && nearby.pendingAction))
                .accessibilityIdentifier("offer-draw")
        }
    }

    @ViewBuilder func spatialTurnActions(windowed: Bool) -> some View {
        let blocked = pending != nil || (online && nearby.pendingAction)
        // Keep requests in the fixed-height rail. Opening a side panel would
        // move every intersection while the other player is aiming.
        if windowed && proposal != nil {
            VStack(spacing: 2) { roundUndo }
                .font(.callout)
                .dynamicTypeSize(...DynamicTypeSize.xLarge)
                .minimumScaleFactor(0.65)
                .disabled(blocked)
        } else if windowed {
            roundUndo.labelStyle(.titleOnly).disabled(blocked)
            spatialDrawOffer
        } else if title == .star && mode == .local {
            roundUndo.labelStyle(.iconOnly).disabled(blocked)
        }
        if scoringGo {
            Button("确认计分") { play(.go(.play(.accept))) }
                .buttonStyle(.borderedProminent).tint(Color.jade)
                .accessibilityIdentifier("go-accept").disabled(!canPlay)
            Button("继续对弈") { play(.go(.play(.resume))) }
                .accessibilityIdentifier("go-resume").disabled(!canPlay)
        } else if windowed, case .go = position, proposal == nil {
            Button("停一手") { play(.go(.play(.pass))) }
                .accessibilityIdentifier("go-pass").disabled(!canPlay || pending != nil)
        } else if case .star(let match) = position, !computerTurn && !hasConfirmation {
            StarRouteControls(game: match.board, allowsInput: canPlay, selection: $route)
                .dynamicTypeSize(.xxLarge)
        } else if title == .junqi {
            junqiControls.dynamicTypeSize(.xxLarge).frame(maxWidth: hasConfirmation ? 275 : 490)
        }
        if hasConfirmation {
            if windowed {
                // Reserve a stable pair of labeled controls without squeezing
                // undo, pass or draw out of the smallest window.
                confirmation().labelStyle(.titleOnly).frame(width: 234).tint(Color.jade)
                    .dynamicTypeSize(...DynamicTypeSize.large)
                    .allowsTightening(true)
            } else {
                confirmation().frame(width: 310).tint(Color.jade)
            }
        }
    }
}
#endif
