import SwiftUI
import WalletCore

/// 사기 전에 확인. 가격을 누르는 동안 샀을 때의 모습을 바로 보여준다. 아무것도 기록하지 않는다.
struct BeforeBuyView: View {
    let model: WalletModel
    let player: ScenePlayer
    @State var input: AmountInput
    /// "생활비 정하기"를 눌렀다. 이 화면은 스스로 닫는다.
    let setBudget: () -> Void

    @Environment(\.dismiss) private var dismiss
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        GeometryReader { proxy in
            let safeArea = proxy.safeAreaInsets
            let bubbleTop = SceneMetrics.bubbleTop(safeAreaTop: safeArea.top)
            let isTight =
                typeSize.isAccessibilitySize
                || proxy.size.height + safeArea.top + safeArea.bottom < SceneMetrics.keypadScreen
            // 자리가 모자라면 캐릭터가 말풍선 바로 밑에 올 때까지 장면과 시트를 함께 올린다.
            let lift = isTight ? SceneMetrics.maxLift(bubbleTop: bubbleTop) : 0

            ZStack(alignment: .top) {
                SceneView(player: player, bubbleTop: bubbleTop, lift: lift)
                    .overlay(alignment: .topLeading) {
                        SceneButton("닫기", systemImage: "xmark", top: bubbleTop) { dismiss() }
                    }
                sheet(keyHeight: isTight ? Size.smallKey : Size.key)
                    .padding(.top, SceneMetrics.sheetStart - lift)
            }
            .ignoresSafeArea()
        }
        .background(Palette.background)
        .task(id: rateRequest) {
            if let rateRequest { await model.receiveRate(rateRequest) }
        }
        // 금액은 바로 바뀌고, 캐릭터는 손을 잠깐 멈췄을 때 따라온다.
        .onChange(of: model.preview(price: input.money), initial: true) {
            player.show(
                model.shapeAfterBuying(price: input.money), after: SceneMotion.keypadWait)
        }
    }

    private var rateRequest: RateRequest? { model.rateRequest(for: input, on: model.today) }

    /// 이걸 사면 오늘 몫을 넘는지.
    private var isTooMuch: Bool {
        input.amount > 0
            && (model.preview(price: input.money)?.afterBuying.overspentToday ?? 0) > 0
    }

    private func sheet(keyHeight: CGFloat) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            AmountHeadline(
                label: "이걸 사면", input: input, style: .amount, longStyle: .longAmount,
                spacing: Spacing.lines, isHollow: isTooMuch,
                conversion: model.conversion(
                    of: input, on: model.today, verb: "계산해요",
                    withoutRate: "인터넷에 연결되면 계산할 수 있어요"),
                // 생활비를 정하기 전에는 계산할 것이 없다.
                pickCurrency: model.status == nil ? nil : { input.change(to: $0) }
            )
            .padding(.horizontal, Spacing.screen)
            // 금액과 숫자판은 늘 보이고, 글자가 커서 넘치는 결과만 위아래로 민다.
            ScrollView {
                results
                    .padding(.top, Spacing.aboveResults)
                    .padding(.horizontal, Spacing.screen)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            .scrollBounceBehavior(.basedOnSize)
            .scrollIndicatorsFlash(onAppear: true)
            Keypad(keyHeight: keyHeight, currency: input.currency, press: { input.press($0) })
        }
        .padding(.top, Spacing.keypadSheetTop)
        .padding(.bottom, Spacing.keypadBottom)
        .sceneSheet()
    }

    @ViewBuilder private var results: some View {
        if let preview = model.preview(price: input.money) {
            PreviewResults(
                preview: preview, currency: model.currency, thisCycle: model.cycle.nowText)
        } else if model.status == nil {
            SetBudgetPrompt(companion: model.companion) {
                setBudget()
                dismiss()
            }
        }
    }
}

// MARK: 결과

private struct PreviewResults: View {
    let preview: PurchasePreview
    let currency: Currency
    /// "이번 달", "이번 기간"
    let thisCycle: String

    private var leftToday: Text {
        let after = preview.afterBuying
        return after.overspentToday > 0
            ? .over(after.overspentToday.text(currency)) : Text(after.leftToday.text(currency))
    }

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.aboveCaption) {
            VStack(alignment: .leading, spacing: Spacing.near) {
                ResultRow(title: "오늘 남는 돈", value: leftToday)
                // 기간의 마지막 날에는 내일이 새 기간이라 보여주지 않는다.
                if let tomorrow = preview.tomorrowShare {
                    ResultRow(title: "내일 쓸 수 있는 돈", value: Text(tomorrow.text(currency)))
                }
                if preview.overMonthlyBudget > 0 {
                    Text.sentence(
                        "\(thisCycle) 예산을 \(preview.overMonthlyBudget.text(currency)) 넘어요"
                    )
                        .typeStyle(.rowAmount)
                        .foregroundStyle(Palette.text)
                }
            }
            Text(
                preview.tomorrowShare == nil
                    ? "확인만 하고 기록하지 않아요" : "내일은 오늘 더 쓰지 않았을 때예요. 기록하지 않아요"
            )
            .typeStyle(.caption)
            .foregroundStyle(Palette.caption)
        }
    }
}

private struct ResultRow: View {
    let title: String
    let value: Text

    var body: some View {
        // 한 줄에 다 들어가지 않으면 금액을 아랫줄로 내린다.
        ViewThatFits(in: .horizontal) {
            HStack(spacing: Spacing.near) {
                titleText
                Spacer(minLength: 0)
                valueText
            }
            VStack(alignment: .leading, spacing: 0) {
                titleText
                valueText
            }
        }
        .accessibilityElement(children: .combine)
    }

    private var titleText: some View {
        Text(title)
            .typeStyle(.rowLabel)
            .foregroundStyle(Palette.secondaryText)
    }

    private var valueText: some View {
        value
            .typeStyle(.rowAmount)
            .amountFits()
            .monospacedDigit()
            .foregroundStyle(Palette.text)
    }
}
