import SwiftUI
import WalletCore

/// 사기 전에 확인. 가격을 누르는 동안 샀을 때의 모습을 바로 보여준다. 아무것도 기록하지 않는다.
struct BeforeBuyView: View {
    let model: WalletModel
    let player: ScenePlayer
    @State var input: AmountInput
    /// "생활비 정하기"를 눌렀다. 이 화면은 스스로 닫는다.
    let setBudget: () -> Void

    /// 더 길게 넣을 수 없어서 무시한 횟수.
    @State private var refusals = 0
    @Environment(\.dismiss) private var dismiss
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        GeometryReader { proxy in
            let safeArea = proxy.safeAreaInsets
            let screen = proxy.size.height + safeArea.top + safeArea.bottom
            let layout = model.companion.scene
            let bubbleTop = SceneMetrics.bubbleTop(layout.bubbleTop, safeAreaTop: safeArea.top)
            let isTight = typeSize.isAccessibilitySize || screen < SceneMetrics.keypadScreen
            // 자리가 모자라면 캐릭터가 말풍선 바로 밑에 올 때까지 장면과 카드를 함께 올린다.
            let lift =
                isTight ? SceneMetrics.maxLift(bubbleTop: bubbleTop, shift: layout.shift) : 0
            let cardTop = layout.cardTop - lift

            ZStack(alignment: .top) {
                SceneView(
                    player: player, height: layout.height - lift, bubbleTop: bubbleTop,
                    lift: layout.shift + lift, hidesSign: true
                )
                .overlay(alignment: .topLeading) {
                    SceneButton("닫기", systemImage: "xmark", top: bubbleTop) { dismiss() }
                }
                VStack(spacing: Spacing.near) {
                    // 숫자판은 늘 보이고, 글자가 커서 넘치는 카드만 위아래로 민다.
                    ScrollView {
                        cards
                            .padding(.horizontal, Spacing.screen)
                            .glides(Motion.number, value: model.preview(price: input.money))
                    }
                    .scrollBounceBehavior(.basedOnSize)
                    .scrollClipDisabled(!isTight)
                    .scrollIndicatorsFlash(onAppear: true)
                    Keypad(
                        keyHeight: isTight ? Size.smallKey : keyHeight(screen: screen, cardTop),
                        currency: input.currency
                    ) { key in
                        if input.refuses(key) { refusals += 1 } else { input.press(key) }
                    }
                }
                .padding(.top, cardTop)
                .padding(.bottom, Spacing.keypadBottom)
            }
            .ignoresSafeArea()
        }
        .background { PageBackground() }
        .statusBar(isOnBrightScene: model.companion.isSceneBright(player.shape))
        .task(id: rateRequest) {
            if let rateRequest { await model.receiveRate(rateRequest) }
        }
        // 금액은 바로 바뀌고, 캐릭터는 손을 잠깐 멈췄을 때 따라온다.
        .onChange(of: model.preview(price: input.money), initial: true) {
            player.show(
                model.shapeAfterBuying(price: input.money), after: SceneMotion.keypadWait)
        }
    }

    /// 카드 밑에 남은 자리를 숫자판 네 줄이 나눠 쓴다. 숫자를 누르는 동안에는 바뀌지 않는다.
    private func keyHeight(screen: CGFloat, _ cardTop: CGFloat) -> CGFloat {
        let cards =
            model.status == nil
            ? Size.noBudgetCards
            : Size.beforeBuyCards + (input.currency == model.currency ? 0 : Size.conversion)
        let left = screen - cardTop - cards - Spacing.keypadBottom
        return min(max(left / 4, Size.keyRange.lowerBound), Size.keyRange.upperBound)
    }

    private var rateRequest: RateRequest? { model.rateRequest(for: input, on: model.today) }

    @ViewBuilder private var cards: some View {
        let preview = model.preview(price: input.money)
        // 숫자를 누르거나 지울 때마다, 샀을 때 남는 돈으로 색을 다시 정한다.
        let tone = CardTone(preview?.afterBuying ?? model.status)
        if let preview {
            CardStack {
                VStack(alignment: .leading, spacing: Spacing.near) {
                    headline
                    Palette.cardLine.frame(height: Size.hairline).accessibilityHidden(true)
                    LeftToday(status: preview.afterBuying, currency: model.currency)
                }
                .waveCard(tone)
            } back: {
                Tomorrow(
                    preview: preview, currency: model.currency, thisCycle: model.cycle.nowText
                )
                .backCard(tone)
            }
        } else {
            VStack(spacing: Spacing.blocks) {
                headline.waveCard(tone)
                if model.status == nil {
                    SetBudgetPrompt {
                        setBudget()
                        dismiss()
                    }
                    .panel()
                }
            }
        }
    }

    private var headline: some View {
        AmountHeadline(
            label: "이걸 사면", input: input,
            conversion: model.conversion(
                of: input, on: model.today, verb: "계산해요",
                withoutRate: "인터넷에 연결되면 계산할 수 있어요"),
            refusals: refusals,
            // 생활비를 정하기 전에는 계산할 것이 없다.
            pickCurrency: model.status == nil ? nil : { input.change(to: $0) }
        )
        .accessibilityHint("확인만 하고 기록하지 않아요")
    }
}

// MARK: 결과

/// 샀을 때 오늘 남는 돈. 모자라면 오늘 몫을 얼마나 넘는지.
private struct LeftToday: View {
    let status: BudgetStatus
    let currency: Currency

    private var isOver: Bool { status.overspentToday > 0 }

    var body: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: Spacing.near) {
                name
                Spacer(minLength: 0)
                amount
            }
            VStack(alignment: .leading, spacing: 0) {
                name
                amount
            }
        }
        .accessibilityElement(children: .combine)
    }

    private var name: some View {
        Text(isOver ? "오늘 몫보다" : "오늘 남는 돈")
            .typeStyle(.cardDetail)
            .foregroundStyle(Palette.cardDetail)
            .contentTransition(.opacity)
    }

    private var amount: some View {
        Amount(
            (isOver ? status.overspentToday : status.leftToday).text(currency), style: .result,
            isOver: isOver
        )
        .contentTransition(.numericText(value: Double(status.leftToday)))
    }
}

/// 뒤 카드의 한 줄.
private struct Tomorrow: View {
    let preview: PurchasePreview
    let currency: Currency
    /// "이번 달", "이번 기간"
    let thisCycle: String

    var body: some View {
        Group {
            if preview.overMonthlyBudget > 0 {
                sentence("\(thisCycle) 예산을 \(preview.overMonthlyBudget.text(currency)) 넘어요")
            } else if let tomorrow = preview.tomorrowShare {
                BackCardRow(title: "내일 쓸 수 있는 돈") {
                    Amount(tomorrow.text(currency), style: .result)
                        .contentTransition(.numericText(value: Double(tomorrow)))
                }
            } else {
                // 기간의 마지막 날에는 내일이 새 기간이다.
                sentence("내일은 새 생활비로 시작해요")
            }
        }
        .frame(minHeight: Size.backRow)
        .accessibilityElement(children: .combine)
    }

    private func sentence(_ text: String) -> some View {
        Text.sentence(text)
            .typeStyle(.label)
            .foregroundStyle(Palette.text)
            .contentTransition(.numericText())
    }
}
