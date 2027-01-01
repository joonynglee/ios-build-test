import SwiftUI

/// 흰 주 버튼 모양.
struct PrimaryLabel: View {
    let title: String
    var height = Size.button
    var style = TypeStyle.rowTitle

    var body: some View {
        Text(title)
            .typeStyle(style)
            .amountFits()
            .foregroundStyle(Palette.onLight)
            .padding(.horizontal, Spacing.button)
            .frame(maxWidth: .infinity, minHeight: height)
            .background(Palette.light, in: Capsule())
            .contentShape(Capsule())
    }
}

/// 회색 보조 버튼 모양.
struct SecondaryLabel: View {
    let title: String
    /// `false`면 글자 폭에 맞춘다.
    var isWide = true
    var height = Size.button

    var body: some View {
        Text(title)
            .typeStyle(height > Size.button ? .rowAmount : .rowTitle)
            .amountFits()
            .foregroundStyle(Palette.text)
            .padding(.horizontal, isWide ? Spacing.button : Spacing.sheetInside)
            .frame(maxWidth: isWide ? .infinity : nil, minHeight: height)
            .background { PanelBackground(shape: Capsule(), look: .button) }
            .contentShape(Capsule())
    }
}

/// 화면 맨 아래의 저장 버튼.
struct SaveButton: View {
    let title: String
    let isReady: Bool
    /// 눌러서 일하는 중이면 글자 앞에 도는 표시를 둔다. 그동안 `isReady`는 `false`로 넘긴다.
    var isWorking = false
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: Spacing.near) {
                if isWorking { ProgressView().tint(Palette.disabled) }
                Text(title)
                    .typeStyle(.rowAmount)
                    .amountFits()
                    .contentTransition(.opacity)
            }
            .foregroundStyle(isReady ? Palette.onLight : Palette.disabled)
            .padding(.horizontal, Spacing.button)
            .frame(maxWidth: .infinity, minHeight: Size.bigButton)
            .background(isReady ? Palette.light : Palette.buttonOff, in: Capsule())
            .contentShape(Capsule())
            // 금액을 넣으면 회색에서 흰색으로 서서히 켜진다.
            .animation(Motion.pick, value: isReady)
            .animation(Motion.pick, value: isWorking)
        }
        .buttonStyle(.press)
        .disabled(!isReady)
    }
}
