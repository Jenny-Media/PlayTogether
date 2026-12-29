import Foundation

/// Per-decision budget. Node limits keep normal searches reproducible, and
/// the time limit protects slower devices. Never share mutable search state.
public struct PracticeBudget: Sendable {
    let end: ContinuousClock.Instant
    private let divisor: Int
    public let heatLimited: Bool

    /// Both the search time and node count shrink under thermal or power limits.
    public init(timeLimit: Duration = .seconds(8)) {
        #if os(iOS)
        let process = ProcessInfo.processInfo
        #if DEBUG && targetEnvironment(simulator)
        if process.arguments.contains("--isolated-practice") && process.arguments.contains("--simulate-serious-heat") {
            self.init(thermalState: .serious, lowPower: false, timeLimit: timeLimit)
            return
        }
        #endif
        self.init(thermalState: process.thermalState, lowPower: process.isLowPowerModeEnabled,
                  timeLimit: timeLimit)
        #else
        self.init(thermalState: .nominal, lowPower: false, timeLimit: timeLimit)
        #endif
    }

    init(thermalState: ProcessInfo.ThermalState, lowPower: Bool, timeLimit: Duration = .seconds(8),
         start: ContinuousClock.Instant = .now) {
        switch thermalState {
        case .critical: divisor = 8
        case .serious: divisor = 4
        default: divisor = lowPower ? 2 : 1
        }
        heatLimited = thermalState == .serious || thermalState == .critical
        end = start.advanced(by: timeLimit / divisor)
    }

    public func limit(_ work: Int) -> Int { max(1, work / divisor) }
    public var shouldStop: Bool { Task.isCancelled || ContinuousClock.now >= end }
}
