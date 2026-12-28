import SwiftUI

public struct PlayerNicknameButton: View {
    @Binding private var nickname: String
    private let placeholder: Text
    private let identifier: String
    private let inForm: Bool
    @State private var editing = false
    @Environment(\.locale) private var locale

    public init(nickname: Binding<String>, placeholder: Text, identifier: String, inForm: Bool = false) {
        _nickname = nickname
        self.placeholder = placeholder
        self.inForm = inForm
        self.identifier = identifier
    }

    public var body: some View {
        let name = PlayerNickname.roomName(nickname)
        let label = name.isEmpty ? placeholder : Text(verbatim: name)
        Button {
            editing = true
        } label: {
            HStack(spacing: 5) {
                Image(systemName: "person.circle").font(.title3)
                label.lineLimit(1).truncationMode(.tail)
                if inForm {
                    Spacer()
                    Image(systemName: "pencil").foregroundStyle(.secondary)
                }
            }
            .font(.subheadline.weight(.medium))
            .frame(minWidth: 44, minHeight: 44)
            .contentShape(Rectangle())
        }
        .accessibilityLabel("我的昵称")
        .accessibilityValue(label)
        .accessibilityHint("更改附近联机时使用的昵称")
        .accessibilityIdentifier(identifier)
        #if os(visionOS)
        .preference(key: GameEditorPresentedKey.self, value: editing)
        #endif
        .sheet(isPresented: $editing) {
            PlayerNicknameEditor(nickname: $nickname, language: GameLanguage(rawValue: locale.identifier) ?? .current,
                                 identifier: identifier)
        }
        .onOpenURL { _ in editing = false }
    }
}

public struct PlayerNicknameEditor: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.dynamicTypeSize) private var textSize
    @Binding private var nickname: String
    @State private var draft: String
    @State private var suggestions: [String] = []
    @State private var page = 0
    @FocusState private var typing: Bool
    private let pool: PlayerNickname.Suggestions

    private let identifier: String

    public init(nickname: Binding<String>, language: GameLanguage, identifier: String) {
        self.identifier = identifier
        _nickname = nickname
        _draft = State(initialValue: nickname.wrappedValue)
        pool = PlayerNickname.Suggestions(language: language)
    }

    public var body: some View {
        let candidate = PlayerNickname.Draft(draft, stored: nickname)
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    entry(candidate)
                    VStack(spacing: 6) {
                        HStack {
                            Text("随机昵称").font(.headline).accessibilityAddTraits(.isHeader)
                            Spacer()
                            Button(action: refresh) {
                                Label("换一批", systemImage: "shuffle")
                                    .font(.subheadline.weight(.medium))
                                    .frame(minHeight: 44)
                            }
                            .accessibilityIdentifier("\(identifier)-random")
                        }
                        choices(suggestions, selected: candidate.name, group: "suggestion")
                    }
                    VStack(spacing: 6) {
                        HStack {
                            Text("家庭称呼").font(.headline).accessibilityAddTraits(.isHeader)
                            Spacer()
                            if pool.pageCount > 1 { nextPage }
                        }
                        .frame(minHeight: 44)
                        choices(pool.familyPage(page), selected: candidate.name, group: "family")
                    }
                }
                .frame(maxWidth: 520)
                .padding(18)
                .frame(maxWidth: .infinity)
            }
            .scrollBounceBehavior(.basedOnSize)
            #if !os(visionOS)
            .scrollDismissesKeyboard(.interactively)
            #endif
            .background(Color(uiColor: .systemGroupedBackground).ignoresSafeArea())
            .navigationTitle("更改昵称")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("取消") { dismiss() }
                        .accessibilityIdentifier("\(identifier)-cancel")
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("保存", action: save)
                        .disabled(candidate.problem != nil)
                        .accessibilityIdentifier("\(identifier)-save")
                }
            }
            .onAppear {
                if suggestions.isEmpty { refresh() }
            }
        }
        .presentationDetents([.large])
    }

    private func entry(_ candidate: PlayerNickname.Draft) -> some View {
        let shape = RoundedRectangle(cornerRadius: 16)
        return VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 10) {
                Image(systemName: "person.circle").font(.title3).foregroundStyle(.secondary).accessibilityHidden(true)
                TextField("输入昵称", text: $draft)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .focused($typing)
                    .submitLabel(.done)
                    .onSubmit(save)
                    .accessibilityIdentifier("\(identifier)-input")
                HStack(spacing: 4) {
                    Text(verbatim: String(candidate.name.count))
                    if candidate.isLegacy {
                        Text("原昵称")
                    } else {
                        Text(verbatim: "/ \(PlayerNickname.limit)")
                    }
                }
                .monospacedDigit()
                .font(.caption)
                .foregroundStyle(.secondary)
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 12)
            .frame(minHeight: 52)
            .background(Color(uiColor: .secondarySystemGroupedBackground), in: shape)
            .overlay {
                if candidate.problem != nil {
                    shape.strokeBorder(.red, lineWidth: 1.5)
                } else if typing {
                    shape.strokeBorder(.tint, lineWidth: 1.5)
                }
            }
            message(candidate)
                .font(.footnote)
                .foregroundStyle(candidate.problem == nil ? Color.secondary : Color.red)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityIdentifier("\(identifier)-feedback")
        }
    }

    private func message(_ candidate: PlayerNickname.Draft) -> Text {
        switch candidate.problem {
        case .empty: Text("请填写昵称")
        case .tooManyCharacters: Text("新昵称最多 12 个字符")
        case .tooManyBytes: Text("昵称包含过多复杂字符，请减少表情符号")
        case nil where candidate.isLegacy: Text("可保留原昵称。新昵称最多 12 个字符。")
        case nil: Text("创建房间或首次入座时使用新昵称。返回预留座位时仍用原昵称。")
        }
    }

    private var nextPage: some View {
        let position = Text(verbatim: "\(page + 1) / \(pool.pageCount)")
        return Button {
            page = (page + 1) % pool.pageCount
        } label: {
            HStack(spacing: 5) {
                position.monospacedDigit()
                Image(systemName: "chevron.forward").font(.caption.bold())
            }
            .font(.subheadline.weight(.medium))
            .frame(minWidth: 44, minHeight: 44)
        }
        .accessibilityLabel("下一组家庭称呼")
        .accessibilityValue(position)
        .accessibilityIdentifier("\(identifier)-family-next")
    }

    private func choices(_ names: [String], selected: String, group: String) -> some View {
        let count = textSize.isAccessibilitySize ? 1 : textSize >= .xxLarge ? 2 : pool.columns
        let columns = Array(repeating: GridItem(.flexible(), spacing: 8), count: count)
        let shape = RoundedRectangle(cornerRadius: 12)
        return LazyVGrid(columns: columns, spacing: 8) {
            ForEach(names, id: \.self) { name in
                let chosen = name == selected
                Button {
                    draft = name
                    typing = false
                } label: {
                    HStack(spacing: 3) {
                        Text(verbatim: name).font(.subheadline.weight(chosen ? .semibold : .regular))
                        if chosen { Image(systemName: "checkmark").font(.caption2.bold()).accessibilityHidden(true) }
                    }
                    .minimumScaleFactor(0.8)
                    .padding(.horizontal, 4)
                    .padding(.vertical, 6)
                    .frame(maxWidth: .infinity, minHeight: 44)
                    .background(Color(uiColor: .secondarySystemGroupedBackground), in: shape)
                    .overlay {
                        if chosen { shape.fill(.tint.opacity(0.1)).strokeBorder(.tint, lineWidth: 1.5) }
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(chosen ? .isSelected : [])
                .accessibilityIdentifier("\(identifier)-\(group)-\(name)")
            }
        }
    }

    private func refresh() {
        suggestions = pool.batch(stored: nickname, draft: draft, previous: suggestions)
    }

    private func save() {
        guard let name = PlayerNickname.Draft(draft, stored: nickname).valueToSave else { return }
        nickname = name
        dismiss()
    }
}
