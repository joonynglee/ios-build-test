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
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            if isReady {
                PrimaryLabel(title: title, height: Size.bigButton, style: .rowAmount)
            } else {
                Text(title)
                    .typeStyle(.rowAmount)
                    .amountFits()
                    .foregroundStyle(Palette.disabled)
                    .padding(.horizontal, Spacing.button)
                    .frame(maxWidth: .infinity, minHeight: Size.bigButton)
                    .background { PanelBackground(shape: Capsule(), look: .buttonOff) }
            }
        }
        .buttonStyle(OwnColorButtonStyle())
        .disabled(!isReady)
    }
}

/// 막힌 버튼의 색을 직접 정할 때 쓴다. `.plain`은 막힌 버튼을 한 번 더 흐리게 해서 거의 안 보인다.
struct OwnColorButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label.opacity(configuration.isPressed ? 0.6 : 1)
    }
}
