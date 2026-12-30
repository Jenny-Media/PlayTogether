import ChineseCards
import SwiftUI
import XCTest
@testable import CardGames

final class HandRackTests: XCTestCase {
    func testAttachmentNamesMatchTheVariantAndNumberOfCards() {
        let cases: [(Combination.Shape, Variant, Int, LocalizedStringKey)] = [
            (.attached, .landlord, 4, "三带一"), (.attached, .landlord, 5, "三带二"),
            (.attached, .runFast, 4, "三带一"), (.attached, .runFast, 5, "跑得快三带二"),
            (.attached, .shangyou, 5, "三带二"), (.attached, .fiftyK, 5, "三带二"),
            (.four, .landlord, 6, "四带二"), (.four, .landlord, 8, "四带两对"),
            (.four, .runFast, 7, "四带三")
        ]
        for (shape, variant, count, expected) in cases {
            XCTAssertEqual(shape.selectionName(in: variant, count: count), expected)
        }
    }

    func testSpecialPairsAreDistinctFromOrdinaryBombs() {
        let bomb = Combination.Shape.bomb
        XCTAssertEqual(bomb.selectionName(in: .landlord, count: 2), "王炸")
        XCTAssertEqual(bomb.selectionName(in: .shangyou, count: 2), "王炸")
        XCTAssertEqual(bomb.selectionName(in: .redTen, count: 2), "双红十")
        for game in [Variant.landlord, .shangyou, .redTen] {
            XCTAssertEqual(bomb.selectionName(in: game, count: 4), "炸弹")
        }
        XCTAssertEqual(Combination.Shape.set.selectionName(in: .redTen, count: 2), "对子")
    }

    func testLocalizedAttachmentLabels() throws {
        let keys = ["三带一", "三带二", "跑得快三带二", "四带二", "四带三", "四带两对", "王炸", "双红十"]
        for (language, labels) in [
            ("zh-Hans", ["三带一", "三带二", "三带二", "四带二", "四带三", "四带两对", "王炸", "双红十"]),
            ("zh-Hant", ["三帶一", "三帶二", "三帶二", "四帶二", "四帶三", "四帶兩對", "王炸", "雙紅十"]),
            ("en", ["Three plus one", "Three plus a pair", "Three plus two", "Four plus two",
                    "Four plus three", "Four plus two pairs", "Rocket", "Pair of red tens"]),
            ("es", ["Trío más una", "Trío con pareja", "Trío más dos", "Póquer más dos",
                    "Póquer más tres", "Póquer con dos parejas", "Cohete", "Pareja de dieces rojos"])
        ] {
            let url = try XCTUnwrap(Bundle.main.url(forResource: language, withExtension: "lproj"))
            let bundle = try XCTUnwrap(Bundle(url: url))
            XCTAssertEqual(keys.map { bundle.localizedString(forKey: $0, value: nil, table: nil) }, labels)
        }
    }

    /// Keep the six design examples in the test result, including both jokers
    /// and two separate copies of the ten of diamonds in the double deck.
    @MainActor
    func testRenderPhoneHands() throws {
        let examples = [
            [39, 47, 34],
            [39, 12, 47, 34, 16],
            [27, 39, 0, 25, 38, 50, 49, 9, 47, 34, 45, 18, 29],
            [53, 40, 27, 39, 0, 25, 38, 50, 49, 9, 22, 47, 34, 45, 18, 31, 29],
            [53, 52, 40, 27, 14, 39, 0, 25, 38, 50, 49, 9, 22, 47, 34, 45, 44, 31, 18, 29],
            [53, 52, 40, 27, 14, 39, 0, 13, 26, 25, 12, 38, 50, 49, 9, 63, 47, 34, 33, 20, 45, 44, 31, 18, 4, 29, 15]
        ]
        for cards in examples {
            // Render the same faces without the UIKit gesture surface, which ImageRenderer cannot draw.
            let rack = HandRack(position: 0, cards: cards, width: 351, heightLimit: 322,
                                prefix: "test", label: { String($0) }, selection: .constant([47, 34]),
                                interaction: .constant(HandInteraction()), canSelect: false, canSwipe: false,
                                accepts: { _ in true }, play: { _ in true })
                .padding(12)
                .background(Color.tableGreen)
            let renderer = ImageRenderer(content: rack)
            renderer.scale = 3
            let image = try XCTUnwrap(renderer.uiImage)
            XCTAssertLessThanOrEqual(image.size.width, 376)
            XCTAssertLessThanOrEqual(image.size.height, 347)
            let attachment = XCTAttachment(image: image)
            attachment.name = "hand-\(cards.count)"
            attachment.lifetime = .keepAlways
            add(attachment)
        }
    }

    func testPadRackFitsEveryDealInBothOrientations() throws {
        for size in [CGSize(width: 744, height: 1036), CGSize(width: 1133, height: 650),
                     CGSize(width: 1032, height: 1280), CGSize(width: 1376, height: 936)] {
            let pad = try XCTUnwrap(PadTableLayout(size: size, isPad: true, textSize: .large))
            for count in 1...33 {
                let ids = Array(0..<count)
                let rows = HandRows(ids, capacity: pad.capacity)
                let height = pad.handHeight(cards: count) - PadTableLayout.controls
                let layout = HandLayout(rows: rows, available: pad.width, heightLimit: height, accessibility: false, pad: pad)
                let total = (layout.height + layout.lift + 7) * CGFloat(rows.rows.count) - 4
                XCTAssertLessThanOrEqual(total, height + 0.01, "\(size) · \(count)")
                XCTAssertGreaterThanOrEqual(layout.step, 44)
                XCTAssertEqual(rows.rows.flatMap { $0 }, ids)
                for row in rows.rows {
                    XCTAssertLessThanOrEqual(layout.width + CGFloat(row.count - 1) * layout.step, pad.width + 0.01)
                    for (index, id) in row.enumerated() {
                        let point = CGPoint(x: CGFloat(index) * layout.step + 4, y: layout.lift + 4)
                        XCTAssertEqual(layout.hit(point, row: row, selected: []), index)
                        XCTAssertEqual(layout.hit(CGPoint(x: point.x, y: 1), row: row, selected: [id]), index)
                    }
                }
                if count == 17 {
                    XCTAssertEqual(rows.rows.map(\.count), pad.landscape ? [17] : [9, 8])
                    XCTAssertGreaterThan(layout.width, 90)
                }
                if count == 33 { XCTAssertEqual(rows.rows.count, pad.landscape ? 2 : 3) }
            }
        }
    }

    @MainActor
    func testPadLobbyShowsDistinctLongNamesInNarrowSeats() throws {
        let prefix = "春风明月松林小径听雨"
        for suffix in ["甲山间自在逍遥客", "乙山间自在逍遥客"] {
            let name = prefix + suffix
            let seat = PadLobbyIdentity(name: name, host: false, local: false).frame(width: 113)
            let wrapped = Text(verbatim: name).font(.headline).frame(width: 113)
            let original = try XCTUnwrap(ImageRenderer(content: wrapped).uiImage)
            let rendered = try XCTUnwrap(ImageRenderer(content: seat).uiImage)
            XCTAssertEqual(rendered.size, original.size)
        }
    }

    @MainActor
    func testPadZhengShangyouBudgetsTheExtraCardsInTheFirstSeats() async throws {
        let pad = try XCTUnwrap(PadTableLayout(size: CGSize(width: 700, height: 640), isPad: true, textSize: .large))
        XCTAssertEqual(pad.capacity, 13)
        for players in Variant.shangyou.seats {
            let deal = try Deal(.shangyou, seats: players, seed: 128)
            for seat in 0..<players {
                let player = deal.view(for: seat)
                let table = FamilyTable(player: player, names: [], ready: true, priorTable: nil) { _ in }
                XCTAssertEqual(table.padDealSize, player.hand.count)
                let budget = pad.handHeight(cards: table.padDealSize) - PadTableLayout.controls
                let rows = HandRows(player.hand, capacity: pad.capacity)
                let rack = HandLayout(rows: rows, available: pad.width, heightLimit: budget, accessibility: false, pad: pad)
                XCTAssertLessThanOrEqual((rack.height + rack.lift + 7) * CGFloat(rows.rows.count) - 4, budget)
            }
        }
    }

    func testShortLandscapeHandsHaveRoomForRanksAndControls() throws {
        for size in [CGSize(width: 960, height: 520), CGSize(width: 1024, height: 580),
                     CGSize(width: 1133, height: 650), CGSize(width: 1194, height: 730)] {
            let pad = try XCTUnwrap(PadTableLayout(size: size, isPad: true, textSize: .large, tallHand: true))
            XCTAssertTrue(pad.sideBySide)
            XCTAssertGreaterThanOrEqual(pad.tableWidth, 370)
            XCTAssertLessThanOrEqual(pad.width + pad.tableWidth + 56, size.width + 0.01)
            for (count, controls) in [(13, PadTableLayout.bigTwoControls), (27, PadTableLayout.controls),
                                      (33, PadTableLayout.controls), (33, PadTableLayout.controls + 30)] {
                let rows = HandRows(Array(0..<count), capacity: pad.capacity)
                let budget = pad.handHeight(cards: count, controls: controls) - controls
                let rack = HandLayout(rows: rows, available: pad.width, heightLimit: budget, accessibility: false, pad: pad)
                XCTAssertLessThanOrEqual((rack.height + rack.lift + 7) * CGFloat(rows.rows.count) - 4, budget)
                XCTAssertGreaterThanOrEqual(rack.step, 44)
                XCTAssertGreaterThanOrEqual(rack.width, size.height >= 650 ? 90 : 60)
            }
        }
    }

    func testCompactSplitUsesTheOpeningRackAndSpaceForActions() throws {
        func needsSplit(_ width: CGFloat, _ height: CGFloat, cards: Int, bigTwo: Bool = false) throws -> Bool {
            let pad = try XCTUnwrap(PadTableLayout(size: CGSize(width: width, height: height),
                                                   isPad: true, textSize: .large, tallHand: true))
            return bigTwo ? pad.needsCompactSplit(cards: cards, controls: PadTableLayout.bigTwoControls,
                                                   tableHeight: PadTableLayout.bigTwoTable + PadTableLayout.bigTwoInsets)
                          : pad.needsCompactSplit(cards: cards)
        }
        XCTAssertTrue(try needsSplit(660, 520, cards: 13, bigTwo: true))
        XCTAssertTrue(try needsSplit(900, 520, cards: 13, bigTwo: true))
        XCTAssertTrue(try needsSplit(700, 560, cards: 27))
        XCTAssertTrue(try needsSplit(800, 560, cards: 33))
        XCTAssertFalse(try needsSplit(700, 640, cards: 27))
        XCTAssertFalse(try needsSplit(960, 520, cards: 33)) // Wide enough for the larger split.
        XCTAssertFalse(try needsSplit(1032, 1280, cards: 13, bigTwo: true))
    }

    @MainActor
    func testNarrowSixPlayerTableShowsDifferentSideNames() throws {
        let pad = try XCTUnwrap(PadTableLayout(size: CGSize(width: 650, height: 700), isPad: true, textSize: .large))
        func render(_ name: String) throws -> Data {
            let table = CardTable(places: TableSeats(count: 6, viewer: 0), width: pad.width,
                                  height: 320, turn: 0, showLocal: false) { index in
                SeatBadge(count: 3, active: false, local: false) {
                    Text(verbatim: index == 1 ? name : "Computer \(index)")
                } status: { EmptyView() }
            } center: { _ in Color.clear.frame(height: 40) } prompt: { EmptyView() }
            let view = table.environment(\.padTable, pad).environment(\.dynamicTypeSize, .large)
            return try XCTUnwrap(ImageRenderer(content: view).uiImage?.pngData())
        }
        // Accessibility labels still contain the names when both visible labels are just "…".
        XCTAssertNotEqual(try render("2 · Alice"), try render("3 · Daniel"))
    }

    func testOpponentCountWarnsEvenOnTextOnlySeats() {
        for count in 1...2 {
            XCTAssertEqual(Color.opponentCount(count, active: false, normal: .gray), .playWarning)
            XCTAssertEqual(Color.opponentCount(count, active: true), .playWarning)
        }
        XCTAssertEqual(Color.opponentCount(0, active: false, normal: .gray), .gray)
        XCTAssertEqual(Color.opponentCount(3, active: true), .tableGold)
    }

    func testPadAdaptsToWindowAndKeepsTheViewerAtTheBottom() throws {
        let size = CGSize(width: 1024, height: 1200)
        XCTAssertNil(PadTableLayout(size: size, isPad: false, textSize: .large))
        XCTAssertNil(PadTableLayout(size: size, isPad: true, textSize: .accessibility2))
        XCTAssertNil(PadTableLayout(size: CGSize(width: 480, height: 900), isPad: true, textSize: .large))
        XCTAssertNil(PadTableLayout(size: CGSize(width: 900, height: 460), isPad: true, textSize: .large))
        for count in 2...6 {
            for viewer in 0..<count {
                let places = TableSeats(count: count, viewer: viewer, flankPair: true)
                let seats = places.left + places.top + places.right + [places.bottom]
                XCTAssertEqual(seats.sorted(), Array(0..<count))
                XCTAssertEqual(places.bottom, viewer)
                if count == 3 {
                    XCTAssertEqual(places.origin(of: (viewer + 1) % 3), CGSize(width: 1, height: 0))
                    XCTAssertEqual(places.origin(of: (viewer + 2) % 3), CGSize(width: -1, height: 0))
                }
            }
        }
    }

    func testPhoneRowsAndExposedIndices() {
        for width: CGFloat in [320, 351, 378, 416] {
            for (count, expected) in [(3, [3]), (5, [5]), (13, [7, 6]), (17, [9, 8]),
                                      (20, [10, 10]), (27, [9, 9, 9]), (33, [11, 11, 11])] {
                let capacity = HandLayout.capacity(width: width, count: count, accessibility: false)
                let rows = HandRows(Array(0..<count), capacity: capacity)
                XCTAssertEqual(rows.rows.map(\.count), expected)
                let layout = HandLayout(rows: rows, available: width, heightLimit: 345, accessibility: false)
                XCTAssertGreaterThanOrEqual(layout.step, count <= 5 ? layout.width : 25)
                XCTAssertLessThanOrEqual(layout.width + CGFloat(expected[0] - 1) * layout.step, width + 0.001)
                XCTAssertGreaterThanOrEqual(layout.lift, 14)
            }
        }
    }

    func testAllDealsFitAndPreserveBothDecksAtAccessibleSizes() {
        for width: CGFloat in [220, 296, 345, 390, 524, 768, 896] {
            for large in [false, true] {
                for count in 0...33 {
                    let ids = Array(0..<count).map { $0 / 2 + 54 * ($0 % 2) }
                    let rows = HandRows(ids, capacity: HandLayout.capacity(width: width, count: count, accessibility: large))
                    XCTAssertEqual(rows.rows.flatMap { $0 }, ids)
                    let layout = HandLayout(rows: rows, available: width, heightLimit: nil, accessibility: large)
                    for row in rows.rows {
                        XCTAssertLessThanOrEqual(layout.width + CGFloat(row.count - 1) * layout.step, width + 0.001)
                        if large { XCTAssertGreaterThanOrEqual(layout.step, 44) }
                    }
                }
            }
        }
    }

    func testPlaysDoNotShiftCardsAcrossRowsButRedealingAndSortingCan() {
        let first = HandRows(Array(0..<20), capacity: 10)
        let remaining = Array(3..<20)
        let next = HandRows(remaining, capacity: 10, previous: first)
        XCTAssertEqual(next.rows, [Array(3..<10), Array(10..<20)])
        XCTAssertEqual(HandRows(Array(0..<20), capacity: 10, previous: next), first)
        XCTAssertEqual(HandRows(remaining.reversed(), capacity: 10, previous: next).rows.map(\.count), [9, 8])
        XCTAssertEqual(HandRows(remaining, capacity: 18, previous: next).rows, [remaining])
        XCTAssertEqual(HandRows([4, 9, 12], capacity: 10, previous: next).rows, [[4, 9, 12]])
    }

    private func stroke(_ dx: CGFloat, _ dy: CGFloat, index: Int = 1, selection: [Int] = [],
                        playable: Bool = true) -> HandStroke {
        HandStroke(row: [4, 58, 9, 63, 12], index: index, original: selection, step: 32, startX: 16,
                   translation: CGSize(width: dx, height: dy), allowsPlay: playable)
    }

    func testOverflowDependsOnActualPaneAndCanGoAway() {
        var scroll = HandScroll()
        XCTAssertTrue(scroll.overflows)
        scroll.content = 537
        scroll.viewport = 344
        XCTAssertTrue(scroll.overflows)
        scroll.viewport = 537
        XCTAssertFalse(scroll.overflows)
        scroll.viewport = 344
        scroll.content = 320
        XCTAssertFalse(scroll.overflows)
    }

    func testRaisedAndLowerExposedCornersHitTheirVisibleCards() {
        let row = Array(0..<10)
        let rows = HandRows(row, capacity: 10)
        let layout = HandLayout(rows: rows, available: 366, heightLimit: nil, accessibility: false)
        let edge = 4 * layout.step + layout.width - 8
        let upper = CGPoint(x: edge, y: 8)
        let lower = CGPoint(x: edge, y: layout.height + 8)
        XCTAssertEqual(layout.hit(upper, row: row, selected: [4]), 4)
        XCTAssertEqual(layout.hit(lower, row: row, selected: [5, 6]), 4)
        XCTAssertEqual(layout.hit(upper, row: row, selected: [4, 5]), 5)
        XCTAssertEqual(layout.hit(CGPoint(x: edge, y: 40), row: row, selected: [4]), 5)
        XCTAssertNil(layout.hit(upper, row: row, selected: []))
    }

    func testDiagonalDropShowsOnlyOriginalPayloadAndRestoresRangeOnExit() {
        var crossing = stroke(85, -4, index: 0)
        crossing.translation.height = -130
        let rack = HandInteraction(stroke: crossing, targetingTable: false, accepts: { _ in true })
        XCTAssertEqual(rack.draft, [4, 58, 9, 63])
        XCTAssertFalse(rack.ready)
        let table = HandInteraction(stroke: crossing, targetingTable: true, accepts: { $0 == [4] })
        XCTAssertEqual(table.draft, [4])
        XCTAssertTrue(table.ready)
        XCTAssertEqual(HandInteraction(stroke: crossing, targetingTable: false, accepts: { _ in true }), rack)
        let pair = stroke(-65, 0, selection: [4, 58])
        XCTAssertEqual(pair.selection, [])
        XCTAssertEqual(HandInteraction(stroke: pair, targetingTable: true, accepts: { _ in true }).draft, [4, 58])
    }

    func testLiveSelectionAndActionLockTrackReversalThroughEmptyDraft() {
        let saved = [4]
        var drag = stroke(65, 0, selection: saved)
        var draft = HandInteraction(stroke: drag, targetingTable: false, accepts: { _ in true })
        XCTAssertTrue(draft.isActive)
        XCTAssertEqual(draft.draft, [4, 58, 9, 63])
        drag.translation.width = 4
        draft = HandInteraction(stroke: drag, targetingTable: false, accepts: { _ in true })
        XCTAssertEqual(draft.draft, [4, 58])
        let removing = stroke(40, 0, index: 0, selection: saved)
        draft = HandInteraction(stroke: removing, targetingTable: false, accepts: { _ in true })
        XCTAssertTrue(draft.isActive)
        XCTAssertEqual(draft.draft, [])
        XCTAssertFalse(HandInteraction().isActive)
    }

    func testLiftIsImmediateDuringDragAndAnimatesAgainAfterCancellation() {
        let idle = HandInteraction()
        XCTAssertTrue(idle.animatesLift(reduceMotion: false))
        XCTAssertFalse(idle.animatesLift(reduceMotion: true))
        var sweep = stroke(65, 0, index: 0, selection: [4, 58])
        for width in [65, 4, 65] {
            sweep.translation.width = CGFloat(width)
            let live = HandInteraction(stroke: sweep, targetingTable: false, accepts: { _ in true })
            XCTAssertFalse(live.animatesLift(reduceMotion: false))
        }
        let preview = HandInteraction(stroke: stroke(0, -26), targetingTable: false, accepts: { _ in true })
        XCTAssertFalse(preview.animatesLift(reduceMotion: false))
        XCTAssertTrue(HandInteraction().animatesLift(reduceMotion: false))
    }

    func testStrokeLocksAxisAndShrinksOnBacktrack() {
        var drag = stroke(95, -2, selection: [4])
        XCTAssertEqual(drag.selection, [4, 58, 9, 63, 12])
        drag.translation = CGSize(width: 35, height: -100)
        XCTAssertEqual(drag.selection, [4, 58, 9])
        XCTAssertFalse(drag.reachedRelease)
        XCTAssertEqual(stroke(60, 0, selection: [4, 58, 63, 12]).selection, [4, 12])
        XCTAssertEqual(stroke(-140, 0, index: 3, selection: [12]).selection, [12, 63, 9, 58, 4])
    }

    func testArcingAcrossTheHandDisarmsPlayButStillAllowsAnExplicitDrop() {
        for (index, sign) in [(0, CGFloat(1)), (4, -1)] {
            var arc = stroke(sign * 12, -8, index: index)
            XCTAssertEqual(arc.mode, .play)
            arc.translation = CGSize(width: sign * 70, height: -52)
            XCTAssertTrue(arc.reachedRelease)
            arc.translation = CGSize(width: sign * 250, height: -50)
            XCTAssertFalse(arc.reachedRelease)
            XCTAssertFalse(HandInteraction(stroke: arc, targetingTable: false, accepts: { _ in true }).ready)
            XCTAssertTrue(HandInteraction(stroke: arc, targetingTable: true, accepts: { _ in true }).ready)
        }
        var group = stroke(0, -14, selection: [58, 9])
        group.translation = CGSize(width: 150, height: -52)
        XCTAssertFalse(group.reachedRelease)
    }

    func testInwardSweepsFromEitherEdgeWhenPlayIsUnavailable() {
        var left = stroke(12, -7, index: 0, playable: false)
        var right = stroke(-12, -7, index: 4, playable: false)
        left.translation = CGSize(width: 85, height: -53)
        right.translation = CGSize(width: -85, height: -53)
        XCTAssertEqual(left.selection, [4, 58, 9, 63])
        XCTAssertEqual(right.selection, [12, 63, 9, 58])
        XCTAssertFalse(left.reachedRelease || right.reachedRelease)
        XCTAssertEqual(stroke(7, -12, index: 0, playable: false).mode, .ignore)
    }

    func testInwardSweepsExtendAnExistingSelectionOnlyFromUnselectedEdges() {
        for (index, sign, expected) in [(0, CGFloat(1), [9, 4, 58]), (4, -1, [9, 12, 63])] {
            var sweep = stroke(sign * 12, -7, index: index, selection: [9])
            sweep.translation = CGSize(width: sign * 66, height: -39)
            XCTAssertEqual(sweep.selection, expected)
            sweep.translation.height = -55
            XCTAssertFalse(sweep.reachedRelease)
            XCTAssertEqual(HandInteraction(stroke: sweep, targetingTable: true, accepts: { _ in true }).draft,
                           [sweep.source])

            let selected = stroke(sign * 66, -55, index: index, selection: [9, sweep.source])
            XCTAssertTrue(selected.reachedRelease)
            XCTAssertEqual(selected.play, [9, sweep.source])
            XCTAssertEqual(stroke(sign * 7, -12, index: index, selection: [9]).mode, .ignore)
        }
    }

    func testSeatsFollowPlayOrderAroundEveryViewer() {
        for count in 2...6 {
            for viewer in 0..<count {
                let seats = TableSeats(count: count, viewer: viewer)
                let sides = Array(seats.right.reversed()) + seats.top.reversed() + seats.left
                XCTAssertEqual(seats.bottom, viewer)
                XCTAssertEqual(sides, (1..<count).map { (viewer + $0) % count })
                if count.isMultiple(of: 2) {
                    XCTAssertEqual(seats.top, [(viewer + count / 2) % count])
                }
            }
        }
    }

    func testGlideStartsOnTheActingSideForEveryViewer() {
        for count in 2...6 {
            for viewer in 0..<count {
                let places = TableSeats(count: count, viewer: viewer)
                XCTAssertEqual(places.origin(of: viewer), CGSize(width: 0, height: 1))
                for seat in places.top { XCTAssertLessThan(places.origin(of: seat).height, 0) }
                for seat in places.left { XCTAssertEqual(places.origin(of: seat).width, -1) }
                for seat in places.right { XCTAssertEqual(places.origin(of: seat).width, 1) }
                XCTAssertEqual(places.origin(of: -1), .zero)
            }
        }
    }

    func testPublicCardsFitBetweenSeatsIncludingLongTractorPlays() {
        for available: CGFloat in [138, 168, 185, 347, 610] {
            for count in 1...27 {
                let layout = PlayedLayout(count: count, available: available, compact: available < 200)
                XCTAssertGreaterThanOrEqual(layout.width, 30)
                XCTAssertGreaterThanOrEqual(layout.pitch, layout.width * 0.7)
                let span = layout.width + CGFloat(layout.columns - 1) * layout.pitch
                XCTAssertLessThanOrEqual(span, available + 0.01)
                XCTAssertTrue((1...count).contains(layout.columns))
            }
        }
        let pairs = PlayedLayout(count: 6, available: 170, compact: true)
        XCTAssertEqual(pairs.columns, 6)
        XCTAssertLessThan(PlayedLayout(count: 12, available: 170, compact: true).columns, 12)
    }

    @MainActor
    func testLongPlayExpandsThePublicPaneWithoutWideningIt() throws {
        let places = TableSeats(count: 4, viewer: 0)
        let play = TablePlay(seat: 1, cards: Array(0..<12) + Array(54..<66))
        let table = CardTable(places: places, width: 330, height: 225, turn: 2, showLocal: false) { seat in
            SeatBadge(count: seat == 1 ? 1 : 25, active: seat == 2, local: false) {
                Text(verbatim: "Player \(seat)")
            } status: {
                if seat == 3 { PassedLabel() }
            }
        } center: { available in
            PlayedCards(play: play, places: places, available: available, compact: true)
        } prompt: {
            Text(verbatim: "Player 2")
        }
        let renderer = ImageRenderer(content: table.background(Color.tableGreen))
        renderer.scale = 2
        let image = try XCTUnwrap(renderer.uiImage)
        let evidence = XCTAttachment(image: image)
        evidence.name = "long-public-play"
        evidence.lifetime = .keepAlways
        add(evidence)
        XCTAssertEqual(image.size.width, 330, accuracy: 1)
        // Four rows of six cards need room beyond the usual 225 pt oval.
        XCTAssertGreaterThan(image.size.height, 280)
    }

    func testUpwardTrackingStartsFromSelectionAndRespectsReduceMotion() {
        let one = stroke(0, -74)
        XCTAssertEqual(one.travel(lift: 16, reduceMotion: false), 74)
        let group = stroke(0, -74, selection: [58, 4])
        XCTAssertEqual(group.travel(lift: 16, reduceMotion: false), 90)
        XCTAssertEqual(group.travel(lift: 16, reduceMotion: true), 16)
        XCTAssertEqual(stroke(0, -250).travel(lift: 16, reduceMotion: false), 110)
        XCTAssertEqual(stroke(75, -20).travel(lift: 16, reduceMotion: false), 16)
    }

    func testRejectionOnlyForIntentionalReleaseAndOriginalDropPayload() {
        func feedback(_ stroke: HandStroke, targeting: Bool = false) -> HandInteraction {
            HandInteraction(stroke: stroke, targetingTable: targeting, accepts: { _ in false })
        }
        var group = stroke(0, -75, selection: [58, 4])
        XCTAssertEqual(feedback(group).rejected, [58, 4])
        XCTAssertFalse(feedback(group).ready)
        group.translation.height = -25
        XCTAssertNil(feedback(group).rejected)
        XCTAssertNil(feedback(stroke(0, -75, playable: false)).rejected)
        let sweep = stroke(65, -12, selection: [4])
        XCTAssertNil(feedback(sweep).rejected)
        XCTAssertEqual(feedback(sweep, targeting: true).rejected, [58])
        let legal = HandInteraction(stroke: stroke(0, -60), targetingTable: false, accepts: { _ in true })
        XCTAssertTrue(legal.ready)
        XCTAssertNil(legal.rejected)
    }

    func testSwipeThresholdCancelAndEdgeTolerance() {
        var swipe = stroke(3, -47, selection: [58, 4])
        XCTAssertEqual(swipe.play, [58, 4])
        XCTAssertFalse(swipe.reachedRelease)
        swipe.translation.height = -48
        XCTAssertTrue(swipe.reachedRelease)
        swipe.translation.height = -19
        XCTAssertFalse(swipe.reachedRelease)
        XCTAssertEqual(stroke(0, -55).play, [58])
        XCTAssertFalse(stroke(0, -55, selection: [4]).reachedRelease)
        XCTAssertTrue(stroke(70, -52, index: 0).reachedRelease)
        XCTAssertTrue(stroke(-70, -52, index: 4).reachedRelease)
        XCTAssertFalse(stroke(-70, -52, index: 0).reachedRelease)
        XCTAssertFalse(stroke(70, -52, index: 1).reachedRelease)
        XCTAssertFalse(stroke(0, 90).reachedRelease)
        XCTAssertFalse(stroke(0, -80, playable: false).reachedRelease)
        XCTAssertEqual(stroke(60, 0, playable: false).selection, [58, 9, 63])
    }
}
