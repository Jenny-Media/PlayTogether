import Foundation

/// Per-decision budget. Node limits keep normal searches reproducible, and
/// the time limit protects slower devices. Never share mutable search state.
public struct PracticeBudget: Sendable {
    private let end: ContinuousClock.Instant
    private let divisor: Int

    public init() {
        #if os(iOS)
        switch ProcessInfo.processInfo.thermalState {
        case .critical: divisor = 8
        case .serious: divisor = 4
        default: divisor = ProcessInfo.processInfo.isLowPowerModeEnabled ? 2 : 1
        }
        #else
        divisor = 1
        #endif
        end = .now.advanced(by: .milliseconds(8_000 / divisor))
    }

    public func limit(_ work: Int) -> Int { max(1, work / divisor) }
    public var shouldStop: Bool { Task.isCancelled || ContinuousClock.now >= end }
}
