import XCTest

@MainActor final class YashiFlowTests: XCTestCase {
    override func setUpWithError() throws {
        try super.setUpWithError()
        #if !DEBUG || !targetEnvironment(simulator)
        throw XCTSkip("Requires isolated Debug simulator fixtures.")
        #endif
    }

    private func launch(_ scene: String? = nil) -> XCUIApplication {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["-AppleLanguages", "(zh-Hans)", "-AppleLocale", "zh_CN",
                               "--isolated-practice", "--ui-test-host"]
        app.launchEnvironment["BOARD_HOST_TEST"] = UUID().uuidString
        if let scene { app.launchEnvironment["YASHI_SCENE"] = scene }
        app.launch()
        return app
    }

    private func tap(_ id: String, in app: XCUIApplication) {
        let button = app.buttons.matching(identifier: id).firstMatch
        XCTAssertTrue(button.waitForExistence(timeout: 15), id)
        button.tap()
    }

    func testHomeGameAndFirstMove() {
        let app = launch()
        tap("choose-gomoku", in: app)
        tap("mode-local", in: app)
        tap("setup-start", in: app)
        for id in ["point-7-7", "point-3-4", "point-12-10"] {
            let point = app.buttons[id]
            XCTAssertTrue(point.waitForExistence(timeout: 10))
            point.tap()
            XCTAssertTrue(point.wait(for: \.isEnabled, toEqual: false, timeout: 3), id)
        }
        XCTAssertTrue(app.buttons["review-board"].isEnabled)
        tap("yashi-inspect", in: app)
        tap("yashi-reset", in: app)
        tap("yashi-size", in: app)
        tap("yashi-angle", in: app)
        XCTAssertEqual(app.buttons["yashi-angle"].value as? String, "42°")
        tap("yashi-rotate", in: app)
        XCTAssertFalse(app.buttons["point-5-5"].isEnabled)
        tap("yashi-reset", in: app)
        tap("yashi-inspect", in: app)
        tap("point-5-5", in: app)
        XCTAssertTrue(app.buttons["point-5-5"].wait(for: \.isEnabled, toEqual: false, timeout: 3))
    }

    func testAllOtherSpatialBoardsAndImmersion() {
        let app = launch()
        tap("yashi-environment", in: app)
        let environment = app.buttons["yashi-environment"]
        XCTAssertTrue(environment.wait(for: \.label, toEqual: "退出雅室", timeout: 10))
        for (title, point) in [("chess", "chess-point-7-0"), ("xiangqi", "xq-point-9-0"),
                               ("junqi", "jq-point-30"), ("star", "star-point--4-6"),
                               ("go", "go-point-0-0")] {
            tap("choose-" + title, in: app)
            tap("mode-local", in: app)
            tap("setup-start", in: app)
            XCTAssertTrue(app.buttons[point].waitForExistence(timeout: 10), title)
            XCTAssertTrue(app.buttons[point].isHittable, title)
            switch title {
            case "chess":
                tap("chess-point-6-4", in: app)
                tap("chess-point-4-4", in: app)
            case "xiangqi":
                tap("xq-point-6-4", in: app)
                tap("xq-point-5-4", in: app)
            case "junqi":
                app.buttons[point].press(forDuration: 0.65)
            case "star":
                tap(point, in: app)
                tap("star-point--4-4", in: app)
            default:
                tap(point, in: app)
            }
            XCTAssertTrue(app.buttons["review-board"].wait(for: \.isEnabled, toEqual: true, timeout: 6), title)
            tap("match-leave", in: app)
            tap("离开", in: app)
        }
        tap("yashi-environment", in: app)
        XCTAssertTrue(environment.wait(for: \.label, toEqual: "雅室", timeout: 10))
    }

    func testNineteenLinePlacementAndZoom() {
        let app = launch("dense")
        tap("yashi-environment", in: app)
        XCTAssertTrue(app.buttons["yashi-environment"].wait(for: \.label, toEqual: "退出雅室", timeout: 10))
        for (row, column, sector) in [(0,0,-1), (9,9,-1), (18,18,-1), (1,18,2), (15,4,6), (7,8,4)] {
            let point = app.buttons["go-point-\(row)-\(column)"]
            XCTAssertTrue(point.waitForExistence(timeout: 15))
            XCTAssertTrue(point.isEnabled)
            if sector >= 0 {
                tap("yashi-focus", in: app)
                tap("sector-\(sector)", in: app)
                tap("precision-\(row)-\(column)", in: app)
            } else {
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
        tap("go-resume", in: app)
    }

    func testSpectatorScrubsAndReturnsToLive() {
        let app = launch("watch")
        XCTAssertTrue(app.staticTexts["30 / 30"].waitForExistence(timeout: 25))
        tap("watch-previous", in: app)
        XCTAssertTrue(app.staticTexts["29 / 30"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.buttons["go-point-6-6"].isEnabled)
        tap("yashi-environment", in: app)
        XCTAssertTrue(app.buttons["yashi-environment"].wait(for: \.label, toEqual: "退出雅室", timeout: 10))
        XCTAssertTrue(app.staticTexts["29 / 30"].waitForExistence(timeout: 5))
        tap("watch-mark-0", in: app)
        XCTAssertTrue(app.staticTexts["0 / 30"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.buttons["watch-previous"].isEnabled)
        tap("watch-mark-2", in: app)
        XCTAssertTrue(app.staticTexts["15 / 30"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["watch-live"].isEnabled)
        XCTAssertTrue(app.buttons["watch-next"].isEnabled)
        tap("watch-adjust", in: app)
        tap("yashi-reset", in: app)
        tap("yashi-angle", in: app)
        tap("yashi-rotate", in: app)
        tap("watch-done", in: app)
        XCTAssertTrue(app.staticTexts["15 / 30"].waitForExistence(timeout: 5))
        tap("watch-live", in: app)
        XCTAssertTrue(app.staticTexts["30 / 30"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.buttons["watch-next"].isEnabled)
        tap("yashi-environment", in: app)
        tap("watch-roster", in: app)
        tap("watch-dismiss", in: app)
        XCTAssertTrue(app.buttons["watch-roster"].waitForExistence(timeout: 5))
    }

    func testPopulatedGoAcrossSpacesAndConfirmation() {
        let app = launch("go")
        let point = app.buttons["go-point-6-6"]
        XCTAssertTrue(point.waitForExistence(timeout: 18))
        XCTAssertTrue(point.isEnabled)
        let environment = app.buttons["yashi-environment"]
        tap("yashi-environment", in: app)
        XCTAssertTrue(environment.wait(for: \.label, toEqual: "退出雅室", timeout: 12))
        tap("move-mode", in: app)
        tap("move-mode-confirm", in: app)
        let center = point.frame
        point.tap()
        let confirm = app.buttons["confirm-move"]
        XCTAssertTrue(confirm.wait(for: \.isEnabled, toEqual: true, timeout: 5))
        XCTAssertTrue(point.isEnabled)
        XCTAssertEqual(point.frame.midX, center.midX, accuracy: 1.0)
        XCTAssertEqual(point.frame.midY, center.midY, accuracy: 1.0)
        confirm.tap()
        XCTAssertTrue(point.wait(for: \.isEnabled, toEqual: false, timeout: 5))
        tap("go-pass", in: app)
        tap("go-pass", in: app)
        XCTAssertTrue(app.buttons["go-accept"].waitForExistence(timeout: 8))
        tap("yashi-environment", in: app)
        XCTAssertTrue(environment.wait(for: \.label, toEqual: "雅室", timeout: 10))
        tap("go-resume", in: app)
        XCTAssertTrue(point.waitForExistence(timeout: 8))
        XCTAssertFalse(point.isEnabled)
    }

    func testHomeEditorsReturnToShelf() {
        let app = launch()
        tap("yashi-environment", in: app)
        XCTAssertTrue(app.buttons["yashi-environment"].wait(for: \.label, toEqual: "退出雅室", timeout: 10))
        tap("game-language", in: app)
        tap("language-close", in: app)
        tap("board-nickname", in: app)
        tap("board-nickname-cancel", in: app)
        tap("yashi-environment", in: app)
        XCTAssertTrue(app.buttons["choose-go"].waitForExistence(timeout: 5))
    }

    func testGuestRoomBrowser() {
        checkBrowser(in: launch())
    }

    func testRoomFlowInsideStudy() {
        let app = launch()
        tap("yashi-environment", in: app)
        XCTAssertTrue(app.buttons["yashi-environment"].wait(for: \.label, toEqual: "退出雅室", timeout: 10))
        checkHostRecovery(in: app)
        checkBrowser(in: app)
        XCTAssertTrue(app.buttons["yashi-environment"].wait(for: \.label, toEqual: "退出雅室", timeout: 10))
    }

    private func checkBrowser(in app: XCUIApplication) {
        tap("board-join", in: app)
        XCTAssertTrue(app.textFields["nearby-code"].waitForExistence(timeout: 10))
        XCTAssertFalse(app.buttons["nearby-scan"].exists)
        tap("nearby-leave", in: app)
        tap("choose-chess", in: app)
        tap("mode-nearby", in: app)
        tap("setup-join", in: app)
        XCTAssertTrue(app.textFields["nearby-code"].waitForExistence(timeout: 10))
        tap("nearby-leave", in: app)
        XCTAssertTrue(app.buttons["setup-join"].waitForExistence(timeout: 10))
    }

    func testHostReplacesSecondPlayerBeforeStarting() {
        let app = launch("lineup")
        tap("yashi-environment", in: app)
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
        tap("choose-go", in: app)
        tap("lobby-apply", in: app)
        tap("room-suspend", in: app)
        tap("confirm-suspend-room", in: app)
        XCTAssertTrue(app.buttons["home-resume-room"].waitForExistence(timeout: 10))
        XCTAssertTrue(app.buttons["home-resume-room"].label.contains("围棋"))
        tap("home-resume-room", in: app)
        tap("nearby-leave", in: app)
        tap("confirm-end-room", in: app)
        XCTAssertTrue(app.buttons["board-create"].waitForExistence(timeout: 10))
        XCTAssertFalse(app.buttons["home-resume-room"].exists)
    }
}
