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
