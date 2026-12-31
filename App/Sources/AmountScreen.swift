import SwiftUI
import WalletCore

/// 금액을 크게 보여주고 숫자판으로 넣는 화면. 직접 입력과 생활비 정하기가 같이 쓴다.
struct AmountScreen<Details: View>: View {
    let title: String
    /// 금액 위의 말.
    let label: String
    let saveTitle: String
    let companion: Companion
    @Binding var input: AmountInput
    let save: () -> Void
    /// 있으면 오른쪽 위에 "삭제"를 둔다.
    var delete: (() -> Void)?
    /// 다른 통화로 넣었을 때 금액 아래에 둘 말.
    var conversion: Conversion?
    /// 있으면 금액 오른쪽에 통화 버튼을 둔다.
    var pickCurrency: ((Currency) -> Void)?
    /// 금액 말고 다른 것도 다 정했는지.
    var canSave = true
    /// 0도 저장할 수 있는지.
    var allowsZero = false
    @ViewBuilder let details: Details

    @Environment(\.dismiss) private var dismiss
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        GeometryReader { proxy in
            let safeArea = proxy.safeAreaInsets
            let isTight =
                typeSize.isAccessibilitySize
                || proxy.size.height + safeArea.top + safeArea.bottom < SceneMetrics.keypadScreen

            VStack(alignment: .leading, spacing: 0) {
                titleBar
                AmountHeadline(
                    label: label, input: input, style: .hero, longStyle: .longHero,
                    spacing: Spacing.tight, conversion: conversion, pickCurrency: pickCurrency
                )
                .padding(.top, Spacing.underTitleBar)
                .padding(.horizontal, Spacing.screen)
                // 금액, 숫자판, 저장 버튼은 늘 보이고, 글자가 커서 넘치는 가운데만 위아래로 민다.
                ScrollView {
                    details
                        .padding(.top, Spacing.aboveButtons)
                        .padding(.horizontal, Spacing.screen)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
                .scrollBounceBehavior(.basedOnSize)
                .scrollIndicatorsFlash(onAppear: true)
                Keypad(
                    keyHeight: isTight ? Size.smallKey : Size.key, currency: input.currency,
                    press: { input.press($0) })
                saveButton
                    .padding(.top, Spacing.blocks)
                    .padding(.horizontal, Spacing.screen)
            }
            .padding(.top, Spacing.aboveTitleBar(safeAreaTop: safeArea.top))
            .padding(.bottom, Spacing.keypadBottom)
            .ignoresSafeArea()
        }
        // 용도를 적는 시스템 키보드는 숫자판을 밀어 올리지 않고 덮는다.
        .ignoresSafeArea(.keyboard)
        .background(Palette.background)
    }

    private var titleBar: some View {
        Text(title)
            .typeStyle(.rowAmount)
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
                        .foregroundStyle(Palette.text)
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
                            .typeStyle(.button)
                            .amountFits()
                            .foregroundStyle(Palette.delete)
                            .padding(.horizontal, Spacing.near)
                            .frame(minWidth: Size.touch, minHeight: Size.touch)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.horizontal, Spacing.keypadSide)
    }

    private var saveButton: some View {
        SaveButton(
            title: saveTitle, companion: companion, isReady: (input.amount > 0 || allowsZero) && canSave,
            action: save)
    }
}

/// 화면 맨 아래의 저장 버튼.
struct SaveButton: View {
    let title: String
    let companion: Companion
    let isReady: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Text(title)
                .typeStyle(.rowAmount)
                .amountFits()
                .foregroundStyle(isReady ? Palette.onAccent : Palette.caption)
                .frame(maxWidth: .infinity, minHeight: Size.saveButton)
                .background(
                    isReady ? companion.accent : Palette.softSurface,
                    in: RoundedRectangle(cornerRadius: Radius.box, style: .circular))
        }
        .buttonStyle(.plain)
        .disabled(!isReady)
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
