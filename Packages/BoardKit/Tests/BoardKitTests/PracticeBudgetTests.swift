import BoardKit
import XCTest

final class PracticeBudgetTests: XCTestCase {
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
