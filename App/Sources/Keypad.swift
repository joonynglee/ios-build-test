import SwiftUI
import WalletCore

/// 금액을 넣는 숫자판. 시스템 키보드를 쓰지 않는 이유는 docs/design.md 6장.
struct Keypad: View {
    var keyHeight = Size.key
    /// 달러와 위안은 "00" 자리에 "."이 온다.
    let currency: Currency
    let press: (AmountInput.Key) -> Void

    private var rows: [[AmountInput.Key]] {
        [
            [.digit(1), .digit(2), .digit(3)],
            [.digit(4), .digit(5), .digit(6)],
            [.digit(7), .digit(8), .digit(9)],
            [currency.decimals > 0 ? .point : .doubleZero, .digit(0), .delete],
        ]
    }

    var body: some View {
        VStack(spacing: 0) {
            ForEach(rows, id: \.self) { row in
                HStack(spacing: 0) {
                    ForEach(row, id: \.self) { key in
                        Button { press(key) } label: { KeyLabel(key: key) }
                            .buttonStyle(KeyStyle(height: keyHeight))
                            // 지우기만 누르고 있으면 계속 지운다.
                            .buttonRepeatBehavior(key == .delete ? .enabled : .disabled)
                    }
                }
            }
        }
        .padding(.horizontal, Spacing.keypadSide)
        // 더 커지면 한 칸에 들어가지 않는다.
        .dynamicTypeSize(...DynamicTypeSize.accessibility2)
    }
}

private struct KeyLabel: View {
    let key: AmountInput.Key

    var body: some View {
        switch key {
        case .digit(let digit): Text(verbatim: "\(digit)").typeStyle(.key)
        case .doubleZero: Text(verbatim: "00").typeStyle(.key)
        case .point: Text(verbatim: ".").typeStyle(.key).accessibilityLabel("소수점")
        case .delete:
            Image(systemName: "delete.left")
                .typeStyle(.keyIcon)
                .accessibilityLabel("지우기")
        }
    }
}

private struct KeyStyle: ButtonStyle {
    let height: CGFloat

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .foregroundStyle(Palette.text)
            .frame(maxWidth: .infinity)
            .frame(height: height)
            .background(
                configuration.isPressed ? Palette.softSurface : .clear,
                in: RoundedRectangle(cornerRadius: Radius.box, style: .circular))
            .contentShape(Rectangle())
    }
}
