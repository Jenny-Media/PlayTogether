@testable import BoardKit
import XCTest

final class PracticeBudgetTests: XCTestCase {
    func testHeatNoticeTracksSearchLimitsAndClearsAfterCooling() {
        for power in [false, true] {
            for (state, divisor) in [(ProcessInfo.ThermalState.nominal, power ? 2 : 1),
                                     (.serious, 4), (.critical, 8), (.fair, power ? 2 : 1)] {
                let budget = PracticeBudget(thermalState: state, lowPower: power)
                XCTAssertEqual(budget.limit(240_000), 240_000 / divisor)
                XCTAssertEqual(budget.heatLimited, state == .serious || state == .critical)
            }
        }
    }

    func testCustomDeadlineScalesWithPowerAndHeatWithoutChangingTheDefault() {
        let start = ContinuousClock.now
        for (state, lowPower, divisor) in [(ProcessInfo.ThermalState.nominal, false, 1),
                                           (.fair, true, 2), (.serious, false, 4), (.critical, true, 8)] {
            let regular = PracticeBudget(thermalState: state, lowPower: lowPower, start: start)
            let shorter = PracticeBudget(thermalState: state, lowPower: lowPower,
                                         timeLimit: .milliseconds(2_800), start: start)
            XCTAssertEqual(start.duration(to: regular.end), .milliseconds(8_000 / divisor))
            XCTAssertEqual(start.duration(to: shorter.end), .milliseconds(2_800 / divisor))
            XCTAssertEqual(shorter.limit(200_000), 200_000 / divisor)
        }
        XCTAssertTrue(PracticeBudget(timeLimit: .zero).shouldStop)
    }

    func testCancellationStopsSearchInTheWorker() async {
        let worker = Task.detached {
            let budget = PracticeBudget()
            withUnsafeCurrentTask { $0?.cancel() }
            return budget.shouldStop
        }
        let stopped = await worker.value
        XCTAssertTrue(stopped)
    }

    func testBudgetReductionsAlwaysLeaveAUsableFallback() {
        let budget = PracticeBudget()
        XCTAssertEqual(budget.limit(1), 1)
        XCTAssertTrue((1...100).contains(budget.limit(100)))
    }
}
