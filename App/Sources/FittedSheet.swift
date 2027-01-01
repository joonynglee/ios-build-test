import SwiftUI

extension View {
    /// 아래에서 올라오는 시트. 화면 절반까지 올라오고, 내용이 더 길면 안에서 민다. 다른 화면을 여는 것보다 뒤에 붙인다.
    ///
    /// 디자인은 내용만큼만 올라온다. 하지만 iOS 27.2 시뮬레이터에서는 연 뒤에 `presentationDetents`의 높이를 바꿔도
    /// 처음 높이에 머문다. 잰 높이(314)는 맞았고, `selection`, 1초 뒤에 바꾸기, 배경 빼기, 여러 높이 넘기기가 모두 같았다.
    /// - Parameter isTall: 내용이 절반보다 길면 조금 더 올린다.
    func fittedSheet(isTall: Bool = false) -> some View { modifier(FittedSheet(isTall: isTall)) }
}

private struct FittedSheet: ViewModifier {
    let isTall: Bool

    func body(content: Content) -> some View {
        ScrollView {
            content
                .padding(.top, Spacing.sheetInside)
                .padding(.horizontal, Spacing.screen)
                .padding(.bottom, Spacing.box)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
        .scrollBounceBehavior(.basedOnSize)
        .presentationDetents([isTall ? .fraction(Size.tallSheet) : .medium])
        .presentationCornerRadius(Radius.sheet)
        .presentationBackground(Palette.sheet)
        .environment(\.isOnSheet, true)
        .preferredColorScheme(.dark)
    }
}
