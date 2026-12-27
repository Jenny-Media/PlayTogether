import PlayTogetherKit
import SwiftUI

/// Keep recovery state on the containing screen. A lazy list can skip an
/// initially empty section, including its lifecycle callbacks.
struct CardHostSave {
    private(set) var saved: NearbySavedHost?
    private(set) var issue: NearbyRoomError?

    var needsReview: Bool { saved != nil || issue != nil }
    var canDiscard: Bool {
        if let issue { return issue == .invalidCheckpoint || issue == .incompatibleCheckpoint }
        return saved != nil
    }

    @MainActor mutating func refresh(_ session: CardSession) {
        self = CardHostSave()
        do { saved = try session.savedHost() } catch { failed(error) }
    }

    @MainActor mutating func matches(_ preview: Self, in session: CardSession) -> Bool {
        refresh(session)
        return saved?.id == preview.saved?.id && saved?.revision == preview.saved?.revision
            && issue == preview.issue
    }

    mutating func failed(_ error: Error) {
        issue = error as? NearbyRoomError ?? .checkpointFailed
    }
}

struct CardHostRestore: View {
    let session: CardSession
    @Binding var state: CardHostSave
    let authorizeHost: @MainActor () -> Bool
    let resumed: () -> Void
    let discarded: () -> Void
    @State private var pendingDiscard: CardHostSave?

    var body: some View {
        Section {
            if let saved = state.saved {
                if let game = TableSetup(advertisement: saved.gameID) {
                    Text(game.summary).font(.headline)
                    CardRuleChanges(setup: game)
                }
                Text(verbatim: saved.name + " · " + NearbyService.shortCode(for: saved.id))
                    .font(.subheadline.monospacedDigit())
                if state.issue == nil {
                    Button(saved.phase == .finished ? "查看上次的结果" : "恢复牌局") {
                        let preview = state
                        guard state.matches(preview, in: session),
                              saved.phase != .lobby || authorizeHost() else { return }
                        do {
                            try session.restoreHost(advertise: !CardAccess.isolatedHostFixture)
                            resumed()
                        } catch { state.failed(error) }
                    }
                    .accessibilityIdentifier("resume-host")
                }
            }
            if let issue = state.issue {
                switch issue {
                case .invalidCheckpoint, .incompatibleCheckpoint:
                    Text("无法读取存档。请更新应用再试，或放弃这局牌。")
                case .checkpointExists:
                    Text("这个牌局已在另一个窗口打开。")
                default:
                    Text("暂时无法恢复牌局。请解锁设备并检查本地网络后重试。")
                }
                Button("重试") { state.refresh(session) }
            }
            if state.canDiscard {
                Button("放弃存档", role: .destructive) { pendingDiscard = state }
                    .accessibilityIdentifier("discard-host")
                    .confirmationDialog("放弃后所有牌友都不能再继续这局牌。", isPresented: Binding(
                        get: { pendingDiscard != nil }, set: { if !$0 { pendingDiscard = nil } }
                    ), titleVisibility: .visible, presenting: pendingDiscard) { preview in
                        Button("放弃存档", role: .destructive) {
                            guard state.matches(preview, in: session), state.canDiscard else { return }
                            do {
                                try session.discardSavedHost()
                                state.refresh(session)
                                discarded()
                            } catch { state.failed(error) }
                        }
                        .accessibilityIdentifier("confirm-discard-host")
                        Button("取消", role: .cancel) {}
                    } message: { preview in
                        if let saved = preview.saved, let game = TableSetup(advertisement: saved.gameID) {
                            Text(game.listing)
                        }
                    }
            }
        }
    }
}
