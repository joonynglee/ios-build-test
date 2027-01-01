import SwiftUI

/// 금액. 숫자 뒤의 "엔"은 작고 조금 흐리다. "55,420엔 남음"처럼 뒤에 말이 붙어도 된다.
struct Amount: View {
    private let text: String
    private let number: String
    private let unit: String
    private let style: TypeStyle
    private let color: Color
    private let isOver: Bool

    @ScaledMetric private var size: CGFloat
    @ScaledMetric private var line: CGFloat
    @Environment(\.legibilityWeight) private var legibilityWeight

    /// - Parameter isOver: 뒤에 흰 알약으로 "초과"를 붙인다.
    init(_ text: String, style: TypeStyle, color: Color = Palette.text, isOver: Bool = false) {
        self.text = text
        self.style = style
        self.color = color
        self.isOver = isOver
        let end = text.lastIndex { $0.isNumber || $0 == "." }.map { text.index(after: $0) }
        number = String(text[..<(end ?? text.startIndex)])
        unit = String(text[(end ?? text.startIndex)...])
        _size = ScaledMetric(wrappedValue: style.size, relativeTo: style.relativeTo)
        _line = ScaledMetric(wrappedValue: style.line, relativeTo: style.relativeTo)
    }

    /// 큰 금액에서는 단위가 숫자의 절반이다.
    private var isBig: Bool { style.size >= 40 }

    var body: some View {
        HStack(spacing: Spacing.near) {
            words
                .amountFits()
                // 금액이 길어서 글자가 줄어도 높이는 그대로 둔다. 안 그러면 누르는 도중에 카드가 움찔한다.
                .frame(minHeight: max(line, size * AppFont.lineRatio))
                // Manrope는 위아래 빈자리가 넓어서, 큰 금액은 정한 줄 높이보다 커진 만큼 줄인다.
                .padding(.vertical, min(0, (line - size * AppFont.lineRatio) / 2))
            if isOver {
                OverLabel(isSmall: !isBig)
                    .transition(.scale(scale: 0.85, anchor: .leading).combined(with: .opacity))
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(isOver ? "\(text) 초과" : text)
    }

    private var words: Text {
        let weight = legibilityWeight == .bold ? style.weight.heavier : style.weight
        let digits = Text(verbatim: number)
            .font(AppFont.font(size, weight))
            .tracking(size * style.tracking)
            .foregroundStyle(color)
        let name = Text(verbatim: unit)
            .font(AppFont.font(size * (isBig ? 0.52 : 0.84), .medium))
            .foregroundStyle(color.opacity(0.82))
        guard isBig else { return Text("\(digits)\(name)") }
        // 큰 금액은 숫자와 단위 사이를 글자 크기의 1/15만큼 띄운다.
        let gap = Text(verbatim: "\u{2005}").font(AppFont.font(size * 0.28, .medium))
        return Text("\(digits)\(gap)\(name)")
    }
}

/// 흰 알약 안의 빨간 "초과".
struct OverLabel: View {
    var isSmall = false

    var body: some View {
        Text("초과")
            .typeStyle(isSmall ? .smallOver : .over)
            .lineLimit(1)
            .fixedSize()
            .foregroundStyle(Palette.over)
            .padding(.horizontal, Spacing.cards)
            .background(.white, in: Capsule())
    }
}
