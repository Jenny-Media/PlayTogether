import CardKit
import PlayTogetherKit
import PlayTogetherUI
import SwiftUI

/// Only a confirmed lobby snapshot can take this path. Discovery, invitation
/// review and connection recovery stay in NearbyLobby.
struct PadCardLobby<Review: View>: View {
    let session: CardSession
    let snapshot: RoomSnapshot<CardPosition>
    let setup: TableSetup
    let names: [String]
    let pad: PadTableLayout
    let authorize: @MainActor () -> Bool
    let edit: () -> Void
    let rules: () -> Void
    @ViewBuilder let review: () -> Review
    @State private var failed = false
    @State private var enlarged = false

    private var seated: Int {
        snapshot.seats.filter { $0.status != .open && $0.status != .disconnected }.count
    }
    private var canStart: Bool {
        session.status == .hosting && snapshot.ruleReview == nil && seated == snapshot.seats.count
    }
    private var invitation: URL? {
        session.isHost ? URL(string: CardInvite.url(for: snapshot.roomID)) : nil
    }
    private var places: TableSeats {
        TableSeats(count: snapshot.seats.count, viewer: snapshot.viewer, flankPair: true)
    }

    var body: some View {
        let wide = pad.landscape && pad.width >= 840
        let layout = wide ? AnyLayout(HStackLayout(spacing: 38)) : AnyLayout(VStackLayout(spacing: 30))
        let tableWidth = wide ? pad.width * 0.58 : min(pad.width, 900)
        ScrollView {
            VStack(spacing: wide ? 20 : 30) {
                VStack(spacing: 9) {
                    HStack(spacing: 9) {
                        Image(systemName: "suit.spade.fill").foregroundStyle(Color.tableGold).accessibilityHidden(true)
                        Text(verbatim: setup.game.name)
                    }
                    .font(.largeTitle.bold())
                    HStack(spacing: 8) {
                        Text("已入座 \(seated)/\(snapshot.seats.count)")
                        if setup.rules == .standard {
                            Text(verbatim: "·").accessibilityHidden(true)
                            Text("标准规则")
                        }
                    }
                    .font(.headline).foregroundStyle(.white.opacity(0.82))
                    if setup.people < setup.seats { Text(setup.summary) }
                }
                layout {
                    table(width: tableWidth, wide: wide)
                    controls
                        .frame(maxWidth: wide ? .infinity : 670)
                }
                .frame(width: pad.width)
            }
            .multilineTextAlignment(.center)
            .frame(maxWidth: .infinity, minHeight: pad.size.height - 48)
            .padding(.vertical, 24)
        }
        .scrollBounceBehavior(.basedOnSize)
        .foregroundStyle(.white)
        .tint(.mint)
        .background { TableFelt() }
        .preferredColorScheme(.dark)
        .toolbarBackground(.hidden, for: .navigationBar)
        .onChange(of: snapshot.revision) { failed = false }
        .sheet(isPresented: $enlarged) {
            if let invitation {
                NavigationStack {
                    InvitationQRCode(url: invitation, labels: cardLobbyLabel)
                        .padding(24)
                        .navigationTitle(NearbyService.shortCode(for: snapshot.roomID))
                        .toolbar {
                            ToolbarItem(placement: .confirmationAction) {
                                Button("关闭") { enlarged = false }
                            }
                        }
                }
            }
        }
    }

    private func table(width: CGFloat, wide: Bool) -> some View {
        let height = min(pad.size.height * (wide ? 0.78 : 0.52), width * (wide ? 1.04 : 0.85))
        let qr = min(width * 0.39, height * (places.top.isEmpty ? 0.53 : 0.42))
        return VStack(spacing: 16) {
            if !places.top.isEmpty {
                HStack(spacing: 12) {
                    ForEach(places.top, id: \.self) { seat($0) }
                }
            }
            HStack(spacing: 10) {
                column(places.left)
                VStack(spacing: 10) {
                    if let invitation {
                        Text("扫码加入").font(.headline)
                        Button { enlarged = true } label: {
                            InvitationQRCode(url: invitation, labels: cardLobbyLabel)
                                .frame(width: qr, height: qr)
                                .clipShape(RoundedRectangle(cornerRadius: 14))
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel(Text(cardLobbyLabel(.qrCode)))
                        .accessibilityIdentifier("card-enlarge-qr")
                        Text(verbatim: NearbyService.shortCode(for: snapshot.roomID))
                            .font(.largeTitle.bold().monospaced()).tracking(4)
                            .textSelection(.enabled)
                            .speechSpellsOutCharacters()
                            .accessibilityIdentifier("nearby-room-code")
                    } else if session.isHost {
                        Label(cardLobbyLabel(.qrFailed), systemImage: "exclamationmark.triangle")
                    } else {
                        Image(systemName: "suit.spade.fill").font(.largeTitle).foregroundStyle(Color.tableGold)
                        Text(cardLobbyLabel(.roomCode(NearbyService.shortCode(for: snapshot.roomID))))
                            .font(.title2.monospaced().bold())
                        Text(cardLobbyLabel(.waitingForHost)).font(.headline)
                        Text(setup.overview).font(.subheadline).foregroundStyle(.white.opacity(0.82))
                            .fixedSize(horizontal: false, vertical: true).padding(.top, 8)
                    }
                }
                .frame(width: max(qr, width * 0.4))
                column(places.right)
            }
            .frame(maxHeight: .infinity)
            seat(places.bottom)
        }
        .padding(.horizontal, 22).padding(.vertical, 30)
        .frame(width: width).frame(minHeight: height)
        .background { PadTableRail(active: session.isHost) }
    }

    private func column(_ ids: [Int]) -> some View {
        VStack(spacing: 28) {
            ForEach(ids, id: \.self) { seat($0) }
        }
        .frame(maxWidth: .infinity)
    }

    @ViewBuilder private func seat(_ id: Int) -> some View {
        if let seat = snapshot.seats.first(where: { $0.id == id }) {
            let empty = seat.status == .open
            VStack(spacing: 7) {
                if empty {
                    Image(systemName: "person")
                        .font(.title2)
                        .frame(width: 52, height: 64)
                        .overlay(RoundedRectangle(cornerRadius: 10)
                            .stroke(.white.opacity(0.48), style: StrokeStyle(lineWidth: 1, dash: [5, 4])))
                        .accessibilityHidden(true)
                    Text(cardLobbyLabel(.emptySeat)).foregroundStyle(.white.opacity(0.8))
                } else {
                    HStack(spacing: 6) {
                        if seat.status == .host {
                            Image(systemName: "crown.fill").foregroundStyle(Color.tableGold).accessibilityLabel("房主")
                        }
                        Text(verbatim: names.indices.contains(id) ? names[id] : seat.name ?? "")
                            .font(.headline).lineLimit(2).truncationMode(.middle)
                        if snapshot.viewer == id {
                            Text(cardLobbyLabel(.you)).font(.subheadline.bold()).foregroundStyle(Color.tableGold)
                                .padding(.horizontal, 9).padding(.vertical, 4)
                                .background(Color.tableGold.opacity(0.12), in: Capsule())
                        }
                    }
                    if seat.status == .disconnected { Text(cardLobbyLabel(.offline)).foregroundStyle(Color.playWarning) }
                }
            }
            .accessibilityElement(children: .combine)
            .accessibilityIdentifier("card-lobby-seat-\(id)")
        }
    }

    private var controls: some View {
        VStack(spacing: 20) {
            review()
            VStack(spacing: 0) {
                if session.hostRoom?.canConfigureFixedLobby == true {
                    row("更换玩法与人数", icon: "slider.horizontal.3", action: edit)
                        .accessibilityIdentifier("card-edit-room")
                    Divider().overlay(.white.opacity(0.15))
                }
                row("查看玩法与计分", icon: "book", action: rules)
                    .accessibilityIdentifier("card-lobby-rules")
            }
            .padding(.horizontal, 20)
            .background(.white.opacity(0.055), in: RoundedRectangle(cornerRadius: 20))
            .overlay(RoundedRectangle(cornerRadius: 20).stroke(.white.opacity(0.14)))
            if session.isHost {
                if seated < snapshot.seats.count {
                    Text("等待牌友加入").foregroundStyle(.white.opacity(0.78))
                }
                if failed { Text(cardLobbyLabel(.startFailed)).foregroundStyle(Color.playWarning) }
                if let invitation {
                    ShareLink(item: invitation) {
                        Label(cardLobbyLabel(.share), systemImage: "square.and.arrow.up")
                            .font(.headline).frame(maxWidth: .infinity, minHeight: 56)
                            .background(.white.opacity(0.14), in: RoundedRectangle(cornerRadius: 16))
                    }
                    .buttonStyle(.plain)
                }
                Button {
                    guard authorize() else { return }
                    do { try session.start() } catch { failed = true }
                } label: {
                    Text(cardLobbyLabel(.start)).font(.headline).frame(maxWidth: .infinity, minHeight: 56)
                        .foregroundStyle(canStart ? Color(red: 0.02, green: 0.17, blue: 0.16) : .white.opacity(0.68))
                        .background(canStart ? Color.tableGold : .white.opacity(0.09), in: RoundedRectangle(cornerRadius: 16))
                }
                .buttonStyle(.plain)
                .disabled(!canStart)
                .accessibilityIdentifier("nearby-start")
            }
        }
    }

    private func row(_ title: LocalizedStringKey, icon: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 14) {
                Image(systemName: icon).foregroundStyle(.mint).frame(width: 24).accessibilityHidden(true)
                Text(title).font(.headline)
                Spacer()
                Image(systemName: "chevron.right").foregroundStyle(.white.opacity(0.52)).accessibilityHidden(true)
            }
            .padding(.vertical, 18).contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}
