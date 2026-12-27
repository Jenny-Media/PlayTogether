import XCTest

@MainActor final class YashiFlowTests: XCTestCase {
    private func launch() -> XCUIApplication {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["-AppleLanguages", "(zh-Hans)", "-AppleLocale", "zh_CN",
                               "--isolated-practice", "--ui-test-host"]
        app.launchEnvironment["BOARD_HOST_TEST"] = UUID().uuidString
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

    func testGuestRoomBrowser() {
        let app = launch()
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

    func testHostChangeSaveResumeAndEnd() {
        let app = launch()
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
