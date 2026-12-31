import SwiftUI

/// 연한 면의 보조 버튼 모양.
struct SecondaryLabel: View {
    let title: String
    /// `false`면 글자 폭에 맞춘다.
    var isWide = true
    var height = Size.homeButton

    var body: some View {
        Text(title)
            .typeStyle(.button)
            .amountFits()
            .foregroundStyle(Palette.text)
            .padding(.horizontal, isWide ? Spacing.near : Spacing.sheetInside)
            .frame(maxWidth: isWide ? .infinity : nil, minHeight: height)
            .background(
                Palette.softSurface,
                in: RoundedRectangle(cornerRadius: Radius.box, style: .circular))
            .contentShape(Rectangle())
    }
}

/// 막힌 버튼의 색을 직접 정할 때 쓴다. `.plain`은 막힌 버튼을 한 번 더 흐리게 해서 거의 안 보인다.
struct OwnColorButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label.opacity(configuration.isPressed ? 0.5 : 1)
    }
}
