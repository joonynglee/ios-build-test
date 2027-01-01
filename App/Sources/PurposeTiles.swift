import SwiftUI
import WalletCore

/// 직접 입력에서 바로 누르는 용도 네 개와, 전체를 여는 화살표.
struct PurposeTiles: View {
    @Binding var purpose: String
    let choices: [String]
    let showAll: () -> Void

    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        // 글자가 아주 크면 네 개가 한 줄에 들어가지 않아서 두 개만 둔다.
        let shown = typeSize.isAccessibilitySize ? Array(choices.prefix(2)) : choices
        HStack(spacing: Spacing.near) {
            ForEach(shown, id: \.self) { choice in
                let isOn = isPicked(choice)
                Button {
                    // 한 번 더 누르면 비운다.
                    purpose = isOn ? "" : choice
                } label: {
                    PurposeTile(
                        icon: PurposeIcon(choice), title: choice, isPicked: isOn,
                        iconSize: Size.pickIcon, height: Size.pickTile)
                }
                .buttonStyle(.press)
                .accessibilityAddTraits(isOn ? .isSelected : [])
            }
            Button(action: showAll) {
                Image(systemName: "chevron.right")
                    .font(.system(size: Size.closeIcon, weight: .semibold))
                    .foregroundStyle(Palette.value)
                    .frame(width: Size.morePicks)
                    .frame(minHeight: Size.pickTile)
                    .panelBackground(Radius.tile)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.press)
            .accessibilityLabel("용도 더 보기")
        }
    }

    private func isPicked(_ choice: String) -> Bool {
        choice == purpose || (MealName.matches(choice) && MealName.matches(purpose))
    }
}

/// 그림과 이름이 있는 칸 하나.
private struct PurposeTile: View {
    let icon: PurposeIcon
    let title: String
    let isPicked: Bool
    let iconSize: CGFloat
    let height: CGFloat

    var body: some View {
        VStack(spacing: Spacing.near) {
            IconView(icon: icon, size: iconSize)
            Text(title)
                .typeStyle(.tile)
                .amountFits()
                .foregroundStyle(isPicked ? Palette.text : Palette.value)
                .animation(Motion.pick, value: isPicked)
        }
        .padding(.horizontal, Spacing.tight)
        .frame(maxWidth: .infinity, minHeight: height)
        .panelBackground(Radius.tile, isPicked: isPicked)
        .contentShape(Rectangle())
    }
}

/// 용도 고르기. 그림으로 고르거나 직접 적는다.
struct PurposeGrid: View {
    @Binding var purpose: String

    @State private var draft: String
    @FocusState private var isTyping: Bool
    @Environment(\.dismiss) private var dismiss
    @Environment(\.dynamicTypeSize) private var typeSize

    init(purpose: Binding<String>) {
        _purpose = purpose
        let now = purpose.wrappedValue
        _draft = State(initialValue: MealName.matches(now) ? "식사" : now)
    }

    var body: some View {
        VStack(spacing: 0) {
            TitleBar(title: "용도 고르기")
            ScrollView {
                VStack(spacing: Spacing.sections) {
                    LazyVGrid(
                        columns: Array(
                            repeating: GridItem(.flexible(), spacing: Spacing.cards),
                            count: typeSize.isAccessibilitySize ? 2 : 3), spacing: Spacing.cards
                    ) {
                        ForEach(PurposeIcon.choices, id: \.title) { choice in
                            let isOn = choice.title == draft
                            Button {
                                isTyping = false
                                draft = choice.title
                            } label: {
                                PurposeTile(
                                    icon: choice.icon, title: choice.title, isPicked: isOn,
                                    iconSize: Size.gridIcon, height: Size.gridTile)
                            }
                            .buttonStyle(.press)
                            .accessibilityAddTraits(isOn ? .isSelected : [])
                        }
                    }
                    HStack(spacing: Spacing.near) {
                        TextField(
                            "용도", text: $draft,
                            prompt: Text("목록에 없으면 직접 쓰기").foregroundStyle(Palette.secondaryText)
                        )
                        .typeStyle(.label)
                        .foregroundStyle(Palette.text)
                        .submitLabel(.done)
                        .focused($isTyping)
                        .accessibilityLabel("용도")
                        Image(systemName: "pencil")
                            .font(.system(size: Size.closeIcon, weight: .semibold))
                            .foregroundStyle(Palette.value)
                            .accessibilityHidden(true)
                    }
                    .padding(.horizontal, Spacing.panelSide)
                    .frame(minHeight: Size.field)
                    .background { PanelBackground(shape: Capsule(), look: .field) }
                    .contentShape(Capsule())
                    .onTapGesture { isTyping = true }
                }
                .padding(.top, Spacing.near)
                .padding(.horizontal, Spacing.screen)
                .padding(.bottom, Spacing.box)
            }
            .scrollBounceBehavior(.basedOnSize)
            .scrollDismissesKeyboard(.interactively)
            SaveButton(title: "용도 저장", isReady: !draft.isBlank) {
                purpose = draft
                dismiss()
            }
            .padding(.horizontal, Spacing.screen)
            .padding(.bottom, Spacing.near)
        }
        .background { PageBackground() }
        .statusBar(isOnBrightScene: false)
    }
}

extension WalletModel {
    /// 직접 입력에서 바로 누를 네 개. 최근에 적은 것이 먼저고, 모자라면 자주 쓰는 것으로 채운다.
    /// - Parameter picked: 골라 둔 것이 네 개에 없으면 맨 앞에 넣는다.
    func quickPurposes(hour: Int, picked: String, count: Int = 4) -> [String] {
        let meal = MealName.at(hour: hour)
        let recent = ledger.entries.reversed().lazy
            .filter { $0.transaction.kind == .payment && $0.transaction.origin != .recurring }
            .compactMap(\.purposeLabel)
        var found: [String] = []
        for purpose in Array(recent.prefix(40)) + ["식사", "카페", "장보기", "간식"] {
            let name = MealName.matches(purpose) ? meal : purpose
            if !found.contains(name) { found.append(name) }
            if found.count == count { break }
        }
        let name = MealName.matches(picked) ? meal : picked
        if !name.isBlank, !found.contains(name) { found = [name] + found.prefix(count - 1) }
        return found
    }
}
