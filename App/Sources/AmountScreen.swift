import SwiftUI
import WalletCore

/// 금액을 크게 보여주고 숫자판으로 넣는 화면. 직접 입력과 생활비 정하기가 같이 쓴다.
struct AmountScreen<Details: View>: View {
    let title: String
    /// 금액 위의 말.
    let label: String
    let saveTitle: String
    /// 카드 오른쪽의 그림.
    var icon: PurposeIcon?
    @Binding var input: AmountInput
    let save: () -> Void
    /// 있으면 오른쪽 위에 "삭제"를 둔다.
    var delete: (() -> Void)?
    /// 다른 통화로 넣었을 때 금액 아래에 둘 말.
    var conversion: Conversion?
    /// 금액 말고 다른 것도 다 정했는지.
    var canSave = true
    /// 0도 저장할 수 있는지.
    var allowsZero = false
    /// 카드와 숫자판 사이에 들어갈 것의 높이. 남는 자리는 숫자판이 쓴다.
    let detailsHeight: CGFloat
    @ViewBuilder let details: Details

    /// 더 길게 넣을 수 없어서 무시한 횟수.
    @State private var refusals = 0
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        GeometryReader { proxy in
            let safeArea = proxy.safeAreaInsets
            let screen = proxy.size.height + safeArea.top + safeArea.bottom
            let top = Spacing.aboveTitleBar(safeAreaTop: safeArea.top)
            let isTight = typeSize.isAccessibilitySize || screen < SceneMetrics.keypadScreen

            VStack(alignment: .leading, spacing: 0) {
                TitleBar(title: title, delete: delete)
                AmountHeadline(
                    label: label, input: input, conversion: conversion, refusals: refusals,
                    icon: icon
                )
                .waveCard()
                .padding(.top, Spacing.near)
                .padding(.horizontal, Spacing.screen)
                // 금액, 숫자판, 저장 버튼은 늘 보이고, 글자가 커서 넘치는 가운데만 위아래로 민다.
                ScrollView {
                    details
                        .padding(.top, Spacing.blocks)
                        .padding(.horizontal, Spacing.screen)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
                .scrollBounceBehavior(.basedOnSize)
                .scrollIndicatorsFlash(onAppear: true)
                Keypad(
                    keyHeight: isTight ? Size.smallKey : keyHeight(screen: screen, top: top),
                    currency: input.currency
                ) { key in
                    if input.refuses(key) { refusals += 1 } else { input.press(key) }
                }
                SaveButton(
                    title: saveTitle, isReady: (input.amount > 0 || allowsZero) && canSave,
                    action: save
                )
                .padding(.top, Spacing.near)
                .padding(.horizontal, Spacing.screen)
            }
            .padding(.top, top)
            .padding(.bottom, Spacing.keypadBottom)
            .ignoresSafeArea()
        }
        // 용도를 적는 시스템 키보드는 숫자판을 밀어 올리지 않고 덮는다.
        .ignoresSafeArea(.keyboard)
        .background { PageBackground() }
        // 시트에서 연 화면도 바탕은 시트가 아니다.
        .environment(\.isOnSheet, false)
        .statusBar(isOnBrightScene: false)
    }

    /// 화면에서 정해진 것을 뺀 자리를 네 줄이 나눠 쓴다. 숫자를 누르는 동안에는 바뀌지 않는다.
    private func keyHeight(screen: CGFloat, top: CGFloat) -> CGFloat {
        let card = Size.headlineCard + (conversion == nil ? 0 : Size.conversion)
        let fixed =
            top + Size.touch + Spacing.near + card + Spacing.blocks + detailsHeight
            + Spacing.near * 2 + Size.bigButton + Spacing.keypadBottom
        return min(
            max((screen - fixed) / 4, Size.keyRange.lowerBound), Size.keyRange.upperBound)
    }
}

/// 가운데 제목과 왼쪽의 닫기. 화면을 통째로 덮는 곳에서 쓴다.
struct TitleBar: View {
    let title: String
    /// 있으면 오른쪽에 "삭제"를 둔다.
    var delete: (() -> Void)?

    @Environment(\.dismiss) private var dismiss

    var body: some View {
        Text(title)
            .typeStyle(.bar)
            .amountFits()
            .foregroundStyle(Palette.text)
            .accessibilityAddTraits(.isHeader)
            .padding(.horizontal, Size.touch)
            .frame(maxWidth: .infinity, minHeight: Size.touch)
            .overlay(alignment: .leading) {
                Button {
                    dismiss()
                } label: {
                    Image(systemName: "xmark")
                        .font(.system(size: Size.closeIcon, weight: .semibold))
                        .foregroundStyle(Palette.backCardText)
                        .frame(width: Size.touch, height: Size.touch)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("닫기")
            }
            .overlay(alignment: .trailing) {
                if let delete {
                    Button(action: delete) {
                        Text("삭제")
                            .typeStyle(.rowTitle)
                            .amountFits()
                            .foregroundStyle(Palette.delete)
                            .padding(.horizontal, Spacing.near)
                            .frame(minWidth: Size.touch, minHeight: Size.touch)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.horizontal, Spacing.near)
    }
}

extension View {
    /// 저장하지 못했다고 알린다. 넣은 내용은 화면에 그대로 남는다.
    func saveFailedAlert(isPresented: Binding<Bool>) -> some View {
        alert("저장하지 못했어요", isPresented: isPresented) {
            Button("확인") {}
        } message: {
            Text("아이폰의 저장 공간이 남아 있는지 확인하고 다시 눌러 주세요.")
        }
    }
}
