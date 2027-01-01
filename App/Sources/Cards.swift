import SwiftUI
import WalletCore

// 물결 카드. 규칙은 docs/design-v2.md 1~3장.

/// 카드 안의 물결 선. 글자가 있는 왼쪽은 더 옅다.
private struct Waves: View, Equatable {
    /// 그림에서 잰 카드의 폭. 다른 폭에서는 옆으로만 늘린다.
    private static let width: CGFloat = 361
    private static let count = 30

    var shift: CGFloat = 0
    var strength: Double = 1

    private static func height(_ x: CGFloat, _ index: Int) -> CGFloat {
        let wave = 40 * sin(0.0165 * x + 2.7)
        let distance = (x - 285) / 85
        let gap = 5.6 - 3.5 * exp(-distance * distance)
        return 96 + wave + CGFloat(index - count / 2) * gap
    }

    var body: some View {
        Canvas { context, size in
            let scale = size.width / Self.width
            for index in 0..<Self.count {
                var line = Path()
                for x in stride(from: CGFloat(-4), through: Self.width + 6, by: 5) {
                    let point = CGPoint(x: x * scale, y: Self.height(x, index) + shift)
                    if line.isEmpty { line.move(to: point) } else { line.addLine(to: point) }
                }
                let opacity = (0.2 + 0.2 * Double(index) / Double(Self.count)) * strength
                let colors = Gradient(stops: [
                    .init(color: .white.opacity(opacity * 0.2), location: 0),
                    .init(color: .white.opacity(opacity * 0.6), location: 0.45),
                    .init(color: .white.opacity(opacity), location: 1),
                ])
                context.stroke(
                    line,
                    with: .linearGradient(
                        colors, startPoint: .zero, endPoint: CGPoint(x: size.width, y: 60)),
                    lineWidth: 0.9)
            }
        }
    }
}

/// 카드 한 장의 바탕.
struct CardSurface: View {
    enum Layer {
        /// 맨 앞, 그 뒤, 내역에서 두 달 전.
        case front, back, far
    }

    var tone = CardTone.cobalt
    var layer = Layer.front

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var fill: LinearGradient {
        switch layer {
        case .front: tone.front
        case .back: tone.back
        case .far: CardTone.far
        }
    }

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: Radius.card, style: .continuous)
        shape
            .fill(fill)
            .overlay {
                if layer == .front {
                    EllipticalGradient(
                        colors: [tone.glow, .clear], center: .bottomTrailing,
                        startRadiusFraction: 0, endRadiusFraction: 0.72)
                }
            }
            .overlay {
                // 금액을 누를 때마다 선을 다시 그리지 않는다.
                Waves(shift: layer == .front ? 0 : -20, strength: layer == .front ? 1 : 0.8)
                    .equatable()
            }
            .clipShape(shape)
            .overlay {
                if layer == .front {
                    shape.strokeBorder(Fill.cardEdge, lineWidth: Size.hairline)
                } else {
                    shape.strokeBorder(Fill.panelEdge, lineWidth: Size.hairline)
                }
            }
            .compositingGroup()
            .shadow(color: Palette.cardShadow, radius: 14, y: 12)
            .animation(
                reduceMotion ? nil : .easeInOut(duration: SceneMetrics.toneChange), value: tone)
            .accessibilityHidden(true)
    }
}

extension View {
    /// 물결 카드의 안쪽 여백과 바탕.
    func waveCard(_ tone: CardTone = .cobalt) -> some View {
        padding(.top, Spacing.cardTop)
            .padding(.bottom, Spacing.cardBottom)
            .padding(.horizontal, Spacing.cardSide)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background { CardSurface(tone: tone) }
    }

    /// 앞 카드 밑으로 들어가는 뒤 카드. 아래쪽의 한 줄만 보인다.
    func backCard(_ tone: CardTone = .cobalt) -> some View {
        padding(.top, Spacing.backTop)
            .padding(.bottom, Spacing.backBottom)
            .padding(.horizontal, Spacing.cardSide)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background {
                CardSurface(tone: tone, layer: .back).padding(.top, -Size.overlap)
            }
    }
}

/// 겹친 카드 두 장. 앞 카드에 가장 중요한 금액, 뒤 카드에 그다음 금액을 둔다.
struct CardStack<Front: View, Back: View>: View {
    @ViewBuilder let front: Front
    @ViewBuilder let back: Back

    var body: some View {
        VStack(spacing: 0) {
            front.zIndex(1)
            back
        }
    }
}

/// 뒤 카드의 한 줄. 이름과 값.
struct BackCardRow<Value: View>: View {
    let title: String
    @ViewBuilder let value: Value

    var body: some View {
        // 한 줄에 다 들어가지 않으면 값을 아랫줄로 내린다.
        ViewThatFits(in: .horizontal) {
            HStack(spacing: Spacing.near) {
                name
                Spacer(minLength: 0)
                value
            }
            VStack(alignment: .leading, spacing: 0) {
                name
                value
            }
        }
        .foregroundStyle(Palette.text)
    }

    private var name: some View {
        Text(title)
            .typeStyle(.cardDetail)
            .foregroundStyle(Palette.backCardText)
    }
}
