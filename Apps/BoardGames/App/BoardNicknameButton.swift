import PlayTogetherUI
import SwiftUI

struct BoardNicknameButton: View {
    @AppStorage(BoardNickname.storageKey) private var nickname = ""

    var body: some View {
        PlayerNicknameButton(nickname: $nickname, placeholder: Text("棋友"), identifier: "board-nickname")
            .buttonStyle(.borderless)
    }
}
