import XCTest

@MainActor final class YashiFlowTests: XCTestCase {
    override func setUpWithError() throws {
        try super.setUpWithError()
        #if !DEBUG || !targetEnvironment(simulator)
        throw XCTSkip("Requires isolated Debug simulator fixtures.")
        #endif
    }

    private func launch(_ scene: String? = nil, compact: Bool = false, largestText: Bool = false,
                        denySpace: Bool = false, canDismiss: Bool = false,
                        confirm: Bool = false, savedGame: String? = nil,
                        window: Bool? = nil, reduceMotion: Bool? = nil, arguments: [String] = []) -> XCUIApplication {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["-AppleLanguages", "(zh-Hans)", "-AppleLocale", "zh_CN",
                               "--isolated-practice", "--ui-test-host"]
        let run = UUID().uuidString
        app.launchEnvironment["BOARD_HOST_TEST"] = run
        if let reduceMotion { app.launchEnvironment["BOARD_TEST_REDUCE_MOTION"] = String(reduceMotion) }
        if let window { app.launchArguments += ["-board.display.test." + run, window ? "window" : "free"] }
        if let savedGame {
            app.launchArguments.append("--sample-save")
            app.launchEnvironment["YASHI_CASE"] = savedGame
        }
        if confirm {
            let key = UUID().uuidString
            app.launchEnvironment["BOARD_MODE_TEST"] = key
            app.launchArguments += ["-board.moveMode.test." + key, "confirm"]
        }
        if let scene { app.launchEnvironment["YASHI_SCENE"] = scene }
        if denySpace { app.launchArguments.append("--deny-first-space") }
        if canDismiss { app.launchArguments.append("--test-dismiss-space") }
        if compact { app.launchArguments.append("--compact") }
        if largestText { app.launchArguments.append("--largest-text") }
        app.launchArguments += arguments
        app.launch()
        return app
    }

    private func tap(_ id: String, in app: XCUIApplication) {
        let button = app.buttons.matching(identifier: id).firstMatch
        XCTAssertTrue(button.waitForExistence(timeout: 15), id)
        button.tap()
    }

    func testCaseSwitchingAndSetupRail() {
        let app = launch()
        let go = app.buttons["choose-go"]
        let open = app.buttons["yashi-open-case"]
        XCTAssertTrue(open.waitForExistence(timeout: 12))
        XCTAssertFalse(app.buttons["yashi-environment"].exists)
        XCTAssertTrue(go.isSelected)
        let rail = go.frame
        for title in ["star", "junqi", "chess", "xiangqi", "gomoku", "go"] {
            let button = app.buttons["choose-" + title]
            tap("choose-" + title, in: app)
            XCTAssertTrue(button.isSelected, title)
            XCTAssertEqual(open.label, button.label)
            XCTAssertFalse(app.buttons["mode-local"].exists)
            XCTAssertEqual(go.frame.midY, rail.midY, accuracy: 1)
        }
        tap("choose-go", in: app)
        checkPracticePanel(in: app)
        tap("setup-cancel", in: app)
        tap("board-practice", in: app)
        checkPracticePanel(in: app)
        tap("choose-gomoku", in: app)
        checkPracticePanel(in: app)
        XCTAssertEqual(go.frame.midY, rail.midY, accuracy: 1)
        tap("setup-start", in: app)
        XCTAssertTrue(app.buttons["point-7-7"].waitForExistence(timeout: 10))
        tap("match-leave", in: app)
        // An untouched practice round returns directly without a discard prompt.
        XCTAssertTrue(open.waitForExistence(timeout: 8))
        XCTAssertTrue(app.buttons["choose-gomoku"].isSelected)
        XCTAssertTrue(app.buttons["all-practice"].waitForExistence(timeout: 5))
        tap("continue-practice", in: app)
        XCTAssertTrue(app.buttons["point-7-7"].waitForExistence(timeout: 10))
    }

    private func checkPracticePanel(in app: XCUIApplication) {
        XCTAssertTrue(app.buttons["setup-start"].waitForExistence(timeout: 6))
        for mode in ["computer", "local", "nearby"] {
            XCTAssertFalse(app.buttons["mode-" + mode].exists)
        }
    }

    func testCompactSetupKeepsSelectedRules() {
        let app = launch("home", compact: true)
        tap("choose-junqi", in: app)
        tap("yashi-open-case", in: app)
        XCTAssertTrue(app.descendants(matching: .any)["junqi-variant"].wait(for: \.isHittable, toEqual: true, timeout: 6))
        XCTAssertTrue(app.buttons["setup-start"].isHittable)
        tap("choose-go", in: app)
        checkPracticePanel(in: app)
        tap("9×9", in: app)
        tap("setup-start", in: app)
        XCTAssertTrue(app.buttons["go-point-8-8"].waitForExistence(timeout: 12))
        XCTAssertFalse(app.buttons["go-point-9-9"].exists)
    }

    func testFreeGoScoringCanRetryFailedComputerSave() {
        let app = launch("goRetryTilt", window: false)
        let accept = app.buttons["go-accept"]
        XCTAssertTrue(accept.wait(for: \.isEnabled, toEqual: true, timeout: 15))
        accept.tap()
        let retry = app.buttons["retry-practice-turn"]
        XCTAssertTrue(retry.wait(for: \.isHittable, toEqual: true, timeout: 10))
        XCTAssertFalse(app.staticTexts["电脑思考中…"].exists)
        retry.tap()
        XCTAssertTrue(app.buttons["go-rematch"].waitForExistence(timeout: 10))
        XCTAssertFalse(retry.exists)
    }

    func testMarkingADeadGoStoneLeavesItsNeighborAlone() {
        let app = launch("goScoringTilt", window: false)
        let marked = app.buttons["go-point-6-4"]
        let neighbor = app.buttons["go-point-7-4"]
        XCTAssertTrue(marked.waitForExistence(timeout: 15))
        XCTAssertTrue(marked.isSelected)
        XCTAssertFalse(neighbor.isSelected)
        marked.tap()
        XCTAssertTrue(marked.wait(for: \.isSelected, toEqual: false, timeout: 5))
        XCTAssertFalse(neighbor.isSelected)
    }

    func testLargeDifficultySheetClearsTheGameRail() {
        for compact in [true, false] {
            let app = launch("home", compact: compact, largestText: true, savedGame: "xiangqi")
            tap("board-practice", in: app)
            tap("xiangqi-difficulty", in: app)
            let last = app.buttons["difficulty-ultimate"]
            XCTAssertTrue(last.waitForExistence(timeout: 5))
            for id in ["easy", "medium", "hard", "expert", "ultimate"] {
                XCTAssertTrue(app.buttons["difficulty-" + id].isHittable, id)
            }
            // Hittability alone previously passed even with the rail drawn on top.
            for id in ["choose-xiangqi", "start-display-window", "start-display-free", "setup-start"] {
                let underlying = app.buttons[id]
                XCTAssertFalse(underlying.exists && underlying.isHittable, id)
            }
            last.tap()
            XCTAssertTrue(last.waitForNonExistence(timeout: 5))
            tap("xiangqi-difficulty", in: app)
            XCTAssertTrue(last.waitForExistence(timeout: 5))
            XCTAssertTrue(last.isSelected)
            tap("difficulty-medium", in: app)
            XCTAssertTrue(app.buttons["setup-resume"].wait(for: \.isHittable, toEqual: true, timeout: 5))
            XCTAssertTrue(app.buttons["setup-start"].wait(for: \.isHittable, toEqual: true, timeout: 5))
            app.terminate()
        }
    }

    func testWindowShowsLocalizedPracticeTurn() {
        for game in ["star", "junqi"] {
            let app = launch(game, window: true, arguments: ["--practice-view", "-game.language.fixture", "es"])
            let turn = app.staticTexts[game + "-turn"]
            XCTAssertTrue(turn.waitForExistence(timeout: 10), game)
            XCTAssertEqual(turn.label, "Te toca")
            app.terminate()
        }
    }

    func testFreeBoardKeepsLocalizedTurnAheadOfModeSwitch() {
        for (language, label, large) in [
            ("es", "Juegan las rojas", false), ("es", "Juegan las rojas", true), ("en", "Red to move", true)
        ] {
            let app = launch("xiangqi", compact: true, largestText: large, window: false,
                             arguments: ["--practice-view", "-game.language.fixture", language])
            let toggle = app.buttons["strip-window"]
            XCTAssertTrue(toggle.wait(for: \.isEnabled, toEqual: true, timeout: 15))
            tap("strip-info", in: app)
            let turn = app.staticTexts["xiangqi-turn"]
            XCTAssertTrue(turn.waitForExistence(timeout: 5))
            XCTAssertEqual(turn.label, label)
            // Accessibility still reports the full string when the glyphs are clipped.
            // Check the space available for the single line, allowing font scaling.
            XCTAssertGreaterThan(turn.frame.width, turn.frame.height * (language == "es" ? 6 : 4.5))
            XCTAssertFalse(turn.frame.intersects(toggle.frame))
            switchDisplay("window", in: app)
            app.terminate()
        }
    }

    func testHomeLanguageInstructionsWrapOutsideTheToolbar() {
        for language in ["en", "es"] {
            let app = launch("home", compact: true, largestText: true,
                             arguments: ["-game.language.fixture", language])
            tap("game-language", in: app)
            let instructions = app.staticTexts["language-instructions"]
            XCTAssertTrue(instructions.waitForExistence(timeout: 6))
            XCTAssertGreaterThan(instructions.frame.height, 30, language)
            XCTAssertLessThanOrEqual(instructions.frame.maxY, app.buttons["language-zh-Hans"].frame.minY)
            XCTAssertTrue(app.buttons["language-es"].isHittable)
            app.terminate()
        }
    }

    func testLargePracticeOptionsFitBeforeScrolling() {
        let app = launch("home", compact: true, largestText: true, savedGame: "star",
                         arguments: ["--show-setup", "-game.language.fixture", "es", "-board.nickname", "Alex"])
        let profile = app.buttons["board-nickname"]
        XCTAssertTrue(profile.waitForExistence(timeout: 10))
        XCTAssertEqual(profile.value as? String, "Alex")
        let start = app.buttons["setup-start"]
        XCTAssertTrue(start.wait(for: \.isHittable, toEqual: true, timeout: 6))
        XCTAssertEqual(start.label, "Nueva partida")
        XCTAssertEqual(start.value as? String, "2 jugadores")
        XCTAssertTrue(app.buttons["setup-resume"].isHittable)

        // Tapping can auto-scroll a clipped choice. Check both rows first.
        for (title, choices) in [("star", ["2 jugadores", "3 jugadores", "4 jugadores", "6 jugadores"]),
                                 ("go", ["9×9", "13×13", "19×19"])] {
            if title == "go" { tap("choose-go", in: app) }
            let difficulty = app.buttons[title + "-difficulty"]
            XCTAssertTrue(difficulty.wait(for: \.isHittable, toEqual: true, timeout: 6))
            XCTAssertTrue(difficulty.label.contains("Dificultad"))
            XCTAssertLessThanOrEqual(difficulty.frame.maxY, start.frame.minY)
            for label in choices {
                let option = app.buttons[label]
                XCTAssertTrue(option.isHittable, label)
                XCTAssertLessThanOrEqual(option.frame.maxY, difficulty.frame.minY, label)
            }
            tap(choices.last!, in: app)
            XCTAssertTrue(app.buttons[choices.last!].isSelected)
            if title == "star" { XCTAssertEqual(start.value as? String, "6 jugadores") }
        }
    }

    func testCompactSavedPracticeActionsStayVisible() {
        checkSavedPracticeActions(compact: true, largestText: true)
    }

    func testSavedPracticeActionsStayVisible() {
        checkSavedPracticeActions(compact: false, largestText: false)
    }

    private func checkSavedPracticeActions(compact: Bool, largestText: Bool) {
        let app = launch("home", compact: compact, largestText: largestText)
        tap("choose-xiangqi", in: app)
        tap("board-practice", in: app)
        tap("setup-start", in: app)
        XCTAssertTrue(app.buttons["xq-point-9-0"].waitForExistence(timeout: 15))
        tap("match-leave", in: app)
        tap("board-practice", in: app)
        let resume = app.buttons["setup-resume"]
        let start = app.buttons["setup-start"]
        XCTAssertTrue(resume.waitForExistence(timeout: 6))
        // Check before tapping. XCTest can scroll a button into view on tap.
        XCTAssertTrue(resume.wait(for: \.isHittable, toEqual: true, timeout: 3))
        XCTAssertTrue(start.isHittable)
        start.tap()
        XCTAssertTrue(app.buttons["setup-replace"].waitForExistence(timeout: 5))
        tap("保留原存档", in: app)
        // Closing the alert restores the panel's depth. Wait for the button
        // to be targetable again before asking XCTest to synthesize a tap.
        XCTAssertTrue(app.buttons["setup-replace"].waitForNonExistence(timeout: 5))
        XCTAssertTrue(resume.wait(for: \.isHittable, toEqual: true, timeout: 5))
        resume.tap()
        XCTAssertTrue(app.buttons["xq-point-9-0"].waitForExistence(timeout: 15))
    }

    private func checkGameChoices(in app: XCUIApplication) {
        for name in ["gomoku", "go", "star", "xiangqi", "chess", "junqi"] {
            let choice = app.buttons["choose-" + name]
            XCTAssertTrue(choice.wait(for: \.isHittable, toEqual: true, timeout: 6), name)
        }
    }

    func testChangingPracticeGameReopensFreeBoard() {
        let app = launch(window: false)
        for action in ["choose-gomoku", "board-practice", "setup-start"] { tap(action, in: app) }
        XCTAssertTrue(app.buttons["point-7-7"].waitForExistence(timeout: 12))
        tap("yashi-more", in: app)
        XCTAssertTrue(app.buttons["free-reset"].waitForExistence(timeout: 5))
        for action in ["gomoku-resign", "confirm-resign", "change-game"] { tap(action, in: app) }
        checkGameChoices(in: app)
        tap("choose-xiangqi", in: app)
        XCTAssertTrue(app.buttons["choose-xiangqi"].isSelected)
        tap("setup-start", in: app)
        XCTAssertTrue(app.buttons["xq-point-6-4"].waitForExistence(timeout: 15))
        tap("yashi-more", in: app)
        XCTAssertTrue(app.buttons["free-reset"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.buttons["free-retry"].exists)
    }

    private func checkResume(_ app: XCUIApplication, watching: Bool = false) {
        let resume = app.buttons["free-retry"]
        XCTAssertTrue(resume.wait(for: \.isHittable, toEqual: true, timeout: 12))
        XCTAssertEqual(resume.label, watching ? "继续观战" : "继续自由棋盘")
        XCTAssertTrue(app.buttons["switch-to-window"].isHittable)
        XCTAssertTrue(app.buttons[watching ? "watch-back" : "match-leave"].isHittable)
        XCTAssertFalse(app.buttons["yashi-more"].exists)
        XCTAssertFalse(app.otherElements["yashi-board"].exists)
        XCTAssertFalse(app.buttons["yashi-inspect"].exists)
        XCTAssertFalse(app.sliders.firstMatch.exists)
    }

    // Let the simulator finish opening the immersive scene before querying
    // its accessibility tree. Still require the real controls to be hittable.
    private func enterFreeBoard(_ app: XCUIApplication, action: () -> Void) {
        let run = app.launchEnvironment["BOARD_HOST_TEST"] ?? ""
        let placed = XCTDarwinNotificationExpectation(notificationName: "media.jenny.BoardGames.placed.\(run)")
        action()
        wait(for: [placed], timeout: 15)
        XCTAssertTrue(app.buttons["strip-window"].wait(for: \.isEnabled, toEqual: true, timeout: 15))
    }

    private func switchDisplay(_ destination: String, in app: XCUIApplication) {
        let returning = destination == "window" && !app.buttons["free-retry"].exists
        let toggle = app.buttons[returning ? "strip-window" : "switch-to-" + destination]
        XCTAssertTrue(toggle.wait(for: \.isHittable, toEqual: true, timeout: 15))
        XCTAssertTrue(toggle.wait(for: \.isEnabled, toEqual: true, timeout: 10))
        if destination == "free" { enterFreeBoard(app) { toggle.tap() } }
        else { toggle.tap() }
        let other = app.buttons[destination == "window" ? "switch-to-free" : "strip-window"]
        XCTAssertTrue(other.waitForExistence(timeout: 15))
        XCTAssertTrue(other.wait(for: \.isEnabled, toEqual: true, timeout: 10))
        XCTAssertFalse(app.buttons["free-retry"].exists)
    }

    func testHomeChoicePersistsAndInGameSwitchIsTemporary() {
        let app = launch("homeTilt", compact: true, largestText: true)
        let window = app.buttons["start-display-window"]
        let free = app.buttons["start-display-free"]
        XCTAssertTrue(window.wait(for: \.isSelected, toEqual: true, timeout: 8))
        XCTAssertTrue(free.isHittable)
        XCTAssertLessThanOrEqual(app.buttons["choose-go"].frame.maxY, window.frame.minY)
        XCTAssertLessThanOrEqual(window.frame.maxY, app.buttons["board-practice"].frame.minY)
        free.tap()
        XCTAssertTrue(free.wait(for: \.isSelected, toEqual: true, timeout: 4))
        app.terminate()
        app.launch()
        XCTAssertTrue(free.wait(for: \.isSelected, toEqual: true, timeout: 8))
        tap("board-practice", in: app)
        enterFreeBoard(app) { tap("setup-start", in: app) }
        switchDisplay("window", in: app)
        tap("match-leave", in: app)
        XCTAssertTrue(free.wait(for: \.isSelected, toEqual: true, timeout: 8))
    }

    func testWindowChoiceInSettingsStartsPracticeWithoutOpeningSpace() {
        let app = launch()
        tap("start-display-free", in: app)
        XCTAssertTrue(app.buttons["start-display-free"].wait(for: \.isSelected, toEqual: true, timeout: 5))
        tap("board-settings", in: app)
        XCTAssertTrue(app.buttons["settings-close"].waitForExistence(timeout: 5))
        // visionOS can expose both the sheet and the window behind it.
        let picker = app.segmentedControls["board-display"]
        XCTAssertTrue(picker.buttons["自由棋盘"].wait(for: \.isSelected, toEqual: true, timeout: 5))
        picker.buttons["窗口棋盘"].tap()
        XCTAssertTrue(picker.buttons["窗口棋盘"].wait(for: \.isSelected, toEqual: true, timeout: 5))
        tap("settings-close", in: app)
        XCTAssertTrue(app.buttons["settings-close"].waitForNonExistence(timeout: 5))
        XCTAssertTrue(app.buttons["start-display-window"].wait(for: \.isSelected, toEqual: true, timeout: 5))
        for action in ["choose-gomoku", "board-practice", "setup-start"] { tap(action, in: app) }
        XCTAssertTrue(app.buttons["switch-to-free"].waitForExistence(timeout: 12))
        XCTAssertFalse(app.buttons["switch-to-window"].exists)
        XCTAssertEqual(app.buttons["undo-move"].label, "悔棋")
        tap("point-7-7", in: app)
        XCTAssertTrue(app.buttons["review-board"].wait(for: \.isEnabled, toEqual: true, timeout: 6))
        tap("yashi-more", in: app)
        XCTAssertTrue(app.buttons["flip-board"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.buttons["free-reset"].exists)
    }

    func testWindowHandlesAllSixGames() {
        for scene in ["chess", "xiangqi", "star", "junqi", "go", "gomoku"] {
            let app = launch(scene, compact: true, largestText: true)
            XCTAssertTrue(app.buttons["switch-to-free"].waitForExistence(timeout: 15), scene)
            XCTAssertTrue(app.buttons["match-leave"].isHittable, scene)
            XCTAssertFalse(app.buttons["switch-to-window"].exists, scene)
            let review = app.buttons["review-board"]
            let offersDraw = scene == "chess" || scene == "xiangqi"
            XCTAssertEqual(app.buttons["offer-draw"].exists, offersDraw, scene)
            XCTAssertFalse(app.buttons[scene + "-resign"].exists, scene)
            switch scene {
            case "chess":
                tap("chess-point-6-4", in: app)
                tap("chess-point-4-4", in: app)
                XCTAssertTrue(app.staticTexts["chess-turn"].wait(for: \.label, toEqual: "黑方走棋", timeout: 5))
            case "xiangqi":
                XCTAssertEqual(app.buttons["xq-point-9-0"].label, "红方第 9 路，第 1 横线")
                tap("xq-point-6-4", in: app)
                tap("xq-point-5-4", in: app)
                XCTAssertTrue(app.staticTexts["xiangqi-turn"].wait(for: \.label, toEqual: "黑方走棋", timeout: 5))
            case "star":
                tap("star-point--4-6", in: app)
                tap("star-point--4-4", in: app)
            case "junqi":
                let tile = app.buttons["jq-point-30"]
                XCTAssertTrue((tile.value as? String)?.contains("暗子") == true)
                tile.press(forDuration: 0.7)
                XCTAssertTrue(review.wait(for: \.isEnabled, toEqual: true, timeout: 6))
                XCTAssertTrue((tile.value as? String)?.contains("暗子") == false)
                XCTAssertTrue((app.buttons["jq-point-31"].value as? String)?.contains("暗子") == true)
            default:
                let point = scene == "go" ? "go-point-6-6" : "point-5-5"
                tap(point, in: app)
                XCTAssertTrue(app.buttons[point].wait(for: \.isEnabled, toEqual: false, timeout: 5), scene)
            }
            XCTAssertTrue(review.wait(for: \.isEnabled, toEqual: true, timeout: 6), scene)
            if offersDraw {
                let undo = app.buttons["request-undo"]
                let draw = app.buttons["offer-draw"]
                XCTAssertEqual(undo.label, "请求悔棋")
                XCTAssertTrue(undo.isHittable && draw.isHittable, scene)
                XCTAssertFalse(undo.frame.intersects(draw.frame), scene)
            }
            // Replay must keep the same set and return to the original turn.
            review.tap()
            tap("replay-previous", in: app)
            let next = app.buttons["replay-next"]
            XCTAssertTrue(next.wait(for: \.isEnabled, toEqual: true, timeout: 4), scene)
            next.tap()
            XCTAssertTrue(next.wait(for: \.isEnabled, toEqual: false, timeout: 4), scene)
            tap("close-replay", in: app)
            XCTAssertTrue(review.waitForExistence(timeout: 5), scene)
            XCTAssertTrue(review.isEnabled, scene)
            app.terminate()
        }
    }

    func testWindowDrawAndUndoRespectConfirmationAndFreeBoard() {
        let app = launch("chess", compact: true, largestText: true, confirm: true, window: true)
        let draw = app.buttons["offer-draw"]
        XCTAssertTrue(draw.wait(for: \.isHittable, toEqual: true, timeout: 15))
        tap("chess-point-6-4", in: app)
        tap("chess-point-4-4", in: app)
        XCTAssertTrue(draw.wait(for: \.isEnabled, toEqual: false, timeout: 5))
        XCTAssertFalse(app.buttons["request-undo"].isEnabled)
        tap("confirm-move", in: app)
        XCTAssertTrue(draw.wait(for: \.isEnabled, toEqual: true, timeout: 5))
        XCTAssertTrue(app.buttons["request-undo"].isHittable)
        let pawn = app.buttons["chess-point-4-4"]
        let frame = pawn.frame
        draw.tap()
        XCTAssertTrue(app.buttons["accept-draw"].wait(for: \.isHittable, toEqual: true, timeout: 5))
        XCTAssertEqual(pawn.frame, frame)
        tap("decline-undo", in: app)
        XCTAssertTrue(draw.waitForExistence(timeout: 5))
        XCTAssertEqual(pawn.frame, frame)
        switchDisplay("free", in: app)
        XCTAssertFalse(draw.exists)
        tap("yashi-more", in: app)
        XCTAssertTrue(draw.waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["chess-resign"].exists)
    }

    func testWindowRequestKeepsIntersectionsInPlace() {
        let app = launch("gomoku", window: true)
        let center = app.buttons["point-7-7"]
        let edge = app.buttons["point-0-14"]
        XCTAssertTrue(center.waitForExistence(timeout: 12))
        let frames = [center.frame, edge.frame]
        for response in ["decline-undo", "accept-undo"] {
            tap("request-undo", in: app)
            XCTAssertTrue(app.buttons[response].wait(for: \.isHittable, toEqual: true, timeout: 5))
            XCTAssertEqual([center.frame, edge.frame], frames)
            XCTAssertFalse(app.descendants(matching: .any)["yashi-details"].firstMatch.exists)
            tap(response, in: app)
            XCTAssertTrue(app.buttons["request-undo"].waitForExistence(timeout: 5))
            XCTAssertEqual([center.frame, edge.frame], frames)
        }
    }

    func testWindowNearbyGoRequestAndWaitingScore() {
        let app = launch("goRequest", compact: true, largestText: true, confirm: true, window: true)
        let decline = app.buttons["decline-undo"]
        XCTAssertTrue(decline.wait(for: \.isHittable, toEqual: true, timeout: 15))
        XCTAssertTrue(app.buttons["accept-undo"].isHittable)
        XCTAssertFalse(decline.frame.intersects(app.buttons["confirm-move"].frame))
        XCTAssertFalse(app.buttons["go-pass"].exists)
        XCTAssertEqual(app.staticTexts["go-turn"].label, "黑棋落子")
        let point = app.buttons["go-point-6-6"]
        let frame = point.frame
        decline.tap()
        XCTAssertTrue(app.buttons["go-pass"].waitForExistence(timeout: 5))
        XCTAssertEqual(point.frame, frame)
        tap("go-pass", in: app)
        XCTAssertTrue(app.staticTexts["go-score"].waitForExistence(timeout: 5))
        XCTAssertEqual(app.staticTexts["go-turn"].label, "白棋确认计分")
        XCTAssertFalse(app.buttons["go-accept"].isEnabled)
        switchDisplay("free", in: app)
        let strip = app.staticTexts["strip-go-turn"]
        XCTAssertTrue(strip.waitForExistence(timeout: 15))
        XCTAssertEqual(strip.label, "白棋确认计分")
        XCTAssertFalse(app.buttons["go-accept"].isEnabled)
    }

    func testLargePracticeHintFollowsCurrentVariant() {
        let app = launch("home", compact: true, largestText: true)
        tap("choose-junqi", in: app)
        tap("board-practice", in: app)
        tap("junqi-variant", in: app)
        tap("四国军棋 · 四暗", in: app)
        let hint = app.staticTexts["1 位真人 · 3 位电脑棋手"]
        XCTAssertTrue(hint.waitForExistence(timeout: 6))
        tap("choose-star", in: app)
        tap("6 人", in: app)
        tap("choose-go", in: app)
        XCTAssertTrue(app.buttons["go-difficulty"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.staticTexts["与电脑对弈 · 可随时续局"].exists)
        tap("choose-junqi", in: app)
        XCTAssertTrue(hint.waitForExistence(timeout: 6))
    }

    func testWindowGuestWaitsForJunqiDeployment() {
        let app = launch("junqiWaiting", window: true)
        let waiting = app.descendants(matching: .any)["waiting-deployment"]
        XCTAssertTrue(waiting.waitForExistence(timeout: 15))
        XCTAssertTrue(waiting.label.contains("青禾"), waiting.label)
        XCTAssertTrue(waiting.label.contains("正在布阵"), waiting.label)
        XCTAssertFalse(app.buttons["jq-deploy"].exists)
        XCTAssertFalse(app.staticTexts["请布阵"].exists)
        XCTAssertFalse(app.descendants(matching: .any)["yashi-details"].firstMatch.exists)
    }

    func testDeploymentPanelSurvivesRoundTripWithoutMovingTheWindowBoard() {
        let app = launch("junqiDeploy", window: true)
        let deploy = app.buttons["jq-deploy"]
        XCTAssertTrue(deploy.wait(for: \.isHittable, toEqual: true, timeout: 15))
        let board = app.descendants(matching: .any)["window-junqi"].firstMatch
        let start = board.frame
        XCTAssertGreaterThan(start.width, 0)
        switchDisplay("free", in: app)
        XCTAssertTrue(deploy.wait(for: \.isEnabled, toEqual: true, timeout: 10))
        XCTAssertEqual(app.buttons.matching(identifier: "jq-deploy").count, 1)
        switchDisplay("window", in: app)
        XCTAssertTrue(deploy.wait(for: \.isHittable, toEqual: true, timeout: 10))
        XCTAssertEqual(board.frame.midX, start.midX, accuracy: 1)
        XCTAssertEqual(board.frame.width, start.width, accuracy: 1)
    }

    func testWindowDeploymentPanelFollowsTheActingPlayer() {
        let app = launch("junqiDeploy", window: true)
        XCTAssertTrue(app.buttons["jq-deploy"].wait(for: \.isHittable, toEqual: true, timeout: 15))
        tap("jq-deploy", in: app)
        let waiting = app.descendants(matching: .any)["waiting-deployment"]
        XCTAssertTrue(waiting.waitForExistence(timeout: 8))
        XCTAssertTrue(waiting.label.contains("云舟"), waiting.label)
        XCTAssertFalse(app.buttons["jq-deploy"].exists)
        XCTAssertFalse(app.descendants(matching: .any)["yashi-details"].firstMatch.exists)
        switchDisplay("free", in: app)
        XCTAssertTrue(waiting.waitForExistence(timeout: 8))
        XCTAssertFalse(app.buttons["jq-deploy"].exists)
    }

    func testDisplayChoiceSurvivesPracticeRematchInBothDirections() {
        for window in [false, true] {
            let app = launch("homeTilt", window: window)
            for action in ["choose-gomoku", "board-practice"] { tap(action, in: app) }
            if window { tap("setup-start", in: app) }
            else { enterFreeBoard(app) { tap("setup-start", in: app) } }
            switchDisplay(window ? "free" : "window", in: app)
            for action in ["yashi-more", "gomoku-resign", "confirm-resign", "gomoku-rematch"] {
                tap(action, in: app)
            }
            XCTAssertTrue(app.buttons["gomoku-rematch"].waitForNonExistence(timeout: 5))
            let toggle = app.buttons[window ? "strip-window" : "switch-to-free"]
            XCTAssertTrue(toggle.wait(for: \.isEnabled, toEqual: true, timeout: 15))
            XCTAssertTrue(app.buttons["point-7-7"].waitForExistence(timeout: 12))
            XCTAssertEqual(toggle.label, window ? "切换到窗口棋盘" : "切换到自由棋盘")
            app.terminate()
        }
    }

    func testRematchFromGameSetupKeepsTheCurrentBoard() {
        let app = launch("homeTilt", window: false)
        for action in ["choose-gomoku", "board-practice"] { tap(action, in: app) }
        enterFreeBoard(app) { tap("setup-start", in: app) }
        switchDisplay("window", in: app)
        for action in ["yashi-more", "gomoku-resign", "confirm-resign", "change-game"] {
            tap(action, in: app)
        }
        let rematch = app.buttons["setup-start"]
        XCTAssertTrue(rematch.wait(for: \.isHittable, toEqual: true, timeout: 8))
        XCTAssertEqual(rematch.label, "再来一局")
        rematch.tap()
        XCTAssertTrue(rematch.waitForNonExistence(timeout: 6))
        XCTAssertTrue(app.buttons["gomoku-rematch"].waitForNonExistence(timeout: 5))
        XCTAssertTrue(app.buttons["switch-to-free"].wait(for: \.isEnabled, toEqual: true, timeout: 10))
        XCTAssertTrue(app.buttons["point-7-7"].isHittable)
    }

    private func startNearbyFreeBoard() -> XCUIApplication {
        let app = launch("lineup", window: false)
        for action in ["room-players", "lineup-member-1", "lineup-member-2"] {
            tap(action, in: app)
        }
        enterFreeBoard(app) { tap("lineup-start", in: app) }
        return app
    }

    func testNearbyRematchKeepsWindowAfterLeavingFreeBoard() {
        let app = startNearbyFreeBoard()
        switchDisplay("window", in: app)
        for action in ["yashi-more", "go-resign", "confirm-resign", "go-rematch"] {
            tap(action, in: app)
        }
        XCTAssertTrue(app.buttons["go-rematch"].waitForNonExistence(timeout: 5))
        XCTAssertTrue(app.buttons["switch-to-free"].wait(for: \.isEnabled, toEqual: true, timeout: 12))
        XCTAssertTrue(app.buttons["go-point-6-6"].waitForExistence(timeout: 12))
        XCTAssertFalse(app.buttons["switch-to-window"].exists)
    }

    func testNearbyRematchAfterClosingSpaceWaitsForLocalChoice() {
        let app = launch("lineup", canDismiss: true)
        for action in ["room-players", "lineup-member-1", "lineup-member-2", "lineup-start"] {
            tap(action, in: app)
        }
        switchDisplay("free", in: app)
        for action in ["yashi-more", "go-resign", "confirm-resign"] { tap(action, in: app) }
        let rematch = app.buttons["go-rematch"]
        XCTAssertTrue(rematch.waitForExistence(timeout: 8))
        let dismiss = app.buttons["free-test-dismiss"]
        XCTAssertTrue(dismiss.wait(for: \.isEnabled, toEqual: true, timeout: 12))
        dismiss.tap()
        checkResume(app)
        rematch.tap()
        XCTAssertTrue(rematch.waitForNonExistence(timeout: 5))
        checkResume(app)
        switchDisplay("window", in: app)
        XCTAssertTrue(app.buttons["go-point-6-6"].waitForExistence(timeout: 12))
    }

    func testWindowGoScoringCanResume() {
        let app = launch("go", compact: true, largestText: true, window: true)
        tap("go-point-6-6", in: app)
        tap("go-pass", in: app)
        tap("go-pass", in: app)
        XCTAssertTrue(app.staticTexts["go-score"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["go-accept"].isHittable)
        tap("go-resume", in: app)
        XCTAssertTrue(app.buttons["go-pass"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.buttons["go-point-6-6"].isEnabled)
    }

    func testWindowAndFreeKeepOnePendingMove() {
        let app = launch("go", confirm: true, window: false)
        let confirm = app.buttons["confirm-move"]
        tap("go-point-6-6", in: app)
        XCTAssertTrue(confirm.wait(for: \.isEnabled, toEqual: true, timeout: 5))
        switchDisplay("window", in: app)
        XCTAssertTrue(app.buttons["go-point-6-6"].isSelected)
        XCTAssertTrue(confirm.isEnabled)
        switchDisplay("free", in: app)
        XCTAssertTrue(confirm.isEnabled)
        switchDisplay("window", in: app)
        confirm.tap()
        XCTAssertTrue(app.buttons["go-point-6-6"].wait(for: \.isEnabled, toEqual: false, timeout: 6))
        XCTAssertFalse(confirm.isEnabled)
        XCTAssertTrue(app.staticTexts["go-turn"].wait(for: \.label, toEqual: "白棋落子", timeout: 5))
    }

    func testFirstFreeBoardHintAfterSwitchIsShownOnlyOnce() {
        let app = launch("xiangqi", canDismiss: true, window: true)
        let hint = app.descendants(matching: .any)["free-movement-hint"]
        let ready = app.buttons["free-test-dismiss"]
        switchDisplay("free", in: app)
        XCTAssertTrue(hint.waitForExistence(timeout: 12))
        switchDisplay("window", in: app)
        XCTAssertTrue(hint.waitForNonExistence(timeout: 5))
        switchDisplay("free", in: app)
        XCTAssertTrue(ready.wait(for: \.isEnabled, toEqual: true, timeout: 12))
        XCTAssertFalse(hint.waitForExistence(timeout: 2))
    }

    func testWindowAfterDenialAndCrownKeepsXiangqi() {
        let app = launch("xiangqi", denySpace: true, canDismiss: true, window: false)
        checkResume(app)
        switchDisplay("window", in: app)
        tap("xq-point-6-4", in: app)
        tap("xq-point-5-4", in: app)
        switchDisplay("free", in: app)
        let dismiss = app.buttons["free-test-dismiss"]
        XCTAssertTrue(dismiss.wait(for: \.isEnabled, toEqual: true, timeout: 12))
        XCTAssertTrue(app.descendants(matching: .any)["free-movement-hint"].waitForExistence(timeout: 4))
        dismiss.tap()
        checkResume(app)
        switchDisplay("window", in: app)
        XCTAssertEqual(app.staticTexts["xiangqi-turn"].label, "黑方走棋")
        XCTAssertTrue(app.buttons["review-board"].isEnabled)
    }

    // Xiangqi and Go also have multi-turn notation and scoring tests below.
    func testOtherSpectatorsScrubBetweenWindowAndFreeWithoutGainingInput() {
        for (scene, prefix) in [("gomoku", "point-"), ("chess", "chess-point-"),
                                ("star", "star-point-"), ("junqi", "jq-point-")] {
            let app = launch("watch-" + scene + "Tilt", window: true)
            XCTAssertTrue(app.staticTexts["1 / 1"].firstMatch.waitForExistence(timeout: 15), scene)
            XCTAssertFalse(hasPlayablePoint(prefix, in: app), scene)
            tap("watch-previous", in: app)
            switchDisplay("free", in: app)
            tap("strip-info", in: app)
            XCTAssertTrue(app.staticTexts["0 / 1"].firstMatch.waitForExistence(timeout: 6), scene)
            XCTAssertFalse(hasPlayablePoint(prefix, in: app), scene)
            tap("watch-live", in: app)
            switchDisplay("window", in: app)
            XCTAssertTrue(app.staticTexts["1 / 1"].firstMatch.waitForExistence(timeout: 6), scene)
            XCTAssertFalse(hasPlayablePoint(prefix, in: app), scene)
            app.terminate()
        }
    }

    func testWindowSpectatorPreservesCursorAndCantPlay() {
        let app = launch("watch", window: false)
        tap("strip-info", in: app)
        tap("watch-mark-2", in: app)
        switchDisplay("window", in: app)
        XCTAssertTrue(app.staticTexts["15 / 30"].firstMatch.waitForExistence(timeout: 6))
        XCTAssertFalse(hasPlayablePoint("go-point-", in: app))
        tap("watch-previous", in: app)
        switchDisplay("free", in: app)
        XCTAssertTrue(app.staticTexts["14 / 30"].waitForExistence(timeout: 6))
        switchDisplay("window", in: app)
        tap("watch-live", in: app)
        XCTAssertTrue(app.staticTexts["30 / 30"].firstMatch.waitForExistence(timeout: 6))
        XCTAssertFalse(hasPlayablePoint("go-point-", in: app))
    }

    func testSpaceDenialOffersResumeAndReturnsToHome() {
        let app = launch(compact: true, largestText: true, denySpace: true, window: false)
        for action in ["choose-gomoku", "board-practice", "setup-start"] { tap(action, in: app) }
        checkResume(app)
        XCTAssertFalse(app.buttons["point-7-7"].exists)
        tap("match-leave", in: app)
        XCTAssertTrue(app.buttons["board-practice"].waitForExistence(timeout: 8))
    }

    func testXiangqiResumesAfterDenialAndSpaceDismissal() {
        // Board attachments can be absent from XCUI even when visible.
        // Check placement, the actual side to move and history on both opens.
        let app = launch("xiangqiResume", denySpace: true, canDismiss: true, window: false)
        for attempt in 0...1 {
            checkResume(app)
            tap("free-retry", in: app)
            let dismiss = app.buttons["free-test-dismiss"]
            XCTAssertTrue(dismiss.wait(for: \.isEnabled, toEqual: true, timeout: 15))
            if attempt == 0 { tap("strip-info", in: app) }
            XCTAssertEqual(app.staticTexts["xiangqi-turn"].label, "黑方走棋")
            XCTAssertTrue(app.buttons["review-board"].isEnabled)
            XCTAssertFalse(app.buttons["free-retry"].exists)
            if attempt == 0 { dismiss.tap() }
        }
    }

    private func standUpright(_ app: XCUIApplication, point: String) {
        let square = app.buttons[point]
        XCTAssertTrue(square.waitForExistence(timeout: 18))
        tap("yashi-more", in: app)
        XCTAssertTrue(app.descendants(matching: .any)["free-alignment"].exists)
        XCTAssertTrue(app.buttons["free-horizontal"].isEnabled)
        tap("free-vertical", in: app)
        XCTAssertTrue(square.wait(for: \.isHittable, toEqual: true, timeout: 5))
    }

    func testChessPawnDragAfterStandingUpright() {
        let app = launch("chess", window: false)
        standUpright(app, point: "chess-point-6-4")
        let pawn = app.buttons["chess-point-6-4"]
        tap("chess-point-6-4", in: app)
        let landing = app.buttons["chess-point-4-4"]
        XCTAssertTrue(landing.wait(for: \.isEnabled, toEqual: true, timeout: 5))
        pawn.press(forDuration: 0.4, thenDragTo: landing, withVelocity: .slow, thenHoldForDuration: 0.3)
        tap("strip-info", in: app)
        XCTAssertTrue(app.buttons["review-board"].wait(for: \.isEnabled, toEqual: true, timeout: 5))
        XCTAssertTrue((landing.value as? String)?.contains("白方兵") == true)
    }

    func testFreeStarDragAfterStandingUpright() {
        // Use an upright board for diagonal XCUI drags. With a flat attachment
        // visionOS 27.0 automation sends +144 for a -144 vertical delta.
        // Cover level-board taps in the six-game test and drag on device.
        let app = launch("star", window: false)
        standUpright(app, point: "star-point--4-6")
        tap("star-point--4-6", in: app)
        let destination = app.buttons["star-point--4-4"]
        XCTAssertTrue(destination.waitForExistence(timeout: 6))
        app.buttons["star-point--4-6"].press(forDuration: 0.4, thenDragTo: destination,
                                           withVelocity: .slow, thenHoldForDuration: 0.3)
        tap("strip-info", in: app)
        XCTAssertTrue(app.buttons["review-board"].wait(for: \.isEnabled, toEqual: true, timeout: 6))
    }

    func testOpeningChessCaseAfterChangingSelection() {
        let app = launch()
        tap("choose-chess", in: app)
        let item = app.buttons["yashi-open-case"]
        XCTAssertTrue(item.wait(for: \.label, toEqual: app.buttons["choose-chess"].label, timeout: 5))
        tap("yashi-open-case", in: app)
        checkPracticePanel(in: app)
    }

    func testAllOtherSpatialBoardsFromHome() {
        let app = launch(window: false)
        for (title, point) in [("chess", "chess-point-7-0"), ("xiangqi", "xq-point-9-0"),
                               ("junqi", "jq-point-30"), ("star", "star-point--4-6"),
                               ("go", "go-point-0-0"), ("gomoku", "point-7-7")] {
            tap("choose-" + title, in: app)
            tap("board-practice", in: app)
            XCTAssertFalse(app.buttons["mode-local"].exists)
            tap("setup-start", in: app)
            XCTAssertTrue(app.buttons[point].waitForExistence(timeout: 10), title)
            XCTAssertTrue(app.buttons[point].isHittable, title)
            XCTAssertFalse(app.buttons["yashi-inspect"].exists)
            XCTAssertFalse(app.sliders.firstMatch.exists)
            tap("yashi-more", in: app)
            tap("free-reset", in: app)
            XCTAssertTrue(app.buttons[point].wait(for: \.isHittable, toEqual: true, timeout: 5))
            switch title {
            case "chess":
                // A level board used to route a pawn tap to the crown one rank nearer.
                tap("chess-point-7-4", in: app)
                XCTAssertTrue(app.buttons["chess-point-7-4"].wait(for: \.isSelected, toEqual: true, timeout: 4))
                tap("chess-point-6-3", in: app)
                XCTAssertTrue(app.buttons["chess-point-6-3"].wait(for: \.isSelected, toEqual: true, timeout: 4))
                tap("chess-point-6-4", in: app)
                XCTAssertTrue(app.buttons["chess-point-6-4"].wait(for: \.isSelected, toEqual: true, timeout: 4))
                // Wait for the spatial accessibility tree to publish both legal targets.
                for square in ["chess-point-5-4", "chess-point-4-4"] {
                    XCTAssertTrue(app.buttons[square].wait(for: \.isEnabled, toEqual: true, timeout: 5), square)
                }
                assertUnavailable(app.buttons["chess-point-5-3"])
                tap("chess-point-4-4", in: app)
            case "xiangqi":
                tap("xq-point-6-4", in: app)
                tap("xq-point-5-4", in: app)
            case "junqi":
                app.buttons[point].press(forDuration: 0.65)
            case "star":
                // Empty sockets become accessible destinations only after selection.
                tap(point, in: app)
                XCTAssertTrue(app.buttons["star-point--4-4"].waitForExistence(timeout: 5))
                tap("star-point--4-4", in: app)
            default:
                tap(point, in: app)
            }
            tap("strip-info", in: app)
            XCTAssertTrue(app.buttons["review-board"].wait(for: \.isEnabled, toEqual: true, timeout: 6), title)
            tap("match-leave", in: app)
            XCTAssertTrue(app.buttons["board-practice"].waitForExistence(timeout: 8))
        }
    }

    // visionOS sometimes exposes a disabled empty square in the UI test tree.
    // It must never be an actionable destination.
    private func assertUnavailable(_ target: XCUIElement, file: StaticString = #filePath, line: UInt = #line) {
        XCTAssertFalse(target.exists && target.isEnabled, file: file, line: line)
    }

    func testPromotionSurvivesLoweringTheSpatialBoard() {
        checkPromotion(launch("chess", window: false))
    }

    func testWindowPromotionInCompactBoard() {
        checkPromotion(launch("chess", compact: true, largestText: true, window: true))
    }

    private func checkPromotion(_ app: XCUIApplication) {
        XCTAssertTrue(app.buttons["chess-point-6-0"].waitForExistence(timeout: 12))
        // 1. a4 h5 2. a5 h4 3. a6 h3 4. axb7 hxg2 5. bxa8=Q
        for (from, to) in [("6-0", "4-0"), ("1-7", "3-7"), ("4-0", "3-0"), ("3-7", "4-7"),
                           ("3-0", "2-0"), ("4-7", "5-7"), ("2-0", "1-1"), ("5-7", "6-6"),
                           ("1-1", "0-0")] {
            for point in [from, to] {
                let button = app.buttons["chess-point-" + point]
                XCTAssertTrue(button.wait(for: \.isEnabled, toEqual: true, timeout: 5), point)
                button.tap()
            }
        }
        let queen = app.buttons["chess-promote-queen"]
        XCTAssertTrue(queen.wait(for: \.isHittable, toEqual: true, timeout: 5))
        queen.tap()
        XCTAssertTrue(app.buttons["chess-point-1-4"].wait(for: \.isEnabled, toEqual: true, timeout: 5))
        XCTAssertTrue((app.buttons["chess-point-0-0"].value as? String)?.contains("白方后") == true)
    }

    func testDestinationsFollowSelectionWithoutPlaying() {
        let chess = launch("chess", window: false)
        let knight = chess.buttons["chess-point-7-6"]
        XCTAssertTrue(knight.waitForExistence(timeout: 12))
        knight.tap()
        XCTAssertTrue(knight.wait(for: \.isSelected, toEqual: true, timeout: 4))
        for file in [5, 7] {
            let landing = chess.buttons["chess-point-5-" + String(file)]
            XCTAssertTrue(landing.waitForExistence(timeout: 3))
            XCTAssertTrue(landing.isEnabled)
        }
        assertUnavailable(chess.buttons["chess-point-5-6"])
        tap("chess-point-6-0", in: chess)
        XCTAssertFalse(knight.isSelected)
        assertUnavailable(chess.buttons["chess-point-5-5"])
        XCTAssertTrue(chess.buttons["chess-point-4-0"].isEnabled)
        tap("strip-info", in: chess)
        XCTAssertFalse(chess.buttons["review-board"].isEnabled)
        chess.terminate()

        let xiangqi = launch("xiangqi", window: false)
        tap("xq-point-7-1", in: xiangqi)
        // A cannon can land before the screen or capture the horse beyond it.
        XCTAssertTrue(xiangqi.buttons["xq-point-3-1"].isEnabled)
        XCTAssertFalse(xiangqi.buttons["xq-point-2-1"].isEnabled)
        XCTAssertTrue(xiangqi.buttons["xq-point-0-1"].isEnabled)
        tap("strip-info", in: xiangqi)
        XCTAssertFalse(xiangqi.buttons["review-board"].isEnabled)
        tap("xq-point-7-1", in: xiangqi)
        XCTAssertFalse(xiangqi.buttons["xq-point-0-1"].isEnabled)
    }

    func testFirstXiangqiLiftUsesNaturalPlacement() {
        let app = launch("xiangqi", window: true, reduceMotion: false, arguments: ["--practice-view"])
        let run = app.launchEnvironment["BOARD_HOST_TEST"] ?? ""
        let lift = XCTDarwinNotificationExpectation(notificationName: "media.jenny.BoardGames.lifted.\(run)")
        enterFreeBoard(app) { tap("switch-to-free", in: app) }
        wait(for: [lift], timeout: 3)
        XCTAssertFalse(app.buttons["switch-to-free"].exists)
    }

    func testRepeatedXiangqiSwitchesKeepOnePlayableBoard() throws {
        let app = launch("xiangqiTilt", window: true, reduceMotion: false)
        let run = try XCTUnwrap(app.launchEnvironment["BOARD_HOST_TEST"])
        let turn = app.staticTexts["xiangqi-turn"]
        XCTAssertTrue(turn.waitForExistence(timeout: 15))
        XCTAssertEqual(turn.label, "红方走棋")
        // Keep the same match alive. Relaunching the app between round trips
        // cannot detect stale attachments or a lost window anchor on re-entry.
        for pass in 1...3 {
            let lift = XCTDarwinNotificationExpectation(notificationName: "media.jenny.BoardGames.lifted.\(run)")
            switchDisplay("free", in: app)
            wait(for: [lift], timeout: 3)
            XCTAssertEqual(app.buttons.matching(identifier: "strip-window").count, 1, "Entry \(pass)")
            XCTAssertFalse(app.buttons["switch-to-free"].exists)
            if pass == 3 {
                tap("xq-point-6-4", in: app)
                let target = app.buttons["xq-point-5-4"]
                XCTAssertTrue(target.wait(for: \.isEnabled, toEqual: true, timeout: 5))
                target.tap()
            }
            let land = XCTDarwinNotificationExpectation(notificationName: "media.jenny.BoardGames.landed.\(run)")
            switchDisplay("window", in: app)
            wait(for: [land], timeout: 3)
            XCTAssertEqual(app.buttons.matching(identifier: "switch-to-free").count, 1, "Return \(pass)")
            XCTAssertFalse(app.buttons["strip-window"].exists)
            XCTAssertTrue(turn.wait(for: \.label, toEqual: pass == 3 ? "黑方走棋" : "红方走棋", timeout: 5))
        }
        XCTAssertTrue(app.buttons["review-board"].isEnabled)
    }

    func testReducedMotionXiangqiKeepsTheMoveWithoutEitherFlight() throws {
        let app = launch("xiangqiTilt", window: true, reduceMotion: true)
        let run = try XCTUnwrap(app.launchEnvironment["BOARD_HOST_TEST"])
        let lift = XCTDarwinNotificationExpectation(notificationName: "media.jenny.BoardGames.lifted.\(run)")
        let land = XCTDarwinNotificationExpectation(notificationName: "media.jenny.BoardGames.landed.\(run)")
        lift.isInverted = true
        land.isInverted = true
        switchDisplay("free", in: app)
        XCTAssertEqual(app.buttons.matching(identifier: "strip-window").count, 1)
        tap("xq-point-6-4", in: app)
        let target = app.buttons["xq-point-5-4"]
        XCTAssertTrue(target.wait(for: \.isEnabled, toEqual: true, timeout: 5))
        target.tap()
        switchDisplay("window", in: app)
        XCTAssertTrue(app.staticTexts["xiangqi-turn"].wait(for: \.label, toEqual: "黑方走棋", timeout: 5))
        XCTAssertFalse(app.buttons["strip-window"].exists)
        wait(for: [lift, land], timeout: 0.5)
    }

    func testBlockedXiangqiLiftPlacesOnePlayableBoard() {
        let app = launch("xiangqiTilt", window: true, reduceMotion: false, arguments: ["--blocked-lift"])
        let run = app.launchEnvironment["BOARD_HOST_TEST"] ?? ""
        let lift = XCTDarwinNotificationExpectation(notificationName: "media.jenny.BoardGames.lifted.\(run)")
        lift.isInverted = true
        switchDisplay("free", in: app)
        wait(for: [lift], timeout: 0.3)
        XCTAssertFalse(app.buttons["switch-to-free"].exists)
        XCTAssertEqual(app.buttons.matching(identifier: "strip-window").count, 1)
        tap("xq-point-7-1", in: app)
        XCTAssertTrue(app.buttons["xq-point-3-1"].wait(for: \.isEnabled, toEqual: true, timeout: 5))
        switchDisplay("window", in: app)
        XCTAssertFalse(app.buttons["strip-window"].exists)
    }

    func testAttachedStripXiangqi() { checkAttachedStrip("xiangqi") }
    func testAttachedStripChess() { checkAttachedStrip("chess") }
    func testAttachedStripGo() { checkAttachedStrip("go") }
    func testAttachedStripStar() { checkAttachedStrip("star") }
    func testAttachedStripJunqi() { checkAttachedStrip("junqi") }
    func testAttachedStripGomoku() { checkAttachedStrip("gomoku") }

    private func checkAttachedStrip(_ title: String) {
        let app = launch(title + "Tilt", window: true, reduceMotion: false)
        // A direct fallback also shows all the controls. On the centered
        // fixture, require both flights to have actually finished.
        let run = app.launchEnvironment["BOARD_HOST_TEST"] ?? ""
        let lift = XCTDarwinNotificationExpectation(notificationName: "media.jenny.BoardGames.lifted.\(run)")
        switchDisplay("free", in: app)
        wait(for: [lift], timeout: 3)
        XCTAssertFalse(app.buttons["switch-to-window"].exists, title)
        XCTAssertFalse(app.buttons["match-leave"].exists, title)
        XCTAssertTrue(app.buttons["yashi-more"].isEnabled, title)
        XCTAssertEqual(app.buttons.matching(identifier: "strip-window").count, 1, title)
        tap("strip-info", in: app)
        XCTAssertTrue(app.buttons["match-leave"].waitForExistence(timeout: 5), title)
        XCTAssertTrue(app.buttons["review-board"].exists, title)
        tap("strip-info", in: app)
        XCTAssertTrue(app.buttons["match-leave"].waitForNonExistence(timeout: 5), title)
        let land = XCTDarwinNotificationExpectation(notificationName: "media.jenny.BoardGames.landed.\(run)")
        switchDisplay("window", in: app)
        wait(for: [land], timeout: 3)
        XCTAssertTrue(app.buttons["match-leave"].isEnabled, title)
        XCTAssertFalse(app.buttons["strip-window"].exists, title)
    }

    func testStripCanCollapseDetailsAndReturnToWindow() {
        let app = launch("xiangqiTilt", window: false, arguments: ["--practice-view", "-xiangqi.difficulty", "hard"])
        let info = app.buttons["strip-info"]
        XCTAssertTrue(info.wait(for: \.isEnabled, toEqual: true, timeout: 20))
        let level = app.descendants(matching: .any)["match-computer-level"].firstMatch
        XCTAssertFalse(level.exists)
        XCTAssertFalse(app.buttons["switch-to-window"].exists)
        XCTAssertFalse(app.buttons["free-info"].exists)
        XCTAssertFalse(app.buttons["match-leave"].exists)
        XCTAssertTrue(app.buttons["yashi-more"].isEnabled)
        info.tap()
        XCTAssertTrue(level.waitForExistence(timeout: 5))
        XCTAssertEqual(level.value as? String, "进阶")
        XCTAssertTrue(app.buttons["match-leave"].isEnabled)
        info.tap()
        XCTAssertTrue(level.waitForNonExistence(timeout: 5))
        switchDisplay("window", in: app)
        XCTAssertEqual(level.value as? String, "进阶")
        switchDisplay("free", in: app)
        XCTAssertFalse(level.exists)
        info.tap()
        XCTAssertTrue(level.waitForExistence(timeout: 5))
        XCTAssertEqual(level.value as? String, "进阶")
    }

    func testStarSelectionLeavesInfoCollapsed() {
        let app = launch("starTilt", window: false)
        let info = app.buttons["strip-info"]
        XCTAssertTrue(info.wait(for: \.isEnabled, toEqual: true, timeout: 20))
        XCTAssertFalse(app.buttons["match-leave"].exists)
        tap("star-point--4-6", in: app)
        XCTAssertTrue(app.buttons["star-point--4-4"].waitForExistence(timeout: 5))
        XCTAssertTrue(info.isEnabled)
        XCTAssertFalse(app.buttons["match-leave"].exists)
        tap("star-point--4-4", in: app)
        XCTAssertFalse(app.buttons["match-leave"].exists)
    }

    func testSpectatorCanUseStripWithFreeBoardAsDefault() {
        // End the previous simulator fixture before opening the lobby. A
        // relaunch from an active space can leave XCTest on its old scene.
        let previousApp = XCUIApplication()
        if previousApp.state != .notRunning {
            previousApp.terminate()
            XCTAssertTrue(previousApp.wait(for: .notRunning, timeout: 10))
        }
        let app = launch("watchXiangqiTilt", window: false, arguments: ["--enter-from-room"])
        let watch = app.buttons["fixture-watch"]
        XCTAssertTrue(watch.wait(for: \.isHittable, toEqual: true, timeout: 15))
        watch.tap()
        let previous = app.buttons["strip-previous"].firstMatch
        XCTAssertTrue(previous.wait(for: \.isEnabled, toEqual: true, timeout: 20))
        XCTAssertEqual(app.staticTexts["strip-cursor"].label, "2/2")
        XCTAssertFalse(app.buttons["watch-previous"].exists)
        XCTAssertFalse(app.buttons["switch-to-window"].exists)
        tap("strip-info", in: app)
        XCTAssertTrue(app.buttons["watch-previous"].waitForExistence(timeout: 6))
        tap("strip-info", in: app)
        XCTAssertTrue(app.buttons["watch-previous"].waitForNonExistence(timeout: 6))
        tap("strip-previous", in: app)
        XCTAssertTrue(app.staticTexts["strip-cursor"].wait(for: \.label, toEqual: "1/2", timeout: 6))
        tap("strip-info", in: app)
        XCTAssertTrue(app.staticTexts["1 / 2"].waitForExistence(timeout: 6))
    }

    func testSpectatorStripScrubsAndPreservesCursor() {
        // Bring the bottom edge into the simulator's fixed field of view.
        let app = launch("watchXiangqiTilt", window: true)
        switchDisplay("free", in: app)
        let previous = app.buttons["strip-previous"].firstMatch
        XCTAssertTrue(previous.waitForExistence(timeout: 20))
        XCTAssertTrue(previous.wait(for: \.isEnabled, toEqual: true, timeout: 5))
        XCTAssertFalse(app.buttons["strip-undo"].exists)
        XCTAssertFalse(app.descendants(matching: .any)["match-computer-level"].firstMatch.exists)
        tap("strip-previous", in: app)
        XCTAssertTrue(app.staticTexts["strip-cursor"].wait(for: \.label, toEqual: "1/2", timeout: 6))
        tap("strip-next", in: app)
        XCTAssertTrue(app.staticTexts["strip-cursor"].wait(for: \.label, toEqual: "2/2", timeout: 6))
        tap("strip-previous", in: app)
        tap("strip-live", in: app)
        XCTAssertTrue(app.staticTexts["strip-cursor"].wait(for: \.label, toEqual: "2/2", timeout: 6))
        tap("strip-previous", in: app)
        tap("strip-window", in: app)
        XCTAssertTrue(app.buttons["switch-to-free"].waitForExistence(timeout: 10))
        XCTAssertTrue(app.staticTexts["1 / 2"].exists)
        XCTAssertFalse(hasPlayablePoint("xq-point-", in: app))
    }

    func testFreeXiangqiControlsAndMove() {
        let app = launch("xiangqiTilt", largestText: true, window: false)
        let soldier = app.buttons["xq-point-6-4"]
        XCTAssertTrue(soldier.waitForExistence(timeout: 18))
        XCTAssertEqual(soldier.label, "红方第 5 路，第 4 横线")
        XCTAssertTrue(hasPlayablePoint("xq-point-", in: app))
        XCTAssertFalse(app.buttons["yashi-inspect"].exists)
        XCTAssertFalse(app.sliders.firstMatch.exists)
        tap("yashi-more", in: app)
        tap("free-lock", in: app)
        tap("xq-point-6-4", in: app)
        let target = app.buttons["xq-point-5-4"]
        XCTAssertTrue(target.wait(for: \.isEnabled, toEqual: true, timeout: 5))
        tap("yashi-more", in: app)
        XCTAssertEqual(app.buttons["free-lock"].label, "解锁棋盘")
        XCTAssertFalse(app.buttons["free-horizontal"].isEnabled)
        XCTAssertFalse(app.buttons["free-vertical"].isEnabled)
        tap("free-reset", in: app)
        XCTAssertTrue(target.isEnabled)
        target.tap()
        tap("strip-info", in: app)
        XCTAssertTrue(app.buttons["review-board"].wait(for: \.isEnabled, toEqual: true, timeout: 6))
        tap("yashi-more", in: app)
        tap("free-lock", in: app)
        tap("yashi-more", in: app)
        XCTAssertEqual(app.buttons["free-lock"].label, "锁定棋盘")
        tap("free-reset", in: app)
    }

    func testFreeXiangqiElephantCanLandOnRightEdge() {
        let app = launch("xiangqi", window: false)
        let right = app.buttons["xq-point-7-8"]
        tap("xq-point-9-6", in: app)
        XCTAssertTrue(right.wait(for: \.isEnabled, toEqual: true, timeout: 5))
        XCTAssertTrue(app.buttons["xq-point-7-4"].isEnabled)
        // The adjacent file contains a selectable red cannon.
        assertUnavailable(app.buttons["xq-point-7-6"])
        right.tap()
        tap("strip-info", in: app)
        XCTAssertTrue(app.buttons["review-board"].wait(for: \.isEnabled, toEqual: true, timeout: 6))
        XCTAssertTrue((right.value as? String)?.contains("红相") == true)
    }

    func testFreeXiangqiHorizontalDrag() {
        let app = launch("xiangqi", window: false)
        let cannon = app.buttons["xq-point-7-1"]
        let target = app.buttons["xq-point-7-6"]
        XCTAssertTrue(cannon.wait(for: \.isHittable, toEqual: true, timeout: 15))
        cannon.tap()
        XCTAssertTrue(target.wait(for: \.isEnabled, toEqual: true, timeout: 5))
        cannon.press(forDuration: 0.45, thenDragTo: target, withVelocity: .slow, thenHoldForDuration: 0.35)
        tap("strip-info", in: app)
        XCTAssertTrue(app.buttons["review-board"].wait(for: \.isEnabled, toEqual: true, timeout: 5))
        XCTAssertTrue((target.value as? String)?.contains("红炮") == true)
    }

    func testFreeXiangqiCannonCaptureAcrossRiver() {
        // XCUIAutomation on visionOS 27.0 reported +715 for a -715 row drag
        // on this attachment. Check row captures by tap, file drags above,
        // and verify the long depth gesture on a physical headset.
        let app = launch("xiangqi", window: false)
        let cannon = app.buttons["xq-point-7-1"]
        let horse = app.buttons["xq-point-0-1"]
        XCTAssertTrue(cannon.wait(for: \.isHittable, toEqual: true, timeout: 15))
        cannon.tap()
        XCTAssertTrue(horse.wait(for: \.isEnabled, toEqual: true, timeout: 5))
        horse.tap()
        tap("strip-info", in: app)
        XCTAssertTrue(app.buttons["review-board"].wait(for: \.isEnabled, toEqual: true, timeout: 6))
        XCTAssertTrue((horse.value as? String)?.contains("红炮") == true)
    }

    func testXiangqiSpectatorNotationTracksTheCursor() {
        let app = launch("watchXiangqi")
        XCTAssertTrue(app.buttons["switch-to-free"].waitForExistence(timeout: 12))
        XCTAssertTrue(app.staticTexts["2 / 2"].firstMatch.waitForExistence(timeout: 25))
        tap("watch-roster", in: app)
        XCTAssertTrue(app.staticTexts["红方，兵五进一"].firstMatch.waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["黑方，卒5进1"].firstMatch.exists)
        tap("watch-dismiss", in: app)
        tap("watch-previous", in: app)
        XCTAssertTrue(app.staticTexts["1 / 2"].firstMatch.waitForExistence(timeout: 5))
        tap("watch-roster", in: app)
        XCTAssertTrue(app.staticTexts["红方，兵五进一"].firstMatch.waitForExistence(timeout: 5))
        XCTAssertFalse(app.staticTexts["黑方，卒5进1"].exists)
    }

    func testXiangqiSpokenMovesUseTheGameLanguage() {
        for (language, red, black) in [
            ("zh-Hant", "紅方，兵五進一", "黑方，卒5進1"),
            ("en", "Red soldier, From file 5, rank 4 to file 5, rank 5",
             "Black soldier, From file 5, rank 4 to file 5, rank 5"),
            ("es", "Soldado rojo, De columna 5, fila 4 a columna 5, fila 5",
             "Soldado negro, De columna 5, fila 4 a columna 5, fila 5")
        ] {
            let app = launch("watchXiangqi", window: true, arguments: ["-game.language.fixture", language])
            XCTAssertTrue(app.staticTexts["2 / 2"].firstMatch.waitForExistence(timeout: 25))
            tap("watch-roster", in: app)
            XCTAssertTrue(app.staticTexts[red].firstMatch.waitForExistence(timeout: 5), language)
            XCTAssertTrue(app.staticTexts[black].firstMatch.exists, language)
            app.terminate()
        }
    }

    func testFreeXiangqiSpectatorScrubsWithoutPlaying() {
        let app = launch("watchXiangqi", window: false)
        tap("strip-info", in: app)
        let point = app.buttons["xq-point-5-4"]
        XCTAssertTrue(app.staticTexts["2 / 2"].waitForExistence(timeout: 25))
        XCTAssertFalse(hasPlayablePoint("xq-point-", in: app))
        XCTAssertFalse(app.buttons["watch-adjust"].exists)
        tap("watch-previous", in: app)
        XCTAssertTrue(app.staticTexts["1 / 2"].waitForExistence(timeout: 5))
        tap("yashi-more", in: app)
        XCTAssertTrue(app.buttons["free-vertical"].wait(for: \.isEnabled, toEqual: true, timeout: 5))
        // A presented menu hides the timeline from the accessibility tree.
        // Verify the actual menu action and dismissal before querying the cursor.
        let reset = app.buttons["free-reset"]
        XCTAssertTrue(reset.wait(for: \.isHittable, toEqual: true, timeout: 5))
        reset.tap()
        XCTAssertTrue(reset.waitForNonExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["1 / 2"].waitForExistence(timeout: 5))
        XCTAssertFalse(hasPlayablePoint("xq-point-", in: app))
        tap("watch-live", in: app)
        XCTAssertTrue(app.staticTexts["2 / 2"].waitForExistence(timeout: 5))
        XCTAssertFalse(hasPlayablePoint("xq-point-", in: app))
        tap("watch-back", in: app)
        XCTAssertTrue(app.buttons["board-practice"].waitForExistence(timeout: 8))
        XCTAssertFalse(point.exists)
    }

    func testFreeXiangqiPracticeFromHome() {
        let app = launch(window: false)
        tap("choose-xiangqi", in: app)
        tap("board-practice", in: app)
        tap("setup-start", in: app)
        let soldier = app.buttons["xq-point-6-4"]
        XCTAssertTrue(soldier.waitForExistence(timeout: 15))
        tap("strip-info", in: app)
        tap("move-mode", in: app)
        tap("move-mode-confirm", in: app)
        soldier.tap()
        tap("xq-point-5-4", in: app)
        let confirm = app.buttons["confirm-move"]
        XCTAssertTrue(confirm.wait(for: \.isEnabled, toEqual: true, timeout: 5))
        tap("yashi-more", in: app)
        tap("free-reset", in: app)
        XCTAssertTrue(confirm.isEnabled)
        XCTAssertFalse(app.buttons["review-board"].isEnabled)
        confirm.tap()
        XCTAssertTrue(app.buttons["review-board"].wait(for: \.isEnabled, toEqual: true, timeout: 6))
        XCTAssertTrue(app.buttons["xq-point-5-4"].wait(for: \.isEnabled, toEqual: true, timeout: 12))
        tap("match-leave", in: app)
        XCTAssertTrue(app.buttons["board-practice"].waitForExistence(timeout: 8))
        XCTAssertFalse(soldier.exists)
    }

    func testRevealingAfterTurningArmyBoard() {
        let app = launch("junqi", window: false)
        let tile = app.buttons["jq-point-30"]
        XCTAssertTrue(tile.waitForExistence(timeout: 15))
        tap("yashi-more", in: app)
        tap("flip-board", in: app)
        tap("strip-info", in: app)
        let history = app.buttons["review-board"]
        let original = tile.value as? String
        XCTAssertTrue(original?.contains("暗子") == true)
        XCTAssertFalse(history.isEnabled)
        tile.tap()
        XCTAssertFalse(history.isEnabled)
        XCTAssertEqual(tile.value as? String, original)
        let neighbor = app.buttons["jq-point-31"]
        let adjacentValue = neighbor.value as? String
        XCTAssertTrue(adjacentValue?.contains("暗子") == true)
        tile.press(forDuration: 0.5, thenDragTo: neighbor, withVelocity: .slow, thenHoldForDuration: 0.3)
        XCTAssertFalse(history.isEnabled)
        XCTAssertEqual(tile.value as? String, original)
        tile.press(forDuration: 0.7)
        XCTAssertTrue(history.wait(for: \.isEnabled, toEqual: true, timeout: 6))
        // The last-move suffix alone changes the value. Check the rank visibility too.
        XCTAssertTrue((tile.value as? String)?.contains("暗子") == false)
        XCTAssertEqual(neighbor.value as? String, adjacentValue)
    }

    func testGoResumesWithTheSameStonesAndScoringControls() {
        let app = launch("dense", canDismiss: true, window: false)
        let stone = app.buttons["go-point-1-17"]
        tap("go-point-1-17", in: app)
        XCTAssertTrue(stone.wait(for: \.isEnabled, toEqual: false, timeout: 5))
        tap("go-pass", in: app)
        tap("go-pass", in: app)
        XCTAssertTrue(app.buttons["go-accept"].waitForExistence(timeout: 5))
        tap("free-test-dismiss", in: app)
        checkResume(app)
        tap("free-retry", in: app)
        XCTAssertTrue(app.buttons["go-accept"].waitForExistence(timeout: 8))
        tap("go-point-1-17", in: app)
        XCTAssertTrue(stone.wait(for: \.isSelected, toEqual: true, timeout: 5))
        XCTAssertFalse(app.buttons["go-point-1-16"].isEnabled)
        tap("go-resume", in: app)
        XCTAssertTrue(app.buttons["go-pass"].waitForExistence(timeout: 5))
        XCTAssertFalse(stone.isEnabled)
    }

    func testLargeTextKeepsGoSpatialFromHome() {
        let app = launch("home", compact: true, largestText: true, window: false)
        tap("board-practice", in: app)
        tap("9×9", in: app)
        tap("setup-start", in: app)
        let inspect = app.buttons["yashi-more"]
        XCTAssertTrue(inspect.waitForExistence(timeout: 12))
        tap("strip-info", in: app)
        let leave = app.buttons["match-leave"], review = app.buttons["review-board"]
        for button in [leave, review] {
            XCTAssertTrue(button.waitForExistence(timeout: 5))
            XCTAssertGreaterThan(button.frame.width, 0)
            XCTAssertGreaterThan(button.frame.height, 0)
        }
        XCTAssertFalse(leave.frame.intersects(review.frame))
        XCTAssertFalse(app.buttons["yashi-inspect"].exists)
        tap("yashi-more", in: app)
        tap("free-reset", in: app)
        tap("go-point-4-4", in: app)
        XCTAssertTrue(review.wait(for: \.isEnabled, toEqual: true, timeout: 8))
        XCTAssertTrue(inspect.isHittable)
    }

    func testNineteenLinePlacementAndZoom() {
        let app = launch("dense", window: false)
        for (row, column, sector) in [(0,0,-1), (9,9,-1), (18,18,-1), (1,18,2), (15,4,6), (7,8,4)] {
            let point = app.buttons["go-point-\(row)-\(column)"]
            XCTAssertTrue(point.waitForExistence(timeout: 15))
            XCTAssertTrue(point.isEnabled)
            // An edge-on SwiftUI transform can leave even visible targets with empty AX frames.
            XCTAssertGreaterThan(point.frame.height, 0)
            XCTAssertTrue(point.frame.midY.isFinite)
            if sector >= 0 {
                tap("yashi-focus", in: app)
                tap("sector-\(sector)", in: app)
                tap("precision-\(row)-\(column)", in: app)
            } else {
                XCTAssertTrue(point.wait(for: \.isHittable, toEqual: true, timeout: 8))
                point.tap()
            }
            XCTAssertTrue(point.waitForExistence(timeout: 5))
            XCTAssertTrue(point.wait(for: \.isEnabled, toEqual: false, timeout: 3), "\(row),\(column)")
        }
        tap("go-pass", in: app)
        tap("go-pass", in: app)
        for marked in [false, true] {
            tap("yashi-focus", in: app)
            tap("sector-0", in: app)
            let stone = app.buttons["precision-0-0"]
            XCTAssertTrue(stone.waitForExistence(timeout: 5))
            XCTAssertTrue(stone.isEnabled)
            if marked {
                XCTAssertTrue(stone.wait(for: \.isSelected, toEqual: true, timeout: 3))
            } else {
                XCTAssertFalse(stone.isSelected)
            }
            XCTAssertFalse(app.buttons["precision-1-1"].isEnabled)
            stone.tap()
            let point = app.buttons["go-point-0-0"]
            XCTAssertTrue(point.waitForExistence(timeout: 5))
            XCTAssertEqual(point.isSelected, !marked)
        }
        tap("go-accept", in: app)
        XCTAssertFalse(app.staticTexts["go-outcome"].exists)
        tap("go-accept", in: app)
        XCTAssertTrue(app.staticTexts["go-outcome"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["yashi-more"].isHittable)
        tap("go-rematch", in: app)
        XCTAssertTrue(app.buttons["go-pass"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["yashi-more"].isHittable)
    }

    // A spectator's entire play surface ignores hits. visionOS may omit every
    // disabled intersection from XCUI. Check all targets it does publish, and
    // separately require the live free-board controls and replay transitions.
    private func hasPlayablePoint(_ prefix: String, in app: XCUIApplication) -> Bool {
        let actionable = NSPredicate(format: "identifier BEGINSWITH %@ AND enabled == YES", prefix)
        return app.buttons.matching(actionable).firstMatch.exists
    }

    func testWatchingGoOnFreeBoardStaysReadOnlyWhileScrubbing() {
        let app = launch("watch", window: false)
        tap("strip-info", in: app)
        XCTAssertTrue(app.staticTexts["30 / 30"].waitForExistence(timeout: 25))
        XCTAssertFalse(hasPlayablePoint("go-point-", in: app))
        tap("watch-mark-0", in: app)
        XCTAssertTrue(app.staticTexts["0 / 30"].waitForExistence(timeout: 5))
        XCTAssertFalse(hasPlayablePoint("go-point-", in: app))
        tap("watch-mark-2", in: app)
        XCTAssertTrue(app.staticTexts["15 / 30"].waitForExistence(timeout: 5))
        tap("yashi-more", in: app)
        XCTAssertTrue(app.descendants(matching: .any)["free-alignment"].exists)
        XCTAssertTrue(app.buttons["free-vertical"].wait(for: \.isEnabled, toEqual: true, timeout: 5))
        tap("free-vertical", in: app)
        XCTAssertFalse(hasPlayablePoint("go-point-", in: app))
        tap("yashi-more", in: app)
        tap("free-horizontal", in: app)
        XCTAssertFalse(hasPlayablePoint("go-point-", in: app))
        XCTAssertTrue(app.staticTexts["15 / 30"].exists)
        tap("watch-live", in: app)
        XCTAssertTrue(app.staticTexts["30 / 30"].waitForExistence(timeout: 5))
        XCTAssertFalse(hasPlayablePoint("go-point-", in: app))
    }

    func testSpectatorResumesAtSameReplayCursor() {
        let app = launch("watch", canDismiss: true, window: false)
        tap("strip-info", in: app)
        tap("watch-mark-2", in: app)
        XCTAssertTrue(app.staticTexts["15 / 30"].waitForExistence(timeout: 6))
        tap("free-test-dismiss", in: app)
        checkResume(app, watching: true)
        XCTAssertTrue(app.staticTexts["15 / 30"].exists)
        tap("free-retry", in: app)
        XCTAssertTrue(app.buttons["watch-live"].waitForExistence(timeout: 12))
        XCTAssertTrue(app.staticTexts["15 / 30"].exists)
        XCTAssertFalse(hasPlayablePoint("go-point-", in: app))
        tap("watch-live", in: app)
        XCTAssertTrue(app.staticTexts["30 / 30"].waitForExistence(timeout: 6))
        XCTAssertFalse(hasPlayablePoint("go-point-", in: app))
    }

    func testObliqueBoardPreviewsAndMarbleSelection() {
        let go = launch("goTilt", confirm: true, window: false)
        let center = go.buttons["go-point-6-6"]
        XCTAssertTrue(center.waitForExistence(timeout: 12))
        let frame = center.frame
        tap("go-point-6-6", in: go)
        XCTAssertTrue(go.buttons["confirm-move"].wait(for: \.isEnabled, toEqual: true, timeout: 5))
        XCTAssertTrue(center.isSelected)
        XCTAssertFalse(go.buttons["go-point-5-6"].isSelected)
        XCTAssertEqual(center.frame.midY, frame.midY, accuracy: 1)
        XCTAssertTrue(center.isEnabled)
        go.terminate()

        let five = launch("gomokuTilt", confirm: true, window: false)
        tap("point-5-5", in: five)
        XCTAssertTrue(five.buttons["confirm-move"].wait(for: \.isEnabled, toEqual: true, timeout: 5))
        XCTAssertTrue(five.buttons["point-5-5"].isEnabled)
        five.terminate()

        let star = launch("starTilt", window: false)
        tap("star-point--4-6", in: star)
        XCTAssertTrue(star.buttons["star-point--4-4"].waitForExistence(timeout: 5))
        XCTAssertTrue(star.buttons["star-point--4-6"].isSelected)
        tap("star-point--4-4", in: star)
        tap("strip-info", in: star)
        XCTAssertTrue(star.buttons["review-board"].wait(for: \.isEnabled, toEqual: true, timeout: 6))
    }

    func testPopulatedGoAndConfirmation() {
        let app = launch("go", window: false)
        let point = app.buttons["go-point-6-6"]
        XCTAssertTrue(point.waitForExistence(timeout: 18))
        XCTAssertTrue(point.isEnabled)
        XCTAssertTrue(hasPlayablePoint("go-point-", in: app))
        tap("strip-info", in: app)
        tap("move-mode", in: app)
        tap("move-mode-confirm", in: app)
        let center = point.frame
        point.tap()
        let confirm = app.buttons["confirm-move"]
        XCTAssertTrue(confirm.wait(for: \.isEnabled, toEqual: true, timeout: 5))
        XCTAssertTrue(point.isEnabled)
        XCTAssertEqual(point.frame.midX, center.midX, accuracy: 1.0)
        XCTAssertEqual(point.frame.midY, center.midY, accuracy: 1.0)
        tap("yashi-more", in: app)
        tap("free-reset", in: app)
        XCTAssertTrue(confirm.wait(for: \.isEnabled, toEqual: true, timeout: 5))
        XCTAssertTrue(point.isEnabled)
        confirm.tap()
        XCTAssertTrue(point.wait(for: \.isEnabled, toEqual: false, timeout: 5))
        tap("go-pass", in: app)
        tap("go-pass", in: app)
        XCTAssertTrue(app.buttons["go-accept"].waitForExistence(timeout: 8))
        tap("go-resume", in: app)
        XCTAssertTrue(point.waitForExistence(timeout: 8))
        XCTAssertFalse(point.isEnabled)
    }

    func testHomeEditorsReturnToShelf() {
        let app = launch()
        tap("game-language", in: app)
        tap("language-close", in: app)
        tap("board-nickname", in: app)
        XCTAssertTrue(app.textFields["board-nickname-input"].waitForExistence(timeout: 5))
        tap("board-nickname-cancel", in: app)
        XCTAssertTrue(app.buttons["choose-go"].waitForExistence(timeout: 5))
    }

    func testGuestRoomBrowser() {
        checkBrowser(in: launch())
    }

    func testRoomRecoveryAndGuestBrowser() {
        let app = launch()
        checkHostRecovery(in: app)
        checkBrowser(in: app)
    }

    private func checkBrowser(in app: XCUIApplication) {
        tap("board-join", in: app)
        XCTAssertTrue(app.textFields["nearby-code"].waitForExistence(timeout: 10))
        XCTAssertFalse(app.buttons["nearby-scan"].exists)
        tap("nearby-leave", in: app)
        tap("choose-chess", in: app)
        tap("choose-chess", in: app)
        checkPracticePanel(in: app)
        tap("setup-join", in: app)
        XCTAssertTrue(app.textFields["nearby-code"].waitForExistence(timeout: 10))
        tap("nearby-leave", in: app)
        XCTAssertTrue(app.buttons["setup-join"].waitForExistence(timeout: 10))
    }

    func testHostReplacesSecondPlayerBeforeStarting() {
        let app = startNearbyFreeBoard()
        let center = app.buttons["go-point-6-6"]
        XCTAssertTrue(center.waitForExistence(timeout: 12))
        XCTAssertTrue(center.isEnabled)
        tap("strip-info", in: app)
        // Each accessible participant label combines stone color and name.
        let details = app.descendants(matching: .any)["free-strip"].firstMatch
        func player(_ name: String) -> XCUIElement {
            details.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS %@", name)).firstMatch
        }
        XCTAssertTrue(player("小静").waitForExistence(timeout: 5))
        XCTAssertFalse(player("云舟").exists)
        tap("strip-info", in: app)
        center.tap()
        XCTAssertTrue(center.wait(for: \.isEnabled, toEqual: false, timeout: 5))
    }

    func testHostChangeSaveResumeAndEnd() {
        checkHostRecovery(in: launch())
    }

    private func checkHostRecovery(in app: XCUIApplication) {
        tap("board-create", in: app)
        tap("room-change-game", in: app)
        checkGameChoices(in: app)
        tap("choose-xiangqi", in: app)
        tap("lobby-apply", in: app)
        tap("room-suspend", in: app)
        tap("confirm-suspend-room", in: app)
        XCTAssertTrue(app.buttons["home-resume-room"].waitForExistence(timeout: 10))
        XCTAssertTrue(app.buttons["home-resume-room"].label.contains("中国象棋"))
        tap("home-resume-room", in: app)
        tap("nearby-leave", in: app)
        tap("confirm-end-room", in: app)
        XCTAssertTrue(app.buttons["board-create"].waitForExistence(timeout: 10))
        XCTAssertFalse(app.buttons["home-resume-room"].exists)
    }
}
