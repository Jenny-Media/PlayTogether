import PlayTogetherKit
import SwiftUI
import UIKit

/// UIKit has one idle timer per app. A second table or a closing window
/// must not release the display while another live round is still visible.
@MainActor
enum TableIdleTimer {
    private static var tables = Set<UUID>()
    private static var previous = false
    #if os(iOS)
    private static var macActivity: NSObjectProtocol?
    #endif

    static func set(_ id: UUID, awake: Bool) {
        let app = UIApplication.shared
        if awake {
            guard tables.insert(id).inserted, tables.count == 1 else { return }
            previous = app.isIdleTimerDisabled
            app.isIdleTimerDisabled = true
            #if os(iOS)
            if ProcessInfo.processInfo.isiOSAppOnMac {
                macActivity = ProcessInfo.processInfo.beginActivity(
                    options: .idleDisplaySleepDisabled, reason: "Live tabletop game")
            }
            #endif
        } else if tables.remove(id) != nil && tables.isEmpty {
            app.isIdleTimerDisabled = previous
            #if os(iOS)
            if let macActivity {
                ProcessInfo.processInfo.endActivity(macActivity)
                self.macActivity = nil
            }
            #endif
        }
    }
}

/// Apply only to the visible table, including a spectator following a live game.
public struct LiveTableDisplay: ViewModifier {
    private let playing: Bool
    @Environment(\.scenePhase) private var phase
    @State private var id: UUID?

    public static func liveRoom(_ phase: RoomPhase?, _ status: NearbyRoomStatus) -> Bool {
        phase == .playing && (status == .hosting || status == .joined)
    }

    public init(playing: Bool) {
        self.playing = playing
    }

    public func body(content: Content) -> some View {
        let awake = playing && phase == .active
        content
            .onAppear {
                let key = id ?? UUID()
                id = key
                TableIdleTimer.set(key, awake: awake)
            }
            .onChange(of: awake) { _, value in
                if let id { TableIdleTimer.set(id, awake: value) }
            }
            .onDisappear {
                if let id { TableIdleTimer.set(id, awake: false) }
                id = nil
            }
    }
}
