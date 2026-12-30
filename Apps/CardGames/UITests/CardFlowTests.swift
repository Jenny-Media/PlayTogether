import UIKit
import XCTest

@MainActor
final class CardFlowTests: XCTestCase {
    func testReorderAllGamesAndResetInRoomWithoutChangingSelection() throws {
        let app = try launchHost()
        app.buttons["card-choose"].tap()
        let sort = app.buttons["card-sort-games"]
        XCTAssertTrue(sort.waitForExistence(timeout: 5))
        let landlord = app.buttons["game-landlord"]
        let bigTwo = app.buttons["game-big-two"]
        XCTAssertTrue(bigTwo.isSelected)
        XCTAssertLessThan(landlord.frame.minY, bigTwo.frame.minY)
        sort.tap()
        let reset = app.buttons["card-reset-order"]
        XCTAssertTrue(reset.waitForExistence(timeout: 3))
        moveGame("big-two", before: "landlord", in: app)
        capture("cards-reorder-all")
        sort.tap()
        XCTAssertLessThan(bigTwo.frame.minY, landlord.frame.minY)
        XCTAssertFalse(app.buttons["favorite-big-two"].isSelected)
        app.buttons["favorite-runFast"].tap()
        app.buttons["card-picker-close"].tap()
        app.terminate()
        app.launch()
        XCTAssertTrue(app.buttons["card-create"].waitForExistence(timeout: 8))
        app.buttons["card-create"].tap()
        app.buttons["card-edit-room"].tap()
        app.buttons["room-game"].tap()
        XCTAssertTrue(sort.waitForExistence(timeout: 5))
        XCTAssertTrue(bigTwo.isSelected)
        XCTAssertLessThan(bigTwo.frame.minY, landlord.frame.minY)
        sort.tap()
        reset.tap()
        sort.tap()
        XCTAssertLessThan(landlord.frame.minY, bigTwo.frame.minY)
        XCTAssertTrue(app.buttons["favorite-runFast"].isSelected)
        XCTAssertTrue(bigTwo.isSelected)
        capture("cards-reorder-reset")
        app.buttons["card-picker-close"].tap()
        app.buttons["card-apply-room"].tap()
        leavePickerTestRoom(app)
    }

    func testFavoritesFilterAndSelectedSeatsPersist() throws {
        let app = try launchHost()
        app.buttons["card-choose"].tap()
        let landlord = app.buttons["game-landlord"]
        let runFast = app.buttons["game-runFast"]
        XCTAssertTrue(landlord.waitForExistence(timeout: 5))
        XCTAssertLessThan(landlord.frame.minY, runFast.frame.minY)
        app.buttons["favorite-runFast"].tap()
        app.buttons["favorite-landlord"].tap()
        let sort = app.buttons["card-sort-games"]
        XCTAssertTrue(sort.waitForExistence(timeout: 4))
        XCTAssertLessThan(runFast.frame.minY, landlord.frame.minY)
        capture("cards-favorites")
        sort.tap()
        XCTAssertFalse(app.buttons["favorite-runFast"].exists)
        moveGame("landlord", before: "runFast", in: app)
        sort.tap()
        XCTAssertLessThan(landlord.frame.minY, runFast.frame.minY)
        let filter = app.segmentedControls["card-seat-filter"]
        filter.buttons.element(boundBy: 5).tap()
        XCTAssertTrue(landlord.waitForNonExistence(timeout: 4))
        let game = app.buttons["game-shangyou"]
        XCTAssertTrue(game.waitForExistence(timeout: 4))
        capture("cards-six-seats")
        game.tap()
        let six = app.segmentedControls.firstMatch.buttons.element(boundBy: 3)
        XCTAssertTrue(six.waitForExistence(timeout: 4))
        XCTAssertTrue(six.isSelected)
        app.terminate()
        app.launch()
        XCTAssertTrue(six.waitForExistence(timeout: 6))
        XCTAssertTrue(six.isSelected)
        app.buttons["card-create"].tap()
        app.buttons["card-edit-room"].tap()
        app.buttons["room-game"].tap()
        XCTAssertTrue(sort.waitForExistence(timeout: 4))
        XCTAssertLessThan(landlord.frame.minY, runFast.frame.minY)
        app.buttons["favorite-runFast"].tap()
        XCTAssertTrue(sort.exists)
        landlord.tap()
        XCTAssertTrue(app.buttons["card-apply-room"].waitForExistence(timeout: 5))
        XCTAssertEqual(app.segmentedControls["card-people"].buttons.count, 2)
        app.buttons["card-apply-room"].tap()
        XCTAssertTrue(app.buttons["card-edit-room"].waitForExistence(timeout: 5))
        leavePickerTestRoom(app)
    }

    private func moveGame(_ id: String, before other: String, in app: XCUIApplication) {
        let source = app.cells.containing(.any, identifier: "game-" + id).firstMatch
        let target = app.cells.containing(.any, identifier: "game-" + other).firstMatch
        // The native reorder handle has a fixed inset, even on a wide sheet.
        let handle = source.coordinate(withNormalizedOffset: CGVector(dx: 1, dy: 0.5))
            .withOffset(CGVector(dx: -26, dy: 0))
        let destination = target.coordinate(withNormalizedOffset: CGVector(dx: 1, dy: 0.2))
            .withOffset(CGVector(dx: -26, dy: 0))
        handle.press(forDuration: 0.5, thenDragTo: destination, withVelocity: .slow, thenHoldForDuration: 0.5)
    }

    private func leavePickerTestRoom(_ app: XCUIApplication) {
        let leave = app.buttons["card-leave-lobby"]
        XCTAssertTrue(leave.waitForExistence(timeout: 5))
        leave.tap()
        app.buttons["离开"].tap()
        XCTAssertTrue(app.buttons["card-create"].waitForExistence(timeout: 6))
        XCTAssertFalse(app.buttons["card-recovery"].exists)
    }

    func testNicknameSaveAndCancelBeforeJoining() throws {
        let app = launch(hostRun: UUID())
        let nickname = app.buttons["card-nickname"]
        let original = try XCTUnwrap(nickname.value as? String)
        XCTAssertFalse(original.isEmpty)
        let choice = original == "伯伯" ? "伯母" : "伯伯"
        nickname.tap()
        let field = app.textFields["card-nickname-input"]
        XCTAssertTrue(field.waitForExistence(timeout: 5))
        XCTAssertEqual(field.value as? String, original)
        app.buttons["card-nickname-family-next"].tap()
        app.buttons["card-nickname-family-" + choice].tap()
        app.buttons["card-nickname-random"].tap()
        XCTAssertEqual(field.value as? String, choice)
        capture("cards-nickname")
        app.buttons["card-nickname-save"].tap()
        XCTAssertTrue(field.waitForNonExistence(timeout: 4))
        XCTAssertEqual(nickname.value as? String, choice)
        app.terminate()
        app.launch()
        XCTAssertTrue(nickname.waitForExistence(timeout: 8))
        XCTAssertEqual(nickname.value as? String, choice)
        app.buttons["card-nearby"].tap()
        XCTAssertTrue(app.buttons["nearby-scan"].waitForExistence(timeout: 5))
        XCTAssertEqual(nickname.value as? String, choice)
        nickname.tap()
        app.buttons["card-nickname-family-妈妈"].tap()
        XCTAssertEqual(field.value as? String, "妈妈")
        XCTAssertTrue(app.staticTexts["card-nickname-feedback"].label.contains("返回预留座位时仍用原昵称"))
        app.buttons["card-nickname-cancel"].tap()
        XCTAssertTrue(field.waitForNonExistence(timeout: 4))
        XCTAssertEqual(nickname.value as? String, choice)
    }

    func testFeedbackSettingsAreIndependentAndPersist() {
        let run = UUID()
        func preferences() -> XCUIApplication {
            let app = launch("en", hostRun: run)
            app.buttons["card-settings"].tap()
            XCTAssertTrue(app.switches["card-sounds"].waitForExistence(timeout: 5))
            return app
        }
        let app = preferences()
        let sound = app.switches["card-sounds"]
        let haptics = app.switches["card-haptics"]
        XCTAssertEqual(sound.value as? String, "1")
        XCTAssertEqual(haptics.value as? String, "1")
        let toggle = CGVector(dx: 0.93, dy: 0.5)
        sound.coordinate(withNormalizedOffset: toggle).tap()
        XCTAssertEqual(sound.value as? String, "0")
        XCTAssertEqual(haptics.value as? String, "1")
        app.terminate()
        let relaunched = preferences()
        XCTAssertEqual(relaunched.switches["card-sounds"].value as? String, "0")
        relaunched.switches["card-haptics"].coordinate(withNormalizedOffset: toggle).tap()
        relaunched.switches["card-sounds"].coordinate(withNormalizedOffset: toggle).tap()
        XCTAssertEqual(relaunched.switches["card-sounds"].value as? String, "1")
        XCTAssertEqual(relaunched.switches["card-haptics"].value as? String, "0")
    }

    #if targetEnvironment(simulator)
    func testBigTwoWinnerAndScoresAppearOnlyAfterLanding() {
        let app = launch("en", arguments: ["--inspect-landing"])
        app.buttons["card-practice"].tap()
        XCTAssertTrue(app.staticTexts["Hand complete"].waitForExistence(timeout: 6))
        let winner = app.descendants(matching: .any)["bigtwo-winner"]
        let score = app.descendants(matching: .any)["bigtwo-score-0"]
        let next = app.buttons["card-rematch"]
        XCTAssertFalse(winner.exists)
        XCTAssertFalse(score.exists)
        XCTAssertFalse(next.exists)
        capture("big-two-landing")
        XCTAssertTrue(next.waitForExistence(timeout: 7))
        XCTAssertTrue(winner.exists)
        XCTAssertTrue(score.exists)
    }

    func testTractorCaptureChangesOnlyAfterLanding() {
        let app = launch("en", arguments: ["--inspect-landing"])
        app.buttons["card-choose"].tap()
        app.buttons["game-tractor"].tap()
        app.buttons["card-practice"].tap()
        XCTAssertTrue(app.staticTexts["Hand complete"].waitForExistence(timeout: 6))
        let totals = app.staticTexts["family-captured"]
        let next = app.buttons["card-rematch"]
        XCTAssertTrue(totals.label.contains("70"))
        XCTAssertFalse(next.exists)
        capture("tractor-landing")
        XCTAssertTrue(next.waitForExistence(timeout: 7))
        XCTAssertTrue(totals.label.contains("80"))
    }
    #endif

    func testRunFastFinalPlaySettlesAndRematches() {
        let app = launch("en", arguments: ["--run-fast-finish"])
        app.buttons["card-choose"].tap()
        app.buttons["game-runFast"].tap()
        app.buttons["card-practice"].tap()
        let hint = app.buttons["family-hint"]
        XCTAssertTrue(hint.waitForExistence(timeout: 6))
        hint.tap()
        let play = app.buttons["family-play"]
        XCTAssertTrue(play.isEnabled)
        play.tap()
        let rematch = app.buttons["card-rematch"]
        XCTAssertTrue(rematch.waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["family-turn"].waitForExistence(timeout: 4))
        XCTAssertFalse(play.exists)
        capture("run-fast-final")
        rematch.tap()
        XCTAssertTrue(play.waitForExistence(timeout: 6))
        XCTAssertFalse(rematch.exists)
    }

    func testHomeAccessAndRestoreInSettings() throws {
        #if DEBUG && targetEnvironment(simulator)
        for (tier, arguments, label) in [
            ("free", [], "完整版"), ("trial", ["--ui-test-host", "--ui-test-trial"], "体验中"),
            ("owner", ["--ui-test-host"], "")
        ] {
            let app = launch(arguments: arguments, hostRun: UUID())
            let access = app.buttons["card-access"]
            if label.isEmpty {
                XCTAssertFalse(access.exists)
                XCTAssertFalse(app.staticTexts["已永久解锁完整版"].exists)
            } else {
                XCTAssertEqual(access.label, label)
            }
            capture("cards-home-" + tier)
            app.buttons["card-settings"].tap()
            XCTAssertTrue(app.buttons["purchase-restore"].waitForExistence(timeout: 5))
            XCTAssertTrue(app.buttons["purchase-restore"].isEnabled)
            XCTAssertFalse(app.staticTexts["purchase-offline-warning"].exists)
            if label.isEmpty {
                XCTAssertTrue(app.staticTexts["access-status"].label.contains("已永久解锁"))
                XCTAssertFalse(app.buttons["lifetime-buy"].exists)
                capture("cards-settings-owner")
                app.cells.buttons["card-nickname"].tap()
                XCTAssertTrue(app.textFields["card-nickname-input"].waitForExistence(timeout: 5))
                app.buttons["card-nickname-cancel"].tap()
            }
            app.buttons["card-settings-close"].tap()
            app.terminate()
        }
        #else
        throw XCTSkip("The access fixtures require a Debug simulator build")
        #endif
    }

    func testUnverifiedLifetimeWarningPersistsInSettings() throws {
        #if DEBUG && targetEnvironment(simulator)
        let app = launch(arguments: ["--ui-test-host", "--ui-test-unverified-lifetime"], hostRun: UUID())
        let warning = app.staticTexts["purchase-lifetime-warning"]
        for _ in 0..<2 {
            app.buttons["card-settings"].tap()
            XCTAssertTrue(warning.waitForExistence(timeout: 5))
            XCTAssertTrue(warning.label.contains("无法验证永久解锁"))
            XCTAssertFalse(app.staticTexts["purchase-message"].exists)
            XCTAssertTrue(app.buttons["purchase-restore"].isEnabled)
            app.buttons["card-settings-close"].tap()
            XCTAssertTrue(warning.waitForNonExistence(timeout: 4))
        }
        #else
        throw XCTSkip("The access fixtures require a Debug simulator build")
        #endif
    }

    func testReopeningSettingsDuringRestoreShowsFailure() throws {
        #if DEBUG && targetEnvironment(simulator)
        let app = launch(arguments: ["--ui-test-host", "--ui-test-restore-failure"], hostRun: UUID())
        let settings = app.buttons["card-settings"]
        let close = app.buttons["card-settings-close"]
        let restore = app.buttons["purchase-restore"]
        let message = app.staticTexts["purchase-message"]
        settings.tap()
        restore.tap()
        XCTAssertTrue(restore.wait(for: \.isEnabled, toEqual: false, timeout: 3))
        close.tap()
        settings.tap()
        XCTAssertTrue(restore.waitForExistence(timeout: 5))
        XCTAssertFalse(restore.isEnabled)
        capture("cards-restore-in-progress")
        XCTAssertTrue(message.waitForExistence(timeout: 15))
        XCTAssertTrue(message.label.contains("无法恢复购买"))
        XCTAssertTrue(restore.isEnabled)
        capture("cards-restore-failure")

        close.tap()
        XCTAssertFalse(app.buttons["card-access"].exists)
        settings.tap()
        XCTAssertTrue(restore.waitForExistence(timeout: 5))
        XCTAssertFalse(message.exists)
        #else
        throw XCTSkip("The access fixtures require a Debug simulator build")
        #endif
    }

    func testOfflineWarningAppearsBeforeRestoreAndOnReopeningSettings() throws {
        #if DEBUG && targetEnvironment(simulator)
        let app = launch(arguments: ["--ui-test-host", "--ui-test-cache-failure"], hostRun: UUID())
        XCTAssertFalse(app.buttons["card-access"].exists)
        for attempt in 0..<2 {
            app.buttons["card-settings"].tap()
            XCTAssertTrue(app.staticTexts["purchase-offline-warning"].waitForExistence(timeout: 5))
            XCTAssertTrue(app.buttons["purchase-restore"].isEnabled)
            XCTAssertFalse(app.staticTexts["purchase-message"].exists)
            if attempt == 0 { capture("cards-offline-warning") }
            app.buttons["card-settings-close"].tap()
        }
        #else
        throw XCTSkip("The access fixtures require a Debug simulator build")
        #endif
    }

    func testRulesAndFreeJoining() {
        let app = launch()
        capture("cards-home")
        app.buttons["card-rules"].tap()
        app.buttons["card-close-rules"].tap()
        app.buttons["card-nearby"].tap()
        let leave = app.buttons["card-leave-lobby"]
        XCTAssertTrue(leave.waitForExistence(timeout: 8))
        XCTAssertTrue(app.buttons["nearby-code-join"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["nearby-scan"].exists)
        capture("cards-lobby")
        app.buttons["card-lobby-rules"].tap()
        app.buttons["card-close-rules"].tap()
        leave.tap()
        XCTAssertTrue(app.buttons["card-practice"].waitForExistence(timeout: 5))
    }

    func testInvitationDismissesPurchaseAndPreservesAnActiveDeal() throws {
        let app = launch()
        let prefix = "media.jenny.CardGames.UITests"
        let bundle = try XCTUnwrap(Bundle(for: type(of: self)).bundleIdentifier)
        XCTAssertTrue(bundle.hasPrefix(prefix))
        let suffix = bundle.dropFirst(prefix.count)
        let link = try XCTUnwrap(URL(string: "card-games\(suffix)://join/\(UUID().uuidString)"))
        app.buttons["card-access"].tap()
        let close = app.buttons["purchase-close"]
        XCTAssertTrue(close.waitForExistence(timeout: 5))
        XCUIDevice.shared.system.open(link)
        let cancel = app.buttons["cancel-invite-search"]
        XCTAssertTrue(cancel.waitForExistence(timeout: 8))
        XCTAssertFalse(close.exists)
        cancel.tap()
        app.buttons["card-leave-lobby"].tap()
        app.buttons["card-practice"].tap()
        let cards = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'bigtwo-card-'"))
        XCTAssertTrue(cards.firstMatch.waitForExistence(timeout: 6))
        let initial = Set(cards.allElementsBoundByIndex.map(\.identifier))
        XCTAssertEqual(initial.count, 13)
        XCUIDevice.shared.system.open(link)
        let stay = app.buttons["stay-in-game"]
        XCTAssertTrue(stay.waitForExistence(timeout: 8))
        XCTAssertTrue(app.buttons["switch-invite"].exists)
        XCTAssertFalse(app.buttons["switch-invite"].isEnabled)
        stay.tap()
        XCTAssertTrue(cards.firstMatch.waitForExistence(timeout: 5))
        XCTAssertEqual(Set(cards.allElementsBoundByIndex.map(\.identifier)), initial)
    }

    func testLocalizedHome() {
        for (language, label) in [("en", "Join Room"), ("es", "Unirse a sala"), ("zh-Hant", "加入房間")] {
            let app = launch(language)
            XCTAssertTrue(app.buttons["card-nearby"].label.contains(label))
            for id in ["card-support", "card-privacy"] {
                XCTAssertTrue(app.descendants(matching: .any)[id].exists)
            }
            capture("cards-home-\(language)")
            app.terminate()
        }
    }

    func testFirstLaunchAndCardLanguageChange() {
        continueAfterFailure = false
        XCUIDevice.shared.orientation = .portrait
        let app = XCUIApplication()
        app.launchArguments = ["-AppleLanguages", "(en)", "-AppleLocale", "en_US",
                               "--isolated-practice", "--test-language", UUID().uuidString]
        app.launch()
        let traditional = app.buttons["language-zh-Hant"]
        XCTAssertTrue(traditional.waitForExistence(timeout: 8))
        XCTAssertTrue(app.buttons["language-en"].exists)
        XCTAssertTrue(app.buttons["language-es"].exists)
        XCTAssertFalse(app.buttons["card-practice"].exists)
        capture("cards-language")
        traditional.tap()
        XCTAssertTrue(app.staticTexts["同桌紙牌"].waitForExistence(timeout: 5))
        app.buttons["card-nearby"].tap()
        let scan = app.buttons["nearby-scan"]
        XCTAssertTrue(scan.waitForExistence(timeout: 6))
        XCTAssertTrue(scan.label.contains("掃描邀請"), scan.label)
        XCTAssertFalse(app.buttons["nearby-host"].exists)
        app.buttons["card-leave-lobby"].tap()
        XCTAssertTrue(app.buttons["card-create"].label.contains("建立房間"))
        app.buttons["card-practice"].tap()
        let opponent = app.descendants(matching: .any).matching(identifier: "bigtwo-seat-1").firstMatch
        XCTAssertTrue(opponent.waitForExistence(timeout: 6))
        XCTAssertTrue(opponent.label.contains("電腦 1"), opponent.label)
        app.buttons["card-leave"].tap()
        app.buttons["game-language"].tap()
        let simplified = app.buttons["language-zh-Hans"]
        XCTAssertTrue(simplified.waitForExistence(timeout: 5))
        XCTAssertTrue(traditional.isSelected)
        simplified.tap()
        XCTAssertTrue(app.staticTexts["同桌纸牌"].waitForExistence(timeout: 5))
        app.terminate()
        app.launch()
        XCTAssertTrue(app.staticTexts["同桌纸牌"].waitForExistence(timeout: 8))
        XCTAssertFalse(simplified.exists)
    }

    private func swipe(_ card: XCUIElement, up distance: CGFloat) {
        let start = card.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.6))
        start.press(forDuration: 0.15, thenDragTo: start.withOffset(CGVector(dx: 0, dy: -distance)))
    }

    private func bigTwoScrolls(_ app: XCUIApplication) -> Bool {
        // A hidden drop label can still exist with a zero frame.
        let target = app.staticTexts["bigtwo-drop-zone"]
        let scrolls = app.staticTexts["Select cards, then tap Play."].exists
        XCTAssertEqual(target.exists && target.isHittable, !scrolls)
        return scrolls
    }

    func testSweepOpeningPairThenSwipeToPlayAndUndo() {
        checkOpeningPair(compact: false)
    }

    #if DEBUG && targetEnvironment(simulator)
    func testCompactBigTwoScrollsThenPlaysTheSelectedPairWithUndo() {
        checkOpeningPair(compact: true)
    }
    #endif

    private func checkOpeningPair(compact: Bool) {
        let app = launch("en", arguments: ["--opening-pair"] + (compact ? ["--compact-table"] : []))
        app.buttons["card-practice"].tap()
        let diamond = app.buttons["bigtwo-card-2"]
        let club = app.buttons["bigtwo-card-15"]
        let undo = app.buttons["quick-undo"]
        XCTAssertTrue(diamond.waitForExistence(timeout: 8))
        let scrolls = bigTwoScrolls(app)
        if compact { XCTAssertTrue(scrolls) }
        if scrolls { revealHandCard(diamond, in: app) }
        let resting = diamond.frame.minY
        let middle = CGVector(dx: 0.5, dy: 0.5)
        diamond.coordinate(withNormalizedOffset: middle).press(
            forDuration: 0.15, thenDragTo: club.coordinate(withNormalizedOffset: middle))
        XCTAssertTrue(diamond.isSelected && club.isSelected)
        XCTAssertTrue(app.buttons["bigtwo-play"].isEnabled)
        XCTAssertLessThan(diamond.frame.minY, resting)
        XCTAssertFalse(undo.exists)
        if scrolls {
            let raised = club.frame.minY
            swipe(club, up: 68)
            XCTAssertLessThan(club.frame.minY, raised)
            XCTAssertFalse(undo.exists)
            XCTAssertTrue(diamond.isSelected && club.isSelected)
            capture("big-two-scrolled-pair")
            app.buttons["bigtwo-play"].tap()
        } else {
            swipe(club, up: 26)
            XCTAssertFalse(undo.exists)
            XCTAssertTrue(diamond.isSelected && club.isSelected)
            swipe(club, up: 68)
        }
        XCTAssertTrue(undo.waitForExistence(timeout: 2))
        undo.tap()
        XCTAssertFalse(diamond.isSelected || club.isSelected)
    }

    func testTouchHeldAcrossBigTwoTurnCannotPlayUntilLifted() {
        let app = launch("en", arguments: ["--opening-pair"])
        app.buttons["card-practice"].tap()
        let opening = app.buttons["bigtwo-card-2"]
        let high = app.buttons["bigtwo-card-14"]
        let undo = app.buttons["quick-undo"]
        XCTAssertTrue(opening.waitForExistence(timeout: 8))
        opening.tap()
        app.buttons["bigtwo-play"].tap()
        XCTAssertTrue(undo.exists)

        // Keep the finger still through Quick Undo and three computer moves.
        // The 2♣ is legal once the turn comes back, but this contact predates it.
        let start = high.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.6))
        start.press(forDuration: 4.5, thenDragTo: start.withOffset(CGVector(dx: 0, dy: -70)))
        XCTAssertFalse(opening.exists)
        XCTAssertFalse(undo.exists)
        XCTAssertTrue(app.buttons["bigtwo-hint"].isEnabled)
        XCTAssertFalse(high.isSelected)

        if bigTwoScrolls(app) {
            revealHandCard(high, in: app)
            high.tap()
            app.buttons["bigtwo-play"].tap()
        } else {
            swipe(high, up: 70)
        }
        XCTAssertTrue(undo.waitForExistence(timeout: 2))
        undo.tap()
    }

    func testInwardSweepSelectsFromTheFirstChinesePokerCard() throws {
        let app = launch("en")
        app.buttons["card-choose"].tap()
        let game = app.buttons["game-thirteen"]
        for _ in 0..<3 where !game.isHittable { app.swipeUp() }
        game.tap()
        app.buttons["card-practice"].tap()
        let cards = hand(in: app)
        XCTAssertTrue(cards.firstMatch.waitForExistence(timeout: 6))
        let row = Array(cards.allElementsBoundByIndex.prefix(3))
        XCTAssertEqual(row.count, 3)
        let first = try XCTUnwrap(row.first)
        revealHandCard(first, in: app)
        let start = first.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.8))
        let distance = row[2].frame.midX - first.frame.midX
        start.press(forDuration: 0.15, thenDragTo: start.withOffset(CGVector(dx: distance, dy: -0.63 * distance)))
        XCTAssertEqual(cards.matching(NSPredicate(format: "selected == YES")).count, 3)
        XCTAssertTrue(row.allSatisfy(\.isSelected))
        XCTAssertEqual(cards.count, 13)
        capture("arrangement-edge-sweep")
    }

    func testSpanishHandHintHasRoomAtExtraLargeText() throws {
        let app = launch("es", arguments: ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryXXXL"])
        app.buttons["card-choose"].tap()
        app.buttons["game-landlord"].tap()
        for _ in 0..<3 where !app.buttons["card-practice"].isHittable { app.swipeUp() }
        app.buttons["card-practice"].tap()
        app.buttons["bid-3"].tap()
        let summary = app.staticTexts["family-selection"]
        XCTAssertTrue(summary.waitForExistence(timeout: 6))
        XCTAssertTrue(summary.isHittable)
        XCTAssertGreaterThan(summary.frame.height, 32)
        capture("spanish-hand-hint")
        let card = try XCTUnwrap(hand(in: app).allElementsBoundByIndex.last)
        let resting = card.frame.minY
        card.tap()
        XCTAssertTrue(app.buttons["family-play"].isEnabled)
        app.buttons["family-clear"].tap()
        XCTAssertEqual(card.frame.minY, resting, accuracy: 1)
    }

    func testLandlordInwardSweepExtendsSelectionFromUnselectedEdge() throws {
        let app = launch("en")
        app.buttons["card-choose"].tap()
        app.buttons["game-landlord"].tap()
        app.buttons["card-practice"].tap()
        app.buttons["bid-3"].tap()
        XCTAssertTrue(app.buttons["family-play"].waitForExistence(timeout: 5))
        let cards = hand(in: app)
        let row = Array(cards.allElementsBoundByIndex.prefix(4))
        XCTAssertEqual(row.count, 4)
        let first = try XCTUnwrap(row.first)
        try XCTUnwrap(row.last).tap()
        let start = first.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.8))
        let distance = row[2].frame.midX - first.frame.midX
        start.press(forDuration: 0.15, thenDragTo: start.withOffset(CGVector(dx: distance, dy: -0.6 * distance)))
        XCTAssertTrue(row.allSatisfy(\.isSelected))
        XCTAssertEqual(cards.matching(NSPredicate(format: "selected == YES")).count, 4)
        XCTAssertEqual(cards.count, 20)
        capture("landlord-extend-selection")
    }

    #if DEBUG && targetEnvironment(simulator)
    func testLowSwipePreservesHandAndPassKeepsItsCount() throws {
        let app = launch("en", arguments: ["--landlord-reply"])
        app.buttons["card-choose"].tap()
        app.buttons["game-landlord"].tap()
        app.buttons["card-practice"].tap()
        XCTAssertTrue(app.buttons["family-play"].waitForExistence(timeout: 6))
        let badges = app.descendants(matching: .any)
        let passed = badges["family-seat-2"]
        XCTAssertTrue(passed.label.contains("17 cards") && passed.label.contains("Pass"), passed.label)
        XCTAssertTrue(badges["family-seat-1"].label.contains("19 cards"))
        XCTAssertGreaterThan(badges["family-seat-0"].frame.midY, passed.frame.midY)
        if app.frame.width >= 700 && app.frame.height > 900 {
            let gap = hand(in: app).firstMatch.frame.minY - badges["family-seat-0"].frame.maxY
            XCTAssertLessThan(gap, app.frame.height / 3, "Keep the lead close to the hand on portrait iPad")
        }
        let low = try XCTUnwrap(hand(in: app).allElementsBoundByIndex.last)
        low.tap()
        XCTAssertTrue(low.isSelected)
        swipe(low, up: 90)
        let summary = app.staticTexts["family-selection"]
        XCTAssertTrue(summary.label.contains("Too low"), summary.label)
        capture("landlord-low-with-pass")
        XCTAssertTrue(low.isSelected)
        XCTAssertEqual(hand(in: app).count, 17)
        XCTAssertFalse(app.buttons["family-play"].isEnabled)
        low.tap()
        XCTAssertFalse(summary.label.contains("Too low"))
    }
    #endif

    func testLandlordSweepReversesAndSingleSwipePlays() {
        let app = launch("en")
        app.buttons["card-choose"].tap()
        app.buttons["game-landlord"].tap()
        app.buttons["card-practice"].tap()
        let bid = app.buttons["bid-3"]
        XCTAssertTrue(bid.waitForExistence(timeout: 6))
        XCTAssertEqual(hand(in: app).count, 17)
        bid.tap()
        XCTAssertTrue(app.buttons["family-play"].waitForExistence(timeout: 5))
        let cards = hand(in: app)
        XCTAssertEqual(cards.count, 20)
        let start = cards.element(boundBy: 1)
        let end = cards.element(boundBy: 4)
        let middle = CGVector(dx: 0.5, dy: 0.5)
        start.coordinate(withNormalizedOffset: middle).press(
            forDuration: 0.15, thenDragTo: end.coordinate(withNormalizedOffset: middle))
        XCTAssertEqual(cards.matching(NSPredicate(format: "selected == YES")).count, 4)
        capture("landlord-sweep")
        end.coordinate(withNormalizedOffset: middle).press(
            forDuration: 0.15, thenDragTo: start.coordinate(withNormalizedOffset: middle))
        XCTAssertEqual(cards.matching(NSPredicate(format: "selected == YES")).count, 0)
        let single = app.buttons[start.identifier]
        swipe(single, up: 70)
        XCTAssertTrue(single.waitForNonExistence(timeout: 4))
        XCTAssertEqual(cards.count, 19)
    }

    func testRaisedCornerTapAndSwipeFollowVisibleFace() throws {
        let app = launch("en")
        app.buttons["card-choose"].tap()
        app.buttons["game-landlord"].tap()
        app.buttons["card-practice"].tap()
        app.buttons["bid-3"].tap()
        let play = app.buttons["family-play"]
        XCTAssertTrue(play.waitForExistence(timeout: 6))
        let cards = hand(in: app)
        XCTAssertEqual(cards.count, 20)
        let card = app.buttons[cards.element(boundBy: 4).identifier]
        let next = app.buttons[cards.element(boundBy: 5).identifier]
        let width = card.frame.height / 1.4
        let overlap = width - card.frame.width
        guard overlap > 5 else { throw XCTSkip("Requires overlapping cards") }
        card.tap()
        XCTAssertTrue(card.isSelected)
        let corner = app.coordinate(withNormalizedOffset: .zero).withOffset(
            CGVector(dx: card.frame.maxX + overlap * 0.65, dy: card.frame.minY + 8))
        capture("raised-corner")
        corner.tap()
        XCTAssertFalse(card.isSelected || next.isSelected)
        XCTAssertFalse(play.isEnabled)
        card.tap()
        XCTAssertTrue(play.isEnabled)
        corner.press(forDuration: 0.15, thenDragTo: corner.withOffset(CGVector(dx: 0, dy: -80)))
        XCTAssertTrue(card.waitForNonExistence(timeout: 4))
        XCTAssertTrue(next.exists)
    }

    /// Drag inside the rack until the whole card, including its rank, is visible.
    /// The number of rows depends on both screen width and Dynamic Type.
    private func revealHandCard(_ card: XCUIElement, in app: XCUIApplication) {
        let rack = app.scrollViews.containing(.button, identifier: card.identifier).firstMatch
        XCTAssertTrue(rack.exists)
        for attempt in 0...6 {
            let pane = rack.frame
            let face = card.frame
            if pane.contains(face), card.isHittable { return }
            guard attempt < 6 else { return XCTFail("Could not reveal \(card.identifier) in the hand") }
            let start: CGFloat = face.midY < pane.midY ? 0.25 : 0.75
            rack.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: start)).press(
                forDuration: 0.1, thenDragTo: rack.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 1 - start)),
                withVelocity: .slow, thenHoldForDuration: 0.15)
        }
    }

    func testOverflowingHandScrollsWithoutPlayingAndRetainsPlayButton() throws {
        try checkOverflowingHand(compact: false)
    }

    #if DEBUG && targetEnvironment(simulator)
    func testCompactTableScrollsAndSelectsAcrossTheLastRow() throws {
        try checkOverflowingHand(compact: true)
    }
    #endif

    private func checkOverflowingHand(compact: Bool) throws {
        var arguments = ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityL"]
        if compact { arguments.append("--compact-table") }
        let app = launch("en", arguments: arguments)
        guard compact || app.frame.width < 500 else { throw XCTSkip("Exercises a compact phone's scrolling rack") }
        app.buttons["card-choose"].tap()
        app.buttons["game-guandan"].tap()
        for _ in 0..<3 where !app.buttons["card-practice"].isHittable { app.swipeUp() }
        app.buttons["card-practice"].tap()
        let play = app.buttons["family-play"]
        XCTAssertTrue(play.waitForExistence(timeout: 6))
        let cards = hand(in: app)
        let summary = app.staticTexts["family-selection"]
        XCTAssertEqual(cards.count, 27)
        XCTAssertEqual(summary.label, "Select cards, then tap Play.")
        XCTAssertTrue(summary.isHittable)
        let first = cards.firstMatch
        let last = cards.element(boundBy: cards.count - 1)
        let initial = first.frame.minY
        revealHandCard(first, in: app)
        XCTAssertGreaterThan(first.frame.minY, initial + 40)
        XCTAssertTrue(first.isHittable)
        capture("overflow-first-row")
        revealHandCard(last, in: app)
        XCTAssertEqual(cards.count, 27)
        XCTAssertTrue(summary.isHittable && last.isHittable)
        XCTAssertFalse(play.isEnabled)
        capture("overflow-last-row")
        let middle = CGVector(dx: 0.5, dy: 0.5)
        let y = last.frame.midY
        let range = cards.allElementsBoundByIndex.suffix(3)
        XCTAssertTrue(range.allSatisfy { abs($0.frame.midY - y) < 1 && $0.isHittable })
        let expected = Set(range.map(\.identifier))
        let start = try XCTUnwrap(range.first)
        start.coordinate(withNormalizedOffset: middle).press(
            forDuration: 0.15, thenDragTo: last.coordinate(withNormalizedOffset: middle))
        let selected = cards.matching(NSPredicate(format: "selected == YES"))
        XCTAssertEqual(Set(selected.allElementsBoundByIndex.map(\.identifier)), expected)
        app.buttons["family-clear"].tap()
        last.tap()
        XCTAssertTrue(play.isEnabled)
        play.tap()
        XCTAssertEqual(cards.count, 26)
    }

    func testSixPlayerHandSummaryTracksCommittedCards() throws {
        let app = launch("en")
        app.buttons["card-choose"].tap()
        let game = app.buttons["game-shangyou"]
        XCTAssertTrue(app.buttons["game-landlord"].waitForExistence(timeout: 5))
        for _ in 0..<3 where !game.isHittable { app.swipeUp() }
        game.tap()
        app.segmentedControls.firstMatch.buttons.element(boundBy: 3).tap()
        app.buttons["card-practice"].tap()
        let play = app.buttons["family-play"]
        XCTAssertTrue(play.waitForExistence(timeout: 6))
        let seats = (0..<6).map { app.descendants(matching: .any)["family-seat-\($0)"] }
        for seat in seats { XCTAssertTrue(seat.label.contains("9 cards"), seat.label) }
        if app.frame.width >= 375 && app.frame.height >= 800 {
            XCTAssertLessThan(seats[3].frame.midY, seats[2].frame.midY)
            XCTAssertLessThan(seats[2].frame.midY, seats[1].frame.midY)
            XCTAssertLessThan(seats[4].frame.midY, seats[5].frame.midY)
            XCTAssertLessThan(seats[5].frame.midY, seats[0].frame.midY)
            XCTAssertLessThan(seats[4].frame.midX, seats[2].frame.midX)
        }
        let cards = hand(in: app)
        let card = try XCTUnwrap(cards.allElementsBoundByIndex.last)
        card.tap()
        XCTAssertTrue(play.isEnabled)
        XCTAssertEqual(cards.count, 9)
        capture("six-selected")
        play.tap()
        XCTAssertTrue(app.staticTexts["family-last"].waitForExistence(timeout: 5))
        XCTAssertEqual(cards.count, 8)
        XCTAssertTrue(seats[0].label.contains("8 cards"), seats[0].label)
        capture("six-played")
    }

    func testTableSeatsShowCountsAndIllegalSwipeKeepsTheSelection() throws {
        let app = launch("en", arguments: ["--opening-pair"])
        app.buttons["card-practice"].tap()
        let club = app.buttons["bigtwo-card-15"]
        XCTAssertTrue(club.waitForExistence(timeout: 8))
        let seats = (0..<4).map { app.descendants(matching: .any)["bigtwo-seat-\($0)"] }
        for seat in seats { XCTAssertTrue(seat.label.contains("13 cards"), seat.label) }
        XCTAssertGreaterThan(seats[0].frame.midY, seats[1].frame.midY)
        XCTAssertLessThan(seats[2].frame.midY, seats[3].frame.midY)
        XCTAssertLessThan(seats[3].frame.midX, seats[2].frame.midX)
        XCTAssertGreaterThan(seats[1].frame.midX, seats[2].frame.midX)
        try XCTSkipIf(bigTwoScrolls(app), "This viewport reserves vertical swipes for scrolling.")
        club.tap()
        XCTAssertTrue(club.isSelected)
        swipe(club, up: 84)
        capture("cards-rejected-swipe")
        XCTAssertEqual(app.staticTexts["bigtwo-selection"].label, "Open with the 3♦")
        XCTAssertTrue(club.isSelected)
        XCTAssertFalse(app.buttons["quick-undo"].exists)
        app.buttons["bigtwo-card-2"].tap()
        XCTAssertTrue(app.buttons["bigtwo-play"].isEnabled)
    }

    func testDragOpeningCardUndoAndDropSelectedPair() throws {
        let app = launch("en", arguments: ["--opening-pair"])
        app.buttons["card-practice"].tap()
        XCTAssertTrue(app.buttons["bigtwo-card-2"].waitForExistence(timeout: 8))
        try XCTSkipIf(bigTwoScrolls(app), "Direct drops require a fitting table. The pair test covers scrolling.")
        let drop = app.staticTexts["bigtwo-drop-zone"]
        let cards = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'bigtwo-card-'"))
        let initial = cards.allElementsBoundByIndex.map(\.identifier)
        XCTAssertEqual(initial.count, 13)
        let diamond = app.buttons["bigtwo-card-2"]
        let club = app.buttons["bigtwo-card-15"]
        let undo = app.buttons["quick-undo"]
        let play = app.buttons["bigtwo-play"]
        app.buttons["bigtwo-card-3"].press(forDuration: 0.25, thenDragTo: drop)
        XCTAssertEqual(app.staticTexts["bigtwo-selection"].label, "Open with the 3♦")
        XCTAssertFalse(undo.exists)
        XCTAssertEqual(cards.allElementsBoundByIndex.map(\.identifier), initial)
        XCTAssertFalse(play.isEnabled)
        diamond.press(forDuration: 0.25, thenDragTo: drop)
        XCTAssertTrue(undo.waitForExistence(timeout: 2))
        undo.tap()
        XCTAssertTrue(drop.waitForExistence(timeout: 5))
        XCTAssertEqual(cards.allElementsBoundByIndex.map(\.identifier), initial)
        XCTAssertFalse(play.isEnabled)

        diamond.tap()
        club.tap()
        XCTAssertTrue(diamond.isSelected && club.isSelected)
        XCTAssertTrue(play.isEnabled)
        capture("cards-selected-pair")
        club.press(forDuration: 0.25, thenDragTo: drop)
        XCTAssertTrue(undo.waitForExistence(timeout: 2))
        capture("cards-quick-undo")
        XCTAssertTrue(undo.waitForNonExistence(timeout: 6))
        XCTAssertTrue(diamond.waitForNonExistence(timeout: 5))
        let remaining = initial.filter { $0 != "bigtwo-card-2" && $0 != "bigtwo-card-15" }
        XCTAssertEqual(cards.allElementsBoundByIndex.map(\.identifier), remaining)
    }

    func testFoldSeparatesTheTrickFromThePrivateHand() throws {
        #if targetEnvironment(simulator) && canImport(XCUIAutomation, _version: 25511)
        guard #available(iOS 27.1, *), let hinge = XCUIDevice.shared.hinge else {
            throw XCTSkip("Requires an iPhone Duo simulator")
        }
        let angle = hinge.angle
        let orientation = XCUIDevice.shared.orientation
        addTeardownBlock { @MainActor in
            XCUIDevice.shared.orientation = orientation
            XCUIDevice.shared.hinge?.angle = angle
        }
        // Launch on the inner display even if the shared simulator was left closed.
        hinge.angle = .pi
        let app = launch(arguments: ["--opening-pair"])
        app.buttons["card-practice"].tap()
        hinge.angle = .pi / 2
        for book in [true, false] {
            XCUIDevice.shared.orientation = book ? .portrait : .landscapeLeft
            let turn = app.staticTexts["bigtwo-turn"]
            let card = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'bigtwo-card-'")).firstMatch
            let separated = expectation(for: NSPredicate { _, _ in
                guard turn.exists, card.exists else { return false }
                let table = turn.frame
                let hand = card.frame
                let mid = app.frame
                return book ? table.maxX < mid.midX && hand.minX > mid.midX
                            : table.maxY < mid.midY && hand.minY > mid.midY
            }, evaluatedWith: app)
            wait(for: [separated], timeout: 8)
            capture(book ? "cards-book" : "cards-tabletop")
            if !book {
                let drop = app.staticTexts["bigtwo-drop-zone"]
                let diamond = app.buttons["bigtwo-card-2"]
                let pending = app.staticTexts["bigtwo-pending"]
                let midY = app.frame.midY
                let table = app.descendants(matching: .any)["bigtwo-table"]
                XCTAssertTrue(table.exists)
                XCTAssertLessThanOrEqual(table.frame.maxY, midY)
                XCTAssertTrue(drop.isHittable)
                diamond.press(forDuration: 0.25, thenDragTo: drop)
                XCTAssertTrue(pending.exists)
                XCTAssertGreaterThan(pending.frame.minY, midY)
                capture("cards-tabletop-pending")
                XCTAssertTrue(diamond.waitForNonExistence(timeout: 6))
            }
        }
        #else
        throw XCTSkip("Requires simulator hinge support")
        #endif
    }

    func testFoldSeparatesLandlordHandAndBids() throws {
        #if targetEnvironment(simulator) && canImport(XCUIAutomation, _version: 25511)
        guard #available(iOS 27.1, *), let hinge = XCUIDevice.shared.hinge else {
            throw XCTSkip("Requires an iPhone Duo simulator")
        }
        let angle = hinge.angle
        let orientation = XCUIDevice.shared.orientation
        addTeardownBlock { @MainActor in
            XCUIDevice.shared.orientation = orientation
            XCUIDevice.shared.hinge?.angle = angle
        }
        // Folding directly from closed can leave the game on the cover display.
        hinge.angle = .pi
        let app = launch()
        app.buttons["card-choose"].tap()
        app.buttons["game-landlord"].tap()
        app.buttons["card-practice"].tap()
        XCTAssertTrue(app.buttons["bid-3"].waitForExistence(timeout: 5))
        hinge.angle = .pi / 2
        for book in [true, false] {
            XCUIDevice.shared.orientation = book ? .portrait : .landscapeLeft
            let turn = app.staticTexts["family-turn"]
            let card = hand(in: app).firstMatch
            let separated = expectation(for: NSPredicate { _, _ in
                guard turn.exists, card.exists else { return false }
                return book ? turn.frame.maxX < app.frame.midX && card.frame.minX > app.frame.midX
                            : turn.frame.maxY < app.frame.midY && card.frame.minY > app.frame.midY
            }, evaluatedWith: app)
            wait(for: [separated], timeout: 8)
            XCTAssertEqual(hand(in: app).count, 17)
            capture(book ? "landlord-book" : "landlord-tabletop")
        }
        #else
        throw XCTSkip("Requires simulator hinge support")
        #endif
    }

    func testPracticePlaysAndResumesWithoutAnotherDeal() {
        let app = launch()
        let practice = app.buttons["card-practice"]
        practice.tap()
        let hint = app.buttons["bigtwo-hint"]
        XCTAssertTrue(hint.waitForExistence(timeout: 8))
        let enabled = expectation(for: NSPredicate(format: "enabled == YES"), evaluatedWith: hint)
        wait(for: [enabled], timeout: 12)
        let cards = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'bigtwo-card-'"))
        let original = Set(cards.allElementsBoundByIndex.map(\.identifier))
        XCTAssertEqual(original.count, 13)
        capture("cards-table")
        hint.tap()
        let play = app.buttons["bigtwo-play"]
        let pass = app.buttons["bigtwo-pass"]
        let selected = Set(cards.allElementsBoundByIndex.filter(\.isSelected).map(\.identifier))
        if play.isEnabled {
            XCTAssertFalse(selected.isEmpty)
            play.tap()
        } else {
            XCTAssertTrue(pass.isEnabled)
            XCTAssertTrue(selected.isEmpty)
            pass.tap()
        }
        let after = original.subtracting(selected)
        let settled = expectation(for: NSPredicate(format: "enabled == YES"), evaluatedWith: hint)
        wait(for: [settled], timeout: 12)
        XCTAssertEqual(Set(cards.allElementsBoundByIndex.map(\.identifier)), after)
        app.buttons["card-leave"].tap()
        XCTAssertTrue(practice.waitForExistence(timeout: 4))
        XCTAssertTrue(practice.label.contains("继续"))
        practice.tap()
        XCTAssertTrue(hint.waitForExistence(timeout: 6))
        XCTAssertEqual(Set(cards.allElementsBoundByIndex.map(\.identifier)), after)
        capture("cards-resume")
    }

    func testLocalizedLandlordAttachmentsAndReturnHome() {
        let translations = [
            ("en", "triples with a single or a pair", "Play it alone", "cannot include both jokers", "Beat the play if you can"),
            ("es", "tríos con una carta o una pareja", "jugarlo solo", "no pueden incluir ambos comodines", "Supera la jugada si puedes")
        ]
        for (language, attachments, bare, jokers, tagline) in translations {
            let app = launch(language)
            app.buttons["card-choose"].tap()
            let runFast = app.buttons["game-runFast"]
            XCTAssertTrue(runFast.waitForExistence(timeout: 5))
            XCTAssertTrue(runFast.label.contains(tagline))
            app.buttons["game-landlord"].tap()
            app.buttons["card-practice"].tap()
            XCTAssertTrue(app.buttons["bid-3"].waitForExistence(timeout: 6))
            app.buttons["card-rules"].tap()
            let details = app.staticTexts["card-details"]
            XCTAssertTrue(details.waitForExistence(timeout: 5))
            XCTAssertTrue(details.label.contains(attachments))
            XCTAssertTrue(details.label.contains(bare))
            XCTAssertTrue(details.label.contains(jokers))
            capture("landlord-rules-\(language)")
            app.buttons["card-close-rules"].tap()
            app.buttons["card-leave"].tap()
            XCTAssertTrue(app.buttons["card-practice"].waitForExistence(timeout: 5))
            capture("home-after-landlord-\(language)")
            app.terminate()
        }
    }

    func testLocalizedRunFastPlanes() {
        for (language, wings) in [("zh-Hans", "每组带两张"), ("zh-Hant", "每組帶兩張"),
                                  ("en", "two extra cards per triple"), ("es", "dos cartas por trío")] {
            let app = launch(language)
            app.buttons["card-choose"].tap()
            app.buttons["game-runFast"].tap()
            app.buttons["card-rules"].tap()
            XCTAssertTrue(app.buttons["card-close-rules"].waitForExistence(timeout: 5))
            let overview = app.staticTexts["card-overview"]
            if language == "en" { XCTAssertTrue(overview.label.contains("leading or replying")) }
            if language == "es" { XCTAssertTrue(overview.label.contains("al abrir como al responder")) }
            let details = app.staticTexts["card-details"]
            for _ in 0..<3 where !details.exists || !details.isHittable { app.swipeUp() }
            XCTAssertTrue(details.label.contains(wings), details.label)
            XCTAssertTrue(details.label.contains("333444 + 5678"), details.label)
            capture("run-fast-rules-\(language)")
            app.terminate()
        }
    }

    func testTenTitlesAndLandlordPractice() {
        let app = launch()
        app.buttons["card-choose"].tap()
        let landlord = app.buttons["game-landlord"]
        XCTAssertTrue(landlord.waitForExistence(timeout: 5))
        capture("card-catalog")
        landlord.tap()
        app.buttons["card-practice"].tap()
        let bid = app.buttons["bid-3"]
        XCTAssertTrue(bid.waitForExistence(timeout: 6))
        capture("landlord-bidding")
        bid.tap()
        let hint = app.buttons["family-hint"]
        XCTAssertTrue(hint.waitForExistence(timeout: 6))
        hint.tap()
        let play = app.buttons["family-play"]
        XCTAssertTrue(play.isEnabled)
        capture("landlord-choice")
        play.tap()
        XCTAssertTrue(app.staticTexts["family-last"].waitForExistence(timeout: 5))
        app.buttons["card-leave"].tap()
        app.buttons["card-choose"].tap()
        app.buttons["game-runFast"].tap()
        app.buttons["card-practice"].tap()
        XCTAssertTrue(app.staticTexts["family-turn"].waitForExistence(timeout: 5))
        capture("run-fast")
        app.buttons["card-leave"].tap()
        app.buttons["card-choose"].tap()
        landlord.tap()
        XCTAssertTrue(app.buttons["card-practice"].label.contains("继续"))
        app.buttons["card-practice"].tap()
        XCTAssertTrue(app.staticTexts["family-last"].waitForExistence(timeout: 6))
        XCTAssertFalse(bid.exists)
    }

    func testGuanDanLevelAndScoring() {
        for (language, level, reset) in [("zh-Hans", "上局头游所在队", "双方重回 2"),
                                         ("zh-Hant", "上局頭游所在隊", "雙方重回 2"),
                                         ("en", "team that finished first", "both teams reset to 2"),
                                         ("es", "equipo que terminó primero", "ambos vuelven al 2")] {
            let app = launch(language)
            app.buttons["card-choose"].tap()
            app.buttons["game-guandan"].tap()
            app.buttons["card-practice"].tap()
            let active = app.staticTexts["guandan-active-level"]
            XCTAssertTrue(active.waitForExistence(timeout: 6))
            XCTAssertTrue(active.label.contains("♥2"), active.label)
            app.buttons["card-rules"].tap()
            XCTAssertTrue(app.buttons["card-close-rules"].waitForExistence(timeout: 5))
            for (id, detail) in [("guandan-level-rules", level), ("card-scoring", reset)] {
                let text = app.staticTexts[id]
                for _ in 0..<3 where !text.exists || !text.isHittable { app.swipeUp() }
                XCTAssertTrue(text.label.contains(detail), text.label)
                capture("\(id)-\(language)")
            }
            app.terminate()
        }
    }

    func testGuanDanWildcardLeadOffersDistinctPlays() throws {
        try checkWildcardLead(compact: false)
    }

    #if DEBUG && targetEnvironment(simulator)
    func testTractorPinsOpeningPairWhenLastPlayerShowsMixedSpades() {
        let app = launch("en", arguments: ["--tractor-reply"])
        app.buttons["card-choose"].tap()
        app.buttons["game-tractor"].tap()
        app.buttons["card-practice"].tap()
        app.buttons["trump-2"].tap()
        // Bury eight and lead the first trick. The next trick comes back to us fourth.
        for _ in 0..<2 {
            app.buttons["family-hint"].tap()
            app.buttons["family-play"].tap()
        }
        let last = app.staticTexts["family-last"]
        let mixed = expectation(for: NSPredicate(format: "label CONTAINS %@ AND label CONTAINS %@",
                                                 "Spades 5", "Spades 6"), evaluatedWith: last)
        wait(for: [mixed], timeout: 10)
        let turn = app.staticTexts["family-turn"]
        let opening = app.staticTexts["tractor-lead"]
        XCTAssertEqual(turn.label, "Your turn")
        XCTAssertEqual(opening.label, "Lead, Spades 3, Spades 3")
        XCTAssertTrue(opening.isHittable && turn.isHittable)
        let local = app.descendants(matching: .any)["family-seat-0"]
        XCTAssertLessThanOrEqual(opening.frame.maxY, local.frame.minY)
        capture("tractor-opening-and-reply")
    }

    func testCompactTableWildcardLeadUsesPlayButton() throws {
        try checkWildcardLead(compact: true)
    }
    #endif

    private func checkWildcardLead(compact: Bool) throws {
        #if DEBUG && targetEnvironment(simulator)
        var arguments = ["--wildcard-lead"]
        if compact { arguments.append("--compact-table") }
        let app = launch(arguments: arguments)
        app.buttons["card-choose"].tap()
        app.buttons["game-guandan"].tap()
        for _ in 0..<3 where !app.buttons["card-practice"].isHittable { app.swipeUp() }
        app.buttons["card-practice"].tap()
        let play = app.buttons["family-play"]
        XCTAssertTrue(play.waitForExistence(timeout: 6))
        let summary = app.staticTexts["family-selection"]
        let scrolls = summary.label == "横滑选牌，点“出牌”"
        if compact { XCTAssertTrue(scrolls) }
        for id in [48, 102, 36, 90, 27, 81] {
            let card = app.buttons["family-card-\(id)"]
            if scrolls { revealHandCard(card, in: app) }
            card.tap()
            XCTAssertTrue(card.isSelected)
        }
        XCTAssertEqual(summary.label, "选择牌型")
        let remaining = try XCTUnwrap(hand(in: app).allElementsBoundByIndex.last { !$0.isSelected })
        let anchor = app.buttons[remaining.identifier]
        let bottom = anchor.frame.maxY
        if scrolls { play.tap() }
        else { swipe(app.buttons["family-card-48"], up: 70) }
        let triples = app.buttons["两连三 · 10–J"]
        XCTAssertTrue(triples.waitForExistence(timeout: 4))
        XCTAssertTrue(app.buttons["三连对 · 10–Q"].exists)
        XCTAssertTrue(app.buttons["三连对 · 9–J"].exists)
        // Compact popovers can dismiss by tapping outside, without a Cancel row.
        let cancel = app.buttons["取消"]
        if cancel.exists { cancel.tap() }
        else { app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.18)).tap() }
        XCTAssertTrue(triples.waitForNonExistence(timeout: 3))
        XCTAssertTrue(play.isEnabled)
        play.tap()
        XCTAssertTrue(triples.waitForExistence(timeout: 4))
        capture("guandan-choose")
        triples.tap()
        let lead = app.staticTexts["family-lead-shape"]
        XCTAssertTrue(lead.waitForExistence(timeout: 4))
        if !scrolls {
            XCTAssertEqual(anchor.frame.maxY, bottom, accuracy: 1, "The hand moved when the turn changed")
        }
        XCTAssertEqual(lead.label, "两连三 · 10–J")
        if compact {
            let turn = app.staticTexts["family-turn"]
            let local = app.descendants(matching: .any)["family-seat-0"]
            XCTAssertTrue(turn.isHittable)
            XCTAssertLessThanOrEqual(turn.frame.maxY, local.frame.minY, "The entire prompt must stay above the hand")
        }
        capture("guandan-declared")
        #else
        throw XCTSkip("The wildcard fixture requires a Debug simulator build")
        #endif
    }

    func testRevealAndScoringRules() {
        let app = launch()
        for (title, detail) in [("goldenFlower", "全部亮牌"), ("shangyou", "能压任何四张炸弹"), ("thirteen", "公开每人的三道牌"),
                                ("tractor", "40–79"), ("fiftyK", "每张 5 计 5 分")] {
            app.buttons["card-choose"].tap()
            let game = app.buttons["game-" + title]
            XCTAssertTrue(app.buttons["game-landlord"].waitForExistence(timeout: 4))
            for _ in 0..<3 where !game.isHittable { app.swipeUp() }
            game.tap()
            app.buttons["card-rules"].tap()
            let close = app.buttons["card-close-rules"]
            XCTAssertTrue(close.waitForExistence(timeout: 4))
            if title == "goldenFlower" {
                XCTAssertTrue(app.staticTexts["card-details"].label.contains("A-2-3 是最小的顺子，同花色时是最小的同花顺"))
            }
            let scoring = app.staticTexts[title == "shangyou" ? "card-details" : "card-scoring"]
            for _ in 0..<3 where !scoring.isHittable { app.swipeUp() }
            XCTAssertTrue(scoring.label.contains(detail), scoring.label)
            capture("scoring-" + title)
            close.tap()
        }
    }

    func testBlindComparisonKeepsPrivateCardsHiddenAfterSettlement() {
        #if targetEnvironment(simulator) && canImport(XCUIAutomation, _version: 25511)
        if #available(iOS 27.1, *), let hinge = XCUIDevice.shared.hinge {
            let angle = hinge.angle
            let orientation = XCUIDevice.shared.orientation
            addTeardownBlock { @MainActor in
                XCUIDevice.shared.orientation = orientation
                XCUIDevice.shared.hinge?.angle = angle
            }
            hinge.angle = .pi
        }
        #endif
        let app = launch("en")
        app.buttons["card-choose"].tap()
        let title = app.buttons["game-goldenFlower"]
        XCTAssertTrue(app.buttons["game-landlord"].waitForExistence(timeout: 5))
        for _ in 0..<4 where !title.exists || !title.isHittable { app.swipeUp() }
        title.tap()
        app.segmentedControls.firstMatch.buttons["2 players"].tap()
        app.buttons["card-practice"].tap()
        XCTAssertTrue(app.buttons["flower-peek"].waitForExistence(timeout: 6))
        XCTAssertEqual(hand(in: app).count, 0)
        app.buttons["Compare"].tap()
        app.buttons["Computer 1"].firstMatch.tap()
        XCTAssertTrue(app.buttons["card-rematch"].waitForExistence(timeout: 6))
        XCTAssertEqual(hand(in: app).count, 0)
        capture("flower-flat-result")
        #if targetEnvironment(simulator) && canImport(XCUIAutomation, _version: 25511)
        if #available(iOS 27.1, *), let hinge = XCUIDevice.shared.hinge {
            hinge.angle = .pi / 2
            let turn = app.staticTexts["family-turn"]
            let folded = expectation(for: NSPredicate { _, _ in
                turn.exists && turn.frame.maxX < app.frame.midX
            }, evaluatedWith: app)
            wait(for: [folded], timeout: 8)
            XCTAssertEqual(hand(in: app).count, 0)
            capture("flower-fold-result")
        }
        #endif
    }

    func testGoldenFlowerNamesAtAccessibilitySize() {
        let app = launch("en", arguments: ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityL"])
        app.buttons["card-choose"].tap()
        let game = app.buttons["game-goldenFlower"]
        XCTAssertTrue(app.buttons["game-landlord"].waitForExistence(timeout: 5))
        for _ in 0..<6 where !game.exists || !game.isHittable { app.swipeUp() }
        game.tap()
        let practice = app.buttons["card-practice"]
        for _ in 0..<4 where !practice.exists || !practice.isHittable { app.swipeUp() }
        practice.tap()
        XCTAssertTrue(app.buttons["flower-peek"].waitForExistence(timeout: 5))
        let badges = app.descendants(matching: .any)
        for seat in 1...3 {
            let badge = badges["family-seat-\(seat)"]
            XCTAssertTrue(badge.exists)
            XCTAssertTrue(badge.label.contains("Computer \(seat)"), badge.label)
            XCTAssertTrue(badge.label.contains("3 cards"), badge.label)
        }
        capture("flower-large-names")
        XCUIDevice.shared.orientation = .landscapeLeft
        defer { XCUIDevice.shared.orientation = .portrait }
        XCTAssertTrue(app.buttons["flower-peek"].waitForExistence(timeout: 5))
        capture("flower-large-names-wide")
    }

    func testOtherTablesAndPrivateActions() throws {
        let app = try launchHost()
        for id in ["thirteen", "tractor", "guandan", "shangyou", "fiftyK", "redTen", "goldenFlower"] {
            app.buttons["card-choose"].tap()
            let option = app.buttons["game-" + id]
            XCTAssertTrue(app.buttons["game-landlord"].waitForExistence(timeout: 5))
            for _ in 0..<3 where !option.isHittable { app.swipeUp() }
            option.tap()
            app.buttons["card-practice"].tap()
            XCTAssertTrue(app.staticTexts["family-turn"].waitForExistence(timeout: 6))
            if id == "goldenFlower" {
                XCTAssertEqual(hand(in: app).count, 0)
                app.buttons["flower-peek"].tap()
                XCTAssertTrue(hand(in: app).firstMatch.waitForExistence(timeout: 4))
                XCTAssertEqual(hand(in: app).count, 3)
            } else {
                if id == "tractor" {
                    let suits = ["方块", "梅花", "红桃", "黑桃"]
                    for (index, name) in suits.enumerated() {
                        XCTAssertEqual(app.buttons["trump-\(index)"].label, name)
                    }
                    let card = hand(in: app).firstMatch
                    XCTAssertTrue(suits.contains(where: { card.label.hasPrefix($0) }))
                    app.buttons["trump-2"].tap()
                    if app.frame.width >= 350 && app.frame.width < 500 && app.frame.height >= 800 {
                        let local = app.descendants(matching: .any)["family-seat-0"]
                        XCTAssertTrue(local.label.contains("33"), local.label)
                        let table = app.scrollViews.containing(.staticText, identifier: "family-turn").firstMatch
                        XCTAssertTrue(table.exists)
                        XCTAssertGreaterThanOrEqual(local.frame.minY, table.frame.maxY - 1)
                        XCTAssertLessThanOrEqual(local.frame.maxY, hand(in: app).firstMatch.frame.minY)
                    }
                }
                XCTAssertTrue(app.buttons["family-hint"].waitForExistence(timeout: 6))
                app.buttons["family-hint"].tap()
                XCTAssertTrue(app.buttons["family-play"].isEnabled)
                if id == "thirteen" || id == "tractor" {
                    let cards = hand(in: app)
                    let selected = cards.matching(NSPredicate(format: "selected == YES"))
                    let count = id == "thirteen" ? 13 : 8
                    XCTAssertEqual(selected.count, count)
                    let source = try XCTUnwrap(selected.allElementsBoundByIndex.last(where: { $0.isHittable }))
                    swipe(source, up: 75)
                    XCTAssertEqual(selected.count, count)
                    XCTAssertTrue(app.buttons["family-play"].isEnabled)
                    XCTAssertEqual(cards.count, id == "thirteen" ? 13 : 33)
                }
            }
            capture("cards-" + id)
            app.buttons["card-leave"].tap()
            XCTAssertTrue(app.buttons["card-choose"].waitForExistence(timeout: 4))
        }
    }

    private func hand(in app: XCUIApplication) -> XCUIElementQuery {
        app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'family-card-'"))
    }

    func testNarrowPadBigTwoKeepsSwipeDropAndUndo() throws {
        #if DEBUG && targetEnvironment(simulator)
        try XCTSkipUnless(UIDevice.current.userInterfaceIdiom == .pad)
        for wider in [false, true] {
            let args = ["--opening-pair", "--narrow-ipad"] + (wider ? ["--wider-big-two"] : [])
            let app = launch("en", arguments: args)
            app.buttons["card-practice"].tap()
            let card = app.buttons["bigtwo-card-2"]
            let play = app.buttons["bigtwo-play"]
            let undo = app.buttons["quick-undo"]
            XCTAssertTrue(card.waitForExistence(timeout: 6))
            capture(wider ? "NarrowTwo-900-520" : "NarrowTwo-660-520")
            XCTAssertFalse(bigTwoScrolls(app))
            XCTAssertTrue(card.isHittable && play.isHittable)
            if wider {
                swipe(card, up: 85)
            } else {
                card.press(forDuration: 0.25, thenDragTo: app.staticTexts["bigtwo-drop-zone"])
            }
            XCTAssertTrue(undo.waitForExistence(timeout: 2))
            undo.tap()
            XCTAssertTrue(card.isHittable)
            app.terminate()
        }
        #else
        throw XCTSkip("Requires an isolated iPad simulator host")
        #endif
    }

    func testNarrowPadRanksAndOpponentIdentities() throws {
        #if DEBUG && targetEnvironment(simulator)
        try XCTSkipUnless(UIDevice.current.userInterfaceIdiom == .pad)
        let app = launch("en", arguments: ["--ui-test-host", "--narrow-ipad"], hostRun: UUID())
        for game in ["guandan", "tractor", "goldenFlower", "shangyou", "runFast"] {
            app.buttons["card-choose"].tap()
            XCTAssertTrue(app.buttons["card-picker-close"].waitForExistence(timeout: 5))
            let choice = app.buttons["game-" + game]
            for _ in 0..<3 where !choice.isHittable { app.swipeUp() }
            choice.tap()
            let six = game == "goldenFlower" || game == "shangyou"
            if six { app.segmentedControls.firstMatch.buttons.element(boundBy: game == "shangyou" ? 3 : 4).tap() }
            app.buttons["card-practice"].tap()
            if game == "tractor" { app.buttons["trump-2"].tap() }
            let action = app.buttons[game == "goldenFlower" ? "flower-peek" : "family-play"]
            XCTAssertTrue(action.waitForExistence(timeout: 6))
            capture("narrow-" + game)
            XCTAssertTrue(action.isHittable, game)
            if six {
                for index in [1, 2, 4, 5] {
                    let seat = app.descendants(matching: .any)["family-seat-\(index)"]
                    XCTAssertTrue(seat.label.contains("Computer \(index)"), seat.label)
                    XCTAssertTrue(seat.isHittable)
                }
            } else if game == "runFast" {
                let seat = app.descendants(matching: .any)["family-seat-1"]
                XCTAssertTrue(seat.label.contains("2 cards"), seat.label)
            } else {
                let all = hand(in: app).allElementsBoundByIndex
                XCTAssertEqual(all.count, game == "tractor" ? 33 : 27)
                let first = try XCTUnwrap(all.first)
                let last = try XCTUnwrap(all.last)
                XCTAssertTrue(first.isHittable && last.isHittable, game)
                let rack = app.scrollViews.containing(.button, identifier: first.identifier).firstMatch
                XCTAssertGreaterThanOrEqual(first.frame.minY, rack.frame.minY - 1, game)
                XCTAssertLessThanOrEqual(last.frame.maxY, rack.frame.maxY + 1, game)
                if game == "guandan" {
                    let played = app.buttons[last.identifier]
                    swipe(last, up: 85)
                    XCTAssertTrue(played.waitForNonExistence(timeout: 4))
                }
            }
            app.buttons["card-leave"].tap()
            XCTAssertTrue(app.buttons["card-choose"].waitForExistence(timeout: 5))
        }
        #else
        throw XCTSkip("Requires an isolated iPad simulator host")
        #endif
    }

    // XCTest can report the new orientation while the iPad is still rotating.
    // Wait for the control we are about to use to settle before tapping or measuring.
    private func rotatePad(_ app: XCUIApplication, to orientation: UIDeviceOrientation,
                           tracking anchor: XCUIElement) async throws {
        XCUIDevice.shared.orientation = orientation
        for _ in 0..<10 {
            let before = anchor.exists ? anchor.frame : .null
            try await Task.sleep(for: .milliseconds(400))
            let bounds = app.frame
            if (bounds.width > bounds.height) == orientation.isLandscape,
               !before.isEmpty, bounds.contains(before), anchor.exists, anchor.frame == before {
                return
            }
        }
        XCTFail("iPad layout did not settle after rotation for \(anchor)")
    }

    func testShortPadTablesKeepTurnAndHandUsable() async throws {
        #if DEBUG && targetEnvironment(simulator)
        try XCTSkipUnless(UIDevice.current.userInterfaceIdiom == .pad)
        let app = launch("en", arguments: ["--ui-test-host", "--short-ipad", "--opening-pair"], hostRun: UUID())
        defer { XCUIDevice.shared.orientation = .portrait }
        try await rotatePad(app, to: .landscapeLeft, tracking: app.buttons["card-choose"])
        for (game, count) in [("shangyou", 14), ("fiftyK", 25), ("guandan", 27), ("tractor", 33), ("big-two", 13)] {
            app.buttons["card-choose"].tap()
            XCTAssertTrue(app.buttons["card-picker-close"].waitForExistence(timeout: 5))
            let choice = app.buttons["game-" + game]
            for _ in 0..<3 where !choice.isHittable { app.swipeUp() }
            choice.tap()
            if game == "shangyou" { app.segmentedControls.firstMatch.buttons.element(boundBy: 1).tap() }
            app.buttons["card-practice"].tap()
            if game == "tractor" { app.buttons["trump-2"].tap() }
            let prefix = game == "big-two" ? "bigtwo" : "family"
            XCTAssertTrue(app.buttons[prefix + "-play"].waitForExistence(timeout: 6), game)
            let cards = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH %@", prefix + "-card-"))
            let all = cards.allElementsBoundByIndex
            let first = try XCTUnwrap(all.first)
            let last = try XCTUnwrap(all.last)
            let turn = app.staticTexts[prefix + "-turn"]
            capture("short-pad-" + game)
            XCTAssertEqual(all.count, count, game)
            XCTAssertTrue(turn.isHittable, game)
            XCTAssertTrue(first.isHittable && last.isHittable, game)
            // The 700 pt window stacks two rows under the table. The wider
            // window places the hand alongside it, leaving room for taller faces.
            XCTAssertGreaterThan(first.frame.height, game == "shangyou" ? 80 : 100, game)
            let local = app.descendants(matching: .any)[prefix + "-seat-0"]
            XCTAssertLessThanOrEqual(local.frame.maxY, first.frame.minY, game)
            if game == "shangyou" {
                let played = app.buttons[first.identifier]
                swipe(first, up: 85)
                XCTAssertTrue(played.waitForNonExistence(timeout: 4))
            } else if game == "big-two" {
                XCTAssertFalse(bigTwoScrolls(app))
            } else if game == "fiftyK" {
                XCTAssertEqual(turn.label, "Your turn")
            }
            app.buttons["card-leave"].tap()
            XCTAssertTrue(app.buttons["card-choose"].waitForExistence(timeout: 5))
        }
        #else
        throw XCTSkip("Requires an isolated iPad simulator host")
        #endif
    }

    /// Rotate a live room and deal, so a restart or lost selection cannot hide a layout bug.
    func testPadTablesAndWaitingRoomsRotateInPlace() async throws {
        #if DEBUG && targetEnvironment(simulator)
        try XCTSkipUnless(UIDevice.current.userInterfaceIdiom == .pad)
        let device = XCUIDevice.shared
        let original = device.orientation
        defer { device.orientation = original }
        let app = launch("en", arguments: ["--ui-test-host", "--landlord-reply", "--opening-pair", "--wildcard-lead"],
                         hostRun: UUID())
        let games = ["landlord", "runFast", "guandan", "big-two", "thirteen",
                     "tractor", "shangyou", "fiftyK", "redTen", "goldenFlower"]
        for game in games {
            app.buttons["card-choose"].tap()
            XCTAssertTrue(app.buttons["card-picker-close"].waitForExistence(timeout: 5))
            let choice = app.buttons["game-" + game]
            for _ in 0..<3 where !choice.isHittable { app.swipeUp() }
            choice.tap()
            if game == "shangyou" { app.segmentedControls.firstMatch.buttons.element(boundBy: 3).tap() }
            app.buttons["card-create"].tap()
            let code = app.staticTexts["nearby-room-code"]
            XCTAssertTrue(code.waitForExistence(timeout: 8), game)
            let originalCode = code.label
            for landscape in [false, true] {
                if landscape { try await rotatePad(app, to: .landscapeLeft, tracking: code) }
                XCTAssertEqual(app.frame.width > app.frame.height, landscape)
                XCTAssertEqual(code.label, originalCode, game)
                XCTAssertTrue(app.buttons["card-enlarge-qr"].isHittable, game)
                XCTAssertTrue(app.buttons["card-edit-room"].isHittable, game)
                XCTAssertFalse(app.buttons["nearby-start"].isEnabled, game)
                capture("pad-\(game)-lobby-" + (landscape ? "wide" : "tall"))
            }
            app.buttons["card-leave-lobby"].tap()
            app.buttons["Leave"].tap()
            XCTAssertTrue(app.buttons["card-practice"].waitForExistence(timeout: 5))
            app.buttons["card-practice"].tap()
            let prefix = game == "big-two" ? "bigtwo" : "family"
            let local = app.descendants(matching: .any)[prefix + "-seat-0"]
            XCTAssertTrue(local.waitForExistence(timeout: 6), game)
            let cards = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH %@", prefix + "-card-"))
            if game == "tractor" { app.buttons["trump-2"].tap() }
            let action = game == "goldenFlower" ? "flower-peek" : prefix + "-play"
            XCTAssertTrue(app.buttons[action].waitForExistence(timeout: 6), game)
            if game == "landlord" { cards.firstMatch.tap() }
            for landscape in [true, false] {
                if !landscape { try await rotatePad(app, to: .portrait, tracking: local) }
                XCTAssertEqual(app.frame.width > app.frame.height, landscape)
                let opponent = app.descendants(matching: .any)[prefix + "-seat-1"]
                XCTAssertTrue(opponent.exists, game)
                XCTAssertTrue(opponent.frame.maxY < local.frame.minY || opponent.frame.maxX < local.frame.minX, game)
                XCTAssertLessThanOrEqual(app.buttons[action].frame.maxY, app.frame.maxY, game)
                if game == "goldenFlower" {
                    XCTAssertEqual(cards.count, 0)
                    XCTAssertTrue(app.buttons["flower-peek"].isHittable)
                } else {
                    let all = cards.allElementsBoundByIndex
                    let first = try XCTUnwrap(all.first)
                    let last = try XCTUnwrap(all.last)
                    XCTAssertTrue(first.isHittable && last.isHittable, game)
                    XCTAssertLessThanOrEqual(local.frame.maxY, first.frame.minY, game)
                    if game == "landlord" {
                        XCTAssertTrue(first.isSelected)
                        XCTAssertEqual(all.count, 17)
                        XCTAssertEqual(last.frame.midY - first.frame.midY < first.frame.height, landscape)
                    }
                    if game == "guandan" { XCTAssertEqual(all.count, 27) }
                    if game == "tractor" { XCTAssertEqual(all.count, 33) }
                }
                capture("pad-\(game)-table-" + (landscape ? "wide" : "tall"))
            }
            app.buttons["card-leave"].tap()
            XCTAssertTrue(app.buttons["card-choose"].waitForExistence(timeout: 5))
        }
        #else
        throw XCTSkip("Requires an isolated iPad simulator host")
        #endif
    }

    func testDirectHostAndAdjustWaitingRoom() throws {
        let app = try launchHost()
        app.buttons["card-choose"].tap()
        app.buttons["game-landlord"].tap()
        app.buttons["card-create"].tap()
        let edit = app.buttons["card-edit-room"]
        XCTAssertTrue(edit.waitForExistence(timeout: 8))
        XCTAssertFalse(app.buttons["nearby-scan"].exists)
        let code = app.staticTexts["nearby-room-code"]
        XCTAssertTrue(code.isHittable)
        let originalCode = code.label
        XCTAssertEqual(originalCode.count, 4)
        capture("landlord-room")
        edit.tap()
        XCTAssertTrue(app.segmentedControls["card-people"].waitForExistence(timeout: 4))
        app.segmentedControls["card-people"].buttons.firstMatch.tap()
        app.buttons["card-apply-room"].tap()
        XCTAssertEqual(code.label, originalCode)
        if !app.staticTexts["电脑 1"].exists { app.swipeUp() }
        XCTAssertTrue(app.staticTexts["电脑 1"].waitForExistence(timeout: 6))
        XCTAssertFalse(app.buttons["nearby-start"].isEnabled)
        app.buttons["card-leave-lobby"].tap()
        app.buttons["离开"].tap()
        XCTAssertTrue(app.buttons["card-create"].waitForExistence(timeout: 6))
    }

    func testOneComputerInTheRoomEditorAndLobby() throws {
        #if DEBUG && targetEnvironment(simulator)
        for (language, expected) in [("en", "2 people, 1 computer"), ("es", "2 personas, 1 computadora")] {
            let app = launch(language, arguments: ["--ui-test-host"], hostRun: UUID())
            app.buttons["card-choose"].tap()
            app.buttons["game-landlord"].tap()
            app.buttons["card-create"].tap()
            let edit = app.buttons["card-edit-room"]
            XCTAssertTrue(edit.waitForExistence(timeout: 8))
            if language == "es" { XCTAssertEqual(edit.label, "Juego y jugadores") }
            edit.tap()
            let title = language == "es" ? "Editar sala" : "Game and players"
            XCTAssertTrue(app.navigationBars[title].waitForExistence(timeout: 4))
            let people = app.segmentedControls["card-people"]
            XCTAssertTrue(people.waitForExistence(timeout: 4))
            people.buttons.firstMatch.tap()
            let summary = app.staticTexts.matching(NSPredicate(format: "label ENDSWITH %@", expected)).firstMatch
            XCTAssertTrue(summary.waitForExistence(timeout: 4))
            capture("one-computer-" + language)
            app.buttons["card-apply-room"].tap()
            XCTAssertTrue(people.waitForNonExistence(timeout: 4))
            XCTAssertTrue(summary.waitForExistence(timeout: 5))

            // Leaving discards the hosted room. Terminating alone preserves it for recovery.
            app.buttons["card-leave-lobby"].tap()
            let leave = app.buttons[language == "es" ? "Salir" : "Leave"]
            XCTAssertTrue(leave.waitForExistence(timeout: 4))
            leave.tap()
            XCTAssertTrue(app.buttons["card-create"].waitForExistence(timeout: 6))
            XCTAssertFalse(app.buttons["card-recovery"].exists)
            app.terminate()
        }
        #else
        throw XCTSkip("The local host entitlement fixture requires a Debug simulator build")
        #endif
    }

    func testHostRecoveryAcrossRelaunchAndIsolatedRuns() throws {
        let run = UUID()
        let app = try launchHost(run)
        app.buttons["card-choose"].tap()
        app.buttons["game-landlord"].tap()
        app.buttons["card-create"].tap()
        let code = app.staticTexts["nearby-room-code"]
        XCTAssertTrue(code.waitForExistence(timeout: 8))
        let original = code.label
        app.terminate()

        let separate = try launchHost()
        XCTAssertFalse(separate.buttons["card-recovery"].exists)
        separate.terminate()

        let returning = try launchHost(run)
        XCTAssertTrue(returning.buttons["card-recovery"].waitForExistence(timeout: 6))
        returning.buttons["card-create"].tap()
        let resume = returning.buttons["resume-host"]
        XCTAssertTrue(resume.waitForExistence(timeout: 6))
        XCTAssertTrue(returning.buttons["discard-host"].exists)
        XCTAssertFalse(returning.buttons["创建房间"].exists)
        capture("card-recovery")
        resume.tap()
        let restored = returning.staticTexts["nearby-room-code"]
        XCTAssertTrue(restored.waitForExistence(timeout: 8))
        XCTAssertEqual(restored.label, original)
        capture("card-restored")
        returning.terminate()

        let discard = try launchHost(run)
        XCTAssertTrue(discard.buttons["card-recovery"].waitForExistence(timeout: 6))
        discard.buttons["card-recovery"].tap()
        discard.buttons["discard-host"].tap()
        // SwiftUI can expose both the action sheet row and its label as buttons.
        discard.buttons.matching(identifier: "confirm-discard-host").firstMatch.tap()
        XCTAssertTrue(discard.buttons["card-create"].waitForExistence(timeout: 6))
        XCTAssertFalse(discard.buttons["card-recovery"].exists)
        discard.buttons["card-create"].tap()
        XCTAssertTrue(discard.buttons["card-edit-room"].waitForExistence(timeout: 8))
        discard.buttons["card-leave-lobby"].tap()
        discard.buttons["离开"].tap()
        XCTAssertTrue(discard.buttons["card-create"].waitForExistence(timeout: 6))
    }

    func testCustomRoomRulesRestoreAndReset() throws {
        let run = UUID()
        let app = try launchHost(run)
        app.buttons["card-choose"].tap()
        app.buttons["game-landlord"].tap()
        app.buttons["card-rules"].tap()
        let practice = app.switches["rule-v1-distinct"].firstMatch
        XCTAssertTrue(practice.waitForExistence(timeout: 5))
        practice.coordinate(withNormalizedOffset: CGVector(dx: 0.91, dy: 0.5)).tap()
        XCTAssertTrue(app.buttons["card-reset-rules"].waitForExistence(timeout: 4))
        app.buttons["card-close-rules"].tap()
        app.buttons["card-create"].tap()
        let code = app.staticTexts["nearby-room-code"]
        XCTAssertTrue(code.waitForExistence(timeout: 8))
        let original = code.label
        XCTAssertFalse(app.staticTexts["change-v1-distinct"].exists)
        app.buttons["card-edit-room"].tap()
        let rule = app.switches["rule-v1-distinct"].firstMatch
        XCTAssertTrue(rule.waitForExistence(timeout: 5))
        XCTAssertFalse(app.buttons["card-reset-rules"].exists)
        rule.coordinate(withNormalizedOffset: CGVector(dx: 0.91, dy: 0.5)).tap()
        XCTAssertTrue(app.buttons["card-reset-rules"].waitForExistence(timeout: 4))
        capture("rules-editor")
        app.buttons["card-apply-room"].tap()
        XCTAssertTrue(app.staticTexts["change-v1-distinct"].waitForExistence(timeout: 5))
        XCTAssertEqual(original, code.label)
        capture("custom-room")
        app.terminate()

        let returning = try launchHost(run)
        returning.buttons["card-recovery"].tap()
        XCTAssertTrue(returning.staticTexts["change-v1-distinct"].waitForExistence(timeout: 5))
        returning.buttons["resume-host"].tap()
        XCTAssertTrue(returning.staticTexts["nearby-room-code"].waitForExistence(timeout: 8))
        XCTAssertEqual(original, returning.staticTexts["nearby-room-code"].label)
        XCTAssertTrue(returning.staticTexts["change-v1-distinct"].exists)
        returning.buttons["card-edit-room"].tap()
        returning.buttons["card-reset-rules"].tap()
        returning.buttons["card-apply-room"].tap()
        XCTAssertTrue(returning.staticTexts["change-v1-distinct"].waitForNonExistence(timeout: 5))
        XCTAssertEqual(original, returning.staticTexts["nearby-room-code"].label)
        returning.buttons["card-leave-lobby"].tap()
        returning.buttons["离开"].tap()
        returning.buttons["card-choose"].tap()
        returning.buttons["game-landlord"].tap()
        returning.buttons["card-rules"].tap()
        XCTAssertTrue(returning.buttons["card-reset-rules"].waitForExistence(timeout: 4))
    }

    func testRoomPickerRespectsNoTributeAndOpenTeams() throws {
        for (game, option, conflict) in [("shangyou", "v1-none", "进贡"), ("redTen", "v1-open", "暗中")] {
            let app = try launchHost()
            app.buttons["card-choose"].tap()
            let pick = app.buttons["game-" + game]
            XCTAssertTrue(app.buttons["card-picker-close"].waitForExistence(timeout: 5))
            for _ in 0..<3 where !pick.exists || !pick.isHittable { app.swipeUp() }
            pick.tap()
            app.buttons["card-create"].tap()
            let edit = app.buttons["card-edit-room"]
            XCTAssertTrue(edit.waitForExistence(timeout: 6))
            edit.tap()
            let rule = app.switches["rule-" + option].firstMatch
            XCTAssertTrue(rule.waitForExistence(timeout: 5))
            rule.coordinate(withNormalizedOffset: CGVector(dx: 0.91, dy: 0.5)).tap()
            app.buttons["card-apply-room"].tap()
            XCTAssertTrue(app.staticTexts["change-" + option].waitForExistence(timeout: 5))
            edit.tap()
            app.buttons["room-game"].tap()
            XCTAssertTrue(app.buttons["card-picker-close"].waitForExistence(timeout: 5))
            for _ in 0..<3 where !pick.exists || !pick.isHittable { app.swipeUp() }
            XCTAssertTrue(pick.isSelected)
            XCTAssertFalse(pick.label.contains(conflict), pick.label)
            capture("cards-custom-picker-" + game)
            pick.tap()
            XCTAssertTrue(app.buttons["card-reset-rules"].waitForExistence(timeout: 5))
            app.terminate()
        }
    }

    func testEnglishGuestSeesCustomRulesBeforeJoiningByCode() throws {
        #if DEBUG && targetEnvironment(simulator)
        let app = launch("en", arguments: ["--ui-test-host", "--ui-test-invite"], hostRun: UUID())
        app.buttons["card-nearby"].tap()
        let room = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'nearby-room-'")).firstMatch
        XCTAssertTrue(room.waitForExistence(timeout: 8))
        let code = String(room.identifier.suffix(36))
        let field = app.textFields["nearby-code"]
        field.tap()
        field.typeText(String(code.prefix(4)))
        app.buttons["nearby-code-join"].tap()
        XCTAssertTrue(app.buttons["nearby-join-preview"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["change-v1-last"].label.contains("1 point"))
        XCTAssertTrue(app.staticTexts["change-v1-full"].label.contains("triple"))
        capture("guest-preview-en")
        app.buttons["card-lobby-rules"].tap()
        // On a folded Duo the sheet can occupy only the left pane.
        let rules = app.collectionViews.containing(.staticText, identifier: "card-overview").firstMatch
        XCTAssertTrue(rules.waitForExistence(timeout: 5))
        let scoring = app.staticTexts["card-scoring"]
        for _ in 0..<3 where !scoring.exists || !scoring.isHittable { rules.swipeUp() }
        XCTAssertTrue(scoring.label.contains("Each card left costs 1 point"))
        capture("guest-scoring-en")
        #else
        throw XCTSkip("Loopback UI tests use the Debug simulator build")
        #endif
    }

    func testTractorRulesBeforeJoining() throws {
        #if DEBUG && targetEnvironment(simulator)
        for (language, trump, follow) in [("zh-Hans", "所有花色的级牌和大小王", "同门等长拖拉机"),
                                         ("zh-Hant", "所有花色的級牌和大小王", "同門等長拖拉機"),
                                         ("en", "every suit and both jokers", "match its full length"),
                                         ("es", "todos los palos y ambos comodines", "igualar su longitud")] {
            let app = launch(language, arguments: ["--ui-test-host", "--ui-test-invite", "--ui-test-tractor"], hostRun: UUID())
            app.buttons["card-nearby"].tap()
            let room = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'nearby-room-'")).firstMatch
            XCTAssertTrue(room.waitForExistence(timeout: 8))
            room.tap()
            let join = app.buttons["nearby-join-preview"]
            XCTAssertTrue(join.waitForExistence(timeout: 5))
            XCTAssertTrue(app.staticTexts["change-v1-double"].exists)
            app.buttons["card-lobby-rules"].tap()
            let close = app.buttons["card-close-rules"]
            XCTAssertTrue(close.waitForExistence(timeout: 4))
            for (id, text) in [("tractor-trump", trump), ("tractor-follow", follow)] {
                let rule = app.staticTexts[id]
                for _ in 0..<3 where !rule.isHittable { app.swipeUp() }
                XCTAssertTrue(rule.label.contains(text), rule.label)
                capture("\(id)-\(language)")
            }
            close.tap()
            XCTAssertTrue(join.waitForExistence(timeout: 4))
            app.terminate()
        }
        #else
        throw XCTSkip("Loopback UI tests use the Debug simulator build")
        #endif
    }

    func testRepeatedRoomEditsRequireConfirmationBeforeJoining() throws {
        #if DEBUG && targetEnvironment(simulator)
        let app = launch("en", arguments: ["--ui-test-host", "--ui-test-invite", "--ui-test-refresh-preview"],
                         hostRun: UUID())
        app.buttons["card-nearby"].tap()
        let room = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'nearby-room-'")).firstMatch
        XCTAssertTrue(room.waitForExistence(timeout: 8))
        room.tap()
        let join = app.buttons["nearby-join-preview"]
        XCTAssertTrue(join.waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["change-v1-full"].exists)
        // Both edits keep the listing "Custom". The second restores the first preset.
        for id in ["change-v1-last", "change-v1-full"] {
            app.buttons["card-lobby-rules"].tap()
            let close = app.buttons["card-close-rules"]
            XCTAssertTrue(close.waitForExistence(timeout: 4))
            close.tap()
            XCTAssertTrue(app.staticTexts[id].waitForExistence(timeout: 4))
        }
        for _ in 0..<3 where !join.isHittable { app.swipeUp() }
        join.tap()
        let confirm = app.buttons["card-confirm-join"]
        XCTAssertTrue(confirm.waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["change-v1-full"].exists)
        XCTAssertTrue(app.staticTexts["standard-v1-last"].exists)
        capture("guest-updated-settings")
        app.buttons["Cancel"].firstMatch.tap()
        XCTAssertTrue(join.waitForExistence(timeout: 4))
        join.tap()
        XCTAssertTrue(confirm.waitForExistence(timeout: 5))
        confirm.tap()
        XCTAssertTrue(confirm.waitForNonExistence(timeout: 5))
        XCTAssertTrue(join.waitForNonExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["Waiting for the host to start"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["change-v1-full"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.buttons["card-confirm-rules"].exists)
        capture("guest-joined-after-review")
        #else
        throw XCTSkip("Loopback UI tests use the Debug simulator build")
        #endif
    }

    func testCustomGuestPreviewAndRuleChange() throws {
        #if DEBUG && targetEnvironment(simulator)
        let pad = UIDevice.current.userInterfaceIdiom == .pad
        let args = ["--ui-test-host", "--ui-test-invite"] + (pad ? ["--short-ipad"] : [])
        let app = launch(arguments: args, hostRun: UUID())
        app.buttons["card-nearby"].tap()
        let room = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'nearby-room-'")).firstMatch
        XCTAssertTrue(room.waitForExistence(timeout: 8))
        room.tap()
        let join = app.buttons["nearby-join-preview"]
        XCTAssertTrue(join.waitForExistence(timeout: 5))
        for key in ["change-v1-full", "change-v1-last"] {
            XCTAssertTrue(app.staticTexts[key].isHittable)
        }
        capture("guest-preview")
        app.buttons["card-lobby-rules"].tap()
        XCTAssertTrue(app.staticTexts["change-v1-full"].waitForExistence(timeout: 4))
        XCTAssertFalse(app.switches["rule-v1-full"].exists)
        app.buttons["card-close-rules"].tap()
        join.tap()
        let confirm = app.buttons["card-confirm-rules"]
        XCTAssertTrue(confirm.waitForExistence(timeout: 8))
        XCTAssertFalse(app.staticTexts["change-v1-full"].exists)
        XCTAssertTrue(app.staticTexts["standard-v1-full"].exists)
        XCTAssertTrue(app.staticTexts["change-v1-last"].exists)
        capture("guest-confirm")
        let waiting = app.staticTexts["card-waiting-for-host"]
        if pad {
            XCTAssertFalse(waiting.exists)
            XCTAssertTrue(confirm.isHittable)
        }
        confirm.tap()
        XCTAssertTrue(confirm.waitForNonExistence(timeout: 5))
        if pad { XCTAssertTrue(waiting.waitForExistence(timeout: 5)) }
        XCTAssertTrue(app.staticTexts["change-v1-last"].exists)
        app.buttons["card-leave-lobby"].tap()
        #else
        throw XCTSkip("Loopback UI tests use the Debug simulator build")
        #endif
    }

    private func launchHost(_ run: UUID = UUID()) throws -> XCUIApplication {
        #if DEBUG && targetEnvironment(simulator)
        return launch(arguments: ["--ui-test-host"], hostRun: run)
        #else
        throw XCTSkip("The local host entitlement fixture requires a Debug simulator build")
        #endif
    }

    private func launch(_ language: String = "zh-Hans", arguments: [String] = [],
                        hostRun: UUID? = nil) -> XCUIApplication {
        continueAfterFailure = false
        XCUIDevice.shared.orientation = .portrait
        let app = XCUIApplication()
        app.launchArguments = ["-AppleLanguages", "(\(language))", "-AppleLocale", "zh_CN",
                               "--isolated-practice"] + arguments
        if let hostRun { app.launchEnvironment["CARDS_HOST_TEST"] = hostRun.uuidString }
        app.launch()
        XCTAssertTrue(app.buttons["card-nearby"].waitForExistence(timeout: 8))
        return app
    }

    private func capture(_ name: String) {
        let shot = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        shot.name = name
        shot.lifetime = .keepAlways
        add(shot)
    }
}
