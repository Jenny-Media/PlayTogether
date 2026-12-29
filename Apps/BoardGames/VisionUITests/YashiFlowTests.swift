import XCTest

@MainActor final class YashiFlowTests: XCTestCase {
    override func setUpWithError() throws {
        try super.setUpWithError()
        #if !DEBUG || !targetEnvironment(simulator)
        throw XCTSkip("Requires isolated Debug simulator fixtures.")
        #endif
    }

    private func launch(_ scene: String? = nil, compact: Bool = false, largestText: Bool = false,
                        window: Bool = false, confirm: Bool = false, savedXiangqi: Bool = false) -> XCUIApplication {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["-AppleLanguages", "(zh-Hans)", "-AppleLocale", "zh_CN",
                               "--isolated-practice", "--ui-test-host"]
        app.launchEnvironment["BOARD_HOST_TEST"] = UUID().uuidString
        if savedXiangqi {
            app.launchArguments.append("--sample-save")
            app.launchEnvironment["YASHI_CASE"] = "xiangqi"
        }
        if confirm {
            let key = UUID().uuidString
            app.launchEnvironment["BOARD_MODE_TEST"] = key
            app.launchArguments += ["-board.moveMode.test." + key, "confirm"]
        }
        if let scene { app.launchEnvironment["YASHI_SCENE"] = scene }
        if window { app.launchArguments.append("--window-board") }
        if compact { app.launchArguments.append("--compact") }
        if largestText { app.launchArguments.append("--largest-text") }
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

    func testMarkingADeadGoStoneLeavesItsNeighborAlone() {
        let app = launch("goScoringTilt")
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
            let app = launch("home", compact: compact, largestText: true, savedXiangqi: true)
            tap("board-practice", in: app)
            tap("xiangqi-difficulty", in: app)
            let last = app.buttons["difficulty-ultimate"]
            XCTAssertTrue(last.waitForExistence(timeout: 5))
            for id in ["easy", "medium", "hard", "expert", "ultimate"] {
                XCTAssertTrue(app.buttons["difficulty-" + id].isHittable, id)
            }
            // Hittability alone previously passed even with the rail drawn on top.
            for id in ["choose-xiangqi", "setup-start"] {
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
        let app = launch()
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

    func testWindowXiangqiCanAdjustAndReset() {
        let app = launch("xiangqi", window: true)
        tap("yashi-inspect", in: app)
        tap("yashi-rotate", in: app)
        tap("yashi-reset", in: app)
        tap("yashi-inspect", in: app)
        tap("xq-point-6-4", in: app)
        XCTAssertTrue(app.buttons["xq-point-5-4"].isEnabled)
    }

    func testWindowFallbackHomeGameAndFirstMove() {
        let app = launch(window: true)
        tap("choose-gomoku", in: app)
        tap("board-practice", in: app)
        tap("setup-start", in: app)
        for id in ["point-7-7", "point-3-4", "point-12-10"] {
            let point = app.buttons[id]
            XCTAssertTrue(point.waitForExistence(timeout: 10))
            XCTAssertTrue(point.wait(for: \.isEnabled, toEqual: true, timeout: 5))
            point.tap()
            XCTAssertTrue(point.wait(for: \.isEnabled, toEqual: false, timeout: 3), id)
        }
        XCTAssertTrue(app.buttons["review-board"].isEnabled)
        tap("yashi-inspect", in: app)
        tap("yashi-reset", in: app)
        tap("yashi-size", in: app)
        tap("yashi-angle", in: app)
        XCTAssertEqual(app.buttons["yashi-angle"].value as? String, "32°")
        tap("yashi-rotate", in: app)
        XCTAssertFalse(app.buttons["point-5-5"].isEnabled)
        tap("yashi-reset", in: app)
        tap("yashi-inspect", in: app)
        tap("point-5-5", in: app)
        XCTAssertTrue(app.buttons["point-5-5"].wait(for: \.isEnabled, toEqual: false, timeout: 3))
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
        let app = launch("chess")
        standUpright(app, point: "chess-point-6-4")
        let pawn = app.buttons["chess-point-6-4"]
        tap("chess-point-6-4", in: app)
        let landing = app.buttons["chess-point-4-4"]
        XCTAssertTrue(landing.wait(for: \.isEnabled, toEqual: true, timeout: 5))
        pawn.press(forDuration: 0.4, thenDragTo: landing, withVelocity: .slow, thenHoldForDuration: 0.3)
        XCTAssertTrue(app.buttons["review-board"].wait(for: \.isEnabled, toEqual: true, timeout: 5))
        XCTAssertTrue((landing.value as? String)?.contains("白方兵") == true)
    }

    func testFreeStarDragAfterStandingUpright() {
        // Use an upright board for diagonal XCUI drags. With a flat attachment
        // visionOS 27.0 automation sends +144 for a -144 vertical delta.
        // Cover level-board taps in the six-game test and drag on device.
        let app = launch("star")
        standUpright(app, point: "star-point--4-6")
        tap("star-point--4-6", in: app)
        let destination = app.buttons["star-point--4-4"]
        XCTAssertTrue(destination.waitForExistence(timeout: 6))
        app.buttons["star-point--4-6"].press(forDuration: 0.4, thenDragTo: destination,
                                           withVelocity: .slow, thenHoldForDuration: 0.3)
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
        let app = launch()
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
        let app = launch("chess")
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
        let chess = launch("chess")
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
        XCTAssertFalse(chess.buttons["review-board"].isEnabled)
        chess.terminate()

        let xiangqi = launch("xiangqi")
        tap("xq-point-7-1", in: xiangqi)
        // A cannon can land before the screen or capture the horse beyond it.
        XCTAssertTrue(xiangqi.buttons["xq-point-3-1"].isEnabled)
        XCTAssertFalse(xiangqi.buttons["xq-point-2-1"].isEnabled)
        XCTAssertTrue(xiangqi.buttons["xq-point-0-1"].isEnabled)
        XCTAssertFalse(xiangqi.buttons["review-board"].isEnabled)
        tap("xq-point-7-1", in: xiangqi)
        XCTAssertFalse(xiangqi.buttons["xq-point-0-1"].isEnabled)
    }

    func testFreeXiangqiControlsAndMove() {
        let app = launch("xiangqi", largestText: true)
        let soldier = app.buttons["xq-point-6-4"]
        XCTAssertTrue(soldier.waitForExistence(timeout: 18))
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
        XCTAssertTrue(app.buttons["review-board"].wait(for: \.isEnabled, toEqual: true, timeout: 6))
        tap("yashi-more", in: app)
        tap("free-lock", in: app)
        tap("yashi-more", in: app)
        XCTAssertEqual(app.buttons["free-lock"].label, "锁定棋盘")
        tap("free-reset", in: app)
    }

    func testFreeXiangqiElephantCanLandOnRightEdge() {
        let app = launch("xiangqi")
        let right = app.buttons["xq-point-7-8"]
        tap("xq-point-9-6", in: app)
        XCTAssertTrue(right.wait(for: \.isEnabled, toEqual: true, timeout: 5))
        XCTAssertTrue(app.buttons["xq-point-7-4"].isEnabled)
        // The adjacent file contains a selectable red cannon.
        assertUnavailable(app.buttons["xq-point-7-6"])
        right.tap()
        XCTAssertTrue(app.buttons["review-board"].wait(for: \.isEnabled, toEqual: true, timeout: 6))
        XCTAssertTrue((right.value as? String)?.contains("红相") == true)
    }

    func testFreeXiangqiHorizontalDrag() {
        let app = launch("xiangqi")
        let cannon = app.buttons["xq-point-7-1"]
        let target = app.buttons["xq-point-7-6"]
        XCTAssertTrue(cannon.wait(for: \.isHittable, toEqual: true, timeout: 15))
        cannon.tap()
        XCTAssertTrue(target.wait(for: \.isEnabled, toEqual: true, timeout: 5))
        cannon.press(forDuration: 0.45, thenDragTo: target, withVelocity: .slow, thenHoldForDuration: 0.35)
        XCTAssertTrue(app.buttons["review-board"].wait(for: \.isEnabled, toEqual: true, timeout: 5))
        XCTAssertTrue((target.value as? String)?.contains("红炮") == true)
    }

    func testFreeXiangqiCannonCaptureAcrossRiver() {
        // XCUIAutomation on visionOS 27.0 reported +715 for a -715 row drag
        // on this attachment. Check row captures by tap, file drags above,
        // and verify the long depth gesture on a physical headset.
        let app = launch("xiangqi")
        let cannon = app.buttons["xq-point-7-1"]
        let horse = app.buttons["xq-point-0-1"]
        XCTAssertTrue(cannon.wait(for: \.isHittable, toEqual: true, timeout: 15))
        cannon.tap()
        XCTAssertTrue(horse.wait(for: \.isEnabled, toEqual: true, timeout: 5))
        horse.tap()
        XCTAssertTrue(app.buttons["review-board"].wait(for: \.isEnabled, toEqual: true, timeout: 6))
        XCTAssertTrue((horse.value as? String)?.contains("红炮") == true)
    }

    func testFreeXiangqiSpectatorScrubsWithoutPlaying() {
        let app = launch("watchXiangqi")
        let point = app.buttons["xq-point-5-4"]
        XCTAssertTrue(app.staticTexts["2 / 2"].waitForExistence(timeout: 25))
        XCTAssertFalse(hasPlayablePoint("xq-point-", in: app))
        XCTAssertFalse(app.buttons["watch-adjust"].exists)
        tap("watch-previous", in: app)
        XCTAssertTrue(app.staticTexts["1 / 2"].waitForExistence(timeout: 5))
        tap("yashi-more", in: app)
        XCTAssertTrue(app.buttons["free-vertical"].wait(for: \.isEnabled, toEqual: true, timeout: 5))
        tap("free-reset", in: app)
        XCTAssertFalse(hasPlayablePoint("xq-point-", in: app))
        tap("watch-live", in: app)
        XCTAssertTrue(app.staticTexts["2 / 2"].waitForExistence(timeout: 5))
        XCTAssertFalse(hasPlayablePoint("xq-point-", in: app))
        tap("watch-back", in: app)
        XCTAssertTrue(app.buttons["board-practice"].waitForExistence(timeout: 8))
        XCTAssertFalse(point.exists)
    }

    func testFreeXiangqiPracticeFromHome() {
        let app = launch()
        tap("choose-xiangqi", in: app)
        tap("board-practice", in: app)
        tap("setup-start", in: app)
        let soldier = app.buttons["xq-point-6-4"]
        XCTAssertTrue(soldier.waitForExistence(timeout: 15))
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
        let app = launch("junqi")
        let tile = app.buttons["jq-point-30"]
        XCTAssertTrue(tile.waitForExistence(timeout: 15))
        tap("yashi-more", in: app)
        tap("flip-board", in: app)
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

    func testWindowFallbackAdjustedGoBoardKeepsItsPositionAndTargets() {
        let app = launch("dense", window: true)
        let a = app.buttons["go-point-1-17"]
        let neighbour = app.buttons["go-point-1-16"]
        let corner = app.buttons["go-point-0-0"]
        let opposite = app.buttons["go-point-0-18"]
        XCTAssertTrue(a.waitForExistence(timeout: 10))
        let start = a.frame
        tap("yashi-inspect", in: app)
        XCTAssertFalse(a.isEnabled)
        tap("yashi-size", in: app)
        tap("yashi-angle", in: app)
        tap("yashi-rotate", in: app)
        tap("yashi-inspect", in: app)
        XCTAssertTrue(a.wait(for: \.isEnabled, toEqual: true, timeout: 5))
        let adjusted = a.frame
        XCTAssertNotEqual(start, adjusted)
        XCTAssertGreaterThan(abs(corner.frame.midY - opposite.frame.midY), abs(corner.frame.midX - opposite.frame.midX))
        XCTAssertTrue(a.isHittable)
        a.tap()
        XCTAssertTrue(a.wait(for: \.isEnabled, toEqual: false, timeout: 5))
        XCTAssertTrue(neighbour.isEnabled)
        tap("yashi-focus", in: app)
        tap("sector-2", in: app)
        tap("precision-1-18", in: app)
        XCTAssertTrue(app.buttons["go-point-1-18"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.buttons["go-point-1-18"].isEnabled)
        XCTAssertTrue(neighbour.isEnabled)
        tap("go-pass", in: app)
        tap("go-pass", in: app)
        XCTAssertTrue(app.buttons["go-accept"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["yashi-inspect"].exists)
        XCTAssertEqual(a.frame.midX, adjusted.midX, accuracy: 2)
        XCTAssertEqual(a.frame.midY, adjusted.midY, accuracy: 2)
        let adjacent = app.buttons["go-point-1-18"]
        for stone in [a, adjacent] {
            XCTAssertTrue(stone.isEnabled)
            stone.tap()
            XCTAssertTrue(stone.wait(for: \.isSelected, toEqual: true, timeout: 3))
            XCTAssertFalse(neighbour.isEnabled)
            stone.tap()
            XCTAssertTrue(stone.wait(for: \.isSelected, toEqual: false, timeout: 3))
        }
        tap("go-resume", in: app)
        XCTAssertTrue(app.buttons["go-pass"].waitForExistence(timeout: 5))
        XCTAssertEqual(a.frame.midX, adjusted.midX, accuracy: 2)
        XCTAssertEqual(a.frame.midY, adjusted.midY, accuracy: 2)
        XCTAssertFalse(a.isEnabled)
        XCTAssertTrue(neighbour.isEnabled)
    }

    func testWindowFallbackSlidersAndAdjustedGoDrag() {
        let app = launch("dense", window: true)
        let origin = app.buttons["go-point-17-17"]
        let target = app.buttons["go-point-8-8"]
        XCTAssertTrue(origin.waitForExistence(timeout: 15))
        tap("move-mode", in: app)
        XCTAssertTrue(app.buttons["move-mode-confirm"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.descendants(matching: .any)["board-loupe"].exists)
        tap("move-mode-confirm", in: app)
        tap("yashi-inspect", in: app)
        tap("yashi-angle", in: app)
        tap("yashi-rotate", in: app)
        tap("yashi-inspect", in: app)
        XCTAssertTrue(target.wait(for: \.isEnabled, toEqual: true, timeout: 5))
        origin.press(forDuration: 0.45, thenDragTo: target, withVelocity: .slow, thenHoldForDuration: 0.4)
        XCTAssertTrue(target.wait(for: \.isSelected, toEqual: true, timeout: 5))
        XCTAssertFalse(origin.isSelected)
        tap("confirm-move", in: app)
        XCTAssertTrue(target.wait(for: \.isEnabled, toEqual: false, timeout: 4))
        XCTAssertTrue(origin.isEnabled)
        XCTAssertTrue(app.buttons["go-point-8-9"].isEnabled)
        tap("yashi-inspect", in: app)
        // visionOS does not export scrubber endpoints. Drive the three
        // controls by dragging toward their adjacent buttons.
        for (id, button) in [("yashi-zoom", "yashi-size"), ("yashi-tilt", "yashi-rotate"),
                             ("yashi-bearing", "yashi-reset")] {
            let slider = app.sliders[id]
            XCTAssertTrue(slider.waitForExistence(timeout: 5))
            let value = slider.value as? String
            slider.press(forDuration: 0.45, thenDragTo: app.buttons[button], withVelocity: .slow, thenHoldForDuration: 0.4)
            XCTAssertNotEqual(slider.value as? String, value, id)
        }
        tap("yashi-inspect", in: app)
        let edge = app.buttons["go-point-17-1"]
        let far = app.buttons["go-point-3-15"]
        edge.press(forDuration: 0.45, thenDragTo: far, withVelocity: .slow, thenHoldForDuration: 0.4)
        XCTAssertTrue(far.wait(for: \.isSelected, toEqual: true, timeout: 4))
        tap("confirm-move", in: app)
        XCTAssertTrue(far.wait(for: \.isEnabled, toEqual: false, timeout: 4))
        XCTAssertTrue(edge.isEnabled)
        tap("yashi-inspect", in: app)
        tap("yashi-reset", in: app)
        tap("yashi-inspect", in: app)
        for (from, to) in [("3-3","14-14"), ("15-2","2-13"), ("10-2","10-16")] {
            let start = app.buttons["go-point-" + from], end = app.buttons["go-point-" + to]
            start.press(forDuration: 0.45, thenDragTo: end, withVelocity: .slow, thenHoldForDuration: 0.4)
            XCTAssertTrue(end.wait(for: \.isSelected, toEqual: true, timeout: 4), to)
            XCTAssertFalse(start.isSelected)
            tap("confirm-move", in: app)
            XCTAssertTrue(end.wait(for: \.isEnabled, toEqual: false, timeout: 4))
        }
    }

    func testLargeTextKeepsGoSpatialFromHome() {
        let app = launch("home", compact: true, largestText: true)
        tap("board-practice", in: app)
        tap("9×9", in: app)
        tap("setup-start", in: app)
        let inspect = app.buttons["yashi-more"]
        XCTAssertTrue(inspect.waitForExistence(timeout: 12))
        let leave = app.buttons["match-leave"], review = app.buttons["review-board"]
        for button in [leave, review] {
            XCTAssertEqual(button.frame.width, button.frame.height, accuracy: 1)
            XCTAssertGreaterThanOrEqual(button.frame.width, 60)
        }
        XCTAssertFalse(app.buttons["yashi-inspect"].exists)
        tap("yashi-more", in: app)
        tap("free-reset", in: app)
        tap("go-point-4-4", in: app)
        XCTAssertTrue(review.wait(for: \.isEnabled, toEqual: true, timeout: 8))
        XCTAssertTrue(inspect.isHittable)
    }

    func testNineteenLinePlacementAndZoom() {
        let app = launch("dense")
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
        let app = launch("watch")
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

    func testWindowFallbackSpectatorScrubsAndReturnsToLive() {
        let app = launch("watch", window: true)
        XCTAssertTrue(app.staticTexts["30 / 30"].waitForExistence(timeout: 25))
        tap("watch-previous", in: app)
        XCTAssertTrue(app.staticTexts["29 / 30"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.buttons["go-point-6-6"].isEnabled)
        XCTAssertTrue(app.staticTexts["29 / 30"].waitForExistence(timeout: 5))
        tap("watch-mark-0", in: app)
        XCTAssertTrue(app.staticTexts["0 / 30"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.buttons["watch-previous"].isEnabled)
        tap("watch-mark-2", in: app)
        XCTAssertTrue(app.staticTexts["15 / 30"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["watch-live"].isEnabled)
        XCTAssertTrue(app.buttons["watch-next"].isEnabled)
        let corner = app.buttons["go-point-1-11"]
        let before = corner.frame
        tap("watch-adjust", in: app)
        tap("yashi-reset", in: app)
        tap("yashi-angle", in: app)
        tap("yashi-rotate", in: app)
        tap("watch-done", in: app)
        XCTAssertTrue(app.staticTexts["15 / 30"].waitForExistence(timeout: 5))
        let adjusted = corner.frame
        XCTAssertNotEqual(before, adjusted)
        XCTAssertFalse(corner.isEnabled)
        tap("watch-live", in: app)
        XCTAssertTrue(app.staticTexts["30 / 30"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.buttons["watch-next"].isEnabled)
        XCTAssertEqual(corner.frame.midX, adjusted.midX, accuracy: 2)
        XCTAssertEqual(corner.frame.midY, adjusted.midY, accuracy: 2)
        XCTAssertFalse(corner.isEnabled)
        tap("watch-roster", in: app)
        tap("watch-dismiss", in: app)
        XCTAssertTrue(app.buttons["watch-roster"].waitForExistence(timeout: 5))
    }

    func testObliqueBoardPreviewsAndMarbleSelection() {
        let go = launch("goTilt", confirm: true)
        let center = go.buttons["go-point-6-6"]
        XCTAssertTrue(center.waitForExistence(timeout: 12))
        let frame = center.frame
        tap("go-point-6-6", in: go)
        XCTAssertTrue(go.buttons["confirm-move"].wait(for: \.isEnabled, toEqual: true, timeout: 5))
        XCTAssertTrue(center.isSelected)
        XCTAssertFalse(go.buttons["go-point-5-6"].isSelected)
        XCTAssertEqual(center.frame.midY, frame.midY, accuracy: 1)
        // The oblique capture fixture places the controls behind the board.
        // Exercise committing through the window in testPopulatedGoAndConfirmation.
        XCTAssertTrue(center.isEnabled)
        go.terminate()

        let five = launch("gomokuTilt", confirm: true)
        tap("point-5-5", in: five)
        XCTAssertTrue(five.buttons["confirm-move"].wait(for: \.isEnabled, toEqual: true, timeout: 5))
        XCTAssertTrue(five.buttons["point-5-5"].isEnabled)
        five.terminate()

        let star = launch("starTilt")
        tap("star-point--4-6", in: star)
        XCTAssertTrue(star.buttons["star-point--4-4"].waitForExistence(timeout: 5))
        XCTAssertTrue(star.buttons["star-point--4-6"].isSelected)
        tap("star-point--4-4", in: star)
        XCTAssertTrue(star.buttons["review-board"].wait(for: \.isEnabled, toEqual: true, timeout: 6))
    }

    func testPopulatedGoAndConfirmation() {
        let app = launch("go")
        let point = app.buttons["go-point-6-6"]
        XCTAssertTrue(point.waitForExistence(timeout: 18))
        XCTAssertTrue(point.isEnabled)
        XCTAssertTrue(hasPlayablePoint("go-point-", in: app))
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
        let app = launch("lineup")
        tap("room-players", in: app)
        tap("lineup-member-1", in: app)
        tap("lineup-member-2", in: app)
        tap("lineup-start", in: app)
        let center = app.buttons["go-point-6-6"]
        XCTAssertTrue(center.waitForExistence(timeout: 12))
        XCTAssertTrue(center.isEnabled)
        XCTAssertTrue(app.staticTexts["小静"].exists)
        XCTAssertFalse(app.staticTexts["云舟"].exists)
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
