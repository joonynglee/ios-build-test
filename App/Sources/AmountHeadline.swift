import Accessibility
import SwiftUI
import WalletCore

/// 물결 카드 안의 큰 금액. 바꾼 금액이 있으면 바로 아래에 나온다.
struct AmountHeadline: View {
    /// 금액 위의 말.
    let label: String
    let input: AmountInput
    var conversion: Conversion?
    /// 더 길게 넣을 수 없어서 무시한 횟수. 늘 때마다 금액이 좌우로 짧게 흔들린다.
    var refusals = 0
    /// 오른쪽에 둘 그림.
    var icon: PurposeIcon?
    /// 있으면 금액 오른쪽에 통화 버튼을 둔다.
    var pickCurrency: ((Currency) -> Void)?

    /// 무시한 까닭을 금액 위에 보여주고 있는지.
    @State private var explainsRefusal = false
    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private static let refusal = "더 길게 넣을 수 없어요"

    var body: some View {
        HStack(alignment: .center, spacing: Spacing.blocks) {
            VStack(alignment: .leading, spacing: 0) {
                Text(explainsRefusal ? Self.refusal : label)
                    .contentTransition(.opacity)
                    .animation(Motion.pick, value: explainsRefusal)
                    .typeStyle(.label)
                    .foregroundStyle(Palette.cardText)
                    .accessibilityHidden(true)
                HStack(spacing: Spacing.blocks) {
                    Amount(
                        input.text, style: .hero,
                        color: input.amount == 0 ? Palette.placeholder : Palette.text
                    )
                    // 직접 누르는 숫자는 바로 보여준다. 굴러가면 누르는 동안 읽을 수 없다. 계산한 금액만 굴러간다.
                    .contentTransition(.identity)
                    .animation(nil, value: input)
                    .shakes(trigger: reduceMotion ? 0 : refusals)
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel("\(label) \(input.text)")
                    Spacer(minLength: 0)
                    if let pickCurrency {
                        CurrencyMenu(currency: input.currency, isOnCard: true, pick: pickCurrency)
                    }
                }
                if let conversion { ConversionLine(conversion: conversion) }
            }
            .glides(Motion.number, value: Shown(input: input, conversion: conversion))
            // 아주 큰 글자에서는 금액에 자리를 다 준다.
            if let icon, !typeSize.isAccessibilitySize {
                IconView(icon: icon, size: Size.cardIcon, isOnCard: true)
                    .contentTransition(.opacity)
                    .glides(Motion.pick, value: icon)
            }
        }
        .onChange(of: input) { explainsRefusal = false }
        .task(id: refusals) {
            guard refusals > 0 else { return }
            explainsRefusal = true
            AccessibilityNotification.Announcement(Self.refusal).post()
            try? await Task.sleep(for: Motion.refusalTime)
            if !Task.isCancelled { explainsRefusal = false }
        }
    }
}

extension View {
    /// 받아들이지 않았다는 뜻으로 좌우로 짧게 흔든다.
    fileprivate func shakes(trigger: Int) -> some View {
        keyframeAnimator(initialValue: CGFloat(0), trigger: trigger) { content, x in
            content.offset(x: x)
        } keyframes: { _ in
            KeyframeTrack {
                CubicKeyframe(-8, duration: 0.06)
                CubicKeyframe(7, duration: 0.07)
                CubicKeyframe(-5, duration: 0.07)
                CubicKeyframe(3, duration: 0.06)
                CubicKeyframe(0, duration: 0.07)
            }
        }
    }
}

/// 누를 때마다 함께 바뀌는 것.
private struct Shown: Equatable {
    let input: AmountInput
    let conversion: Conversion?
}

// MARK: 통화 고르기

struct CurrencyMenu: View {
    let currency: Currency
    /// 파란 카드 위면 `true`, 다른 알약과 나란히 두면 `false`.
    var isOnCard = false
    let pick: (Currency) -> Void

    var body: some View {
        Menu {
            ForEach(Currency.allCases, id: \.self) { choice in
                Toggle(isOn: Binding(get: { choice == currency }, set: { _ in pick(choice) })) {
                    Text(choice.name)
                    Text(choice.country)
                }
            }
        } label: {
            if isOnCard {
                MenuLabel(title: currency.name)
                    .frame(minHeight: Size.touch)
                    .background(Palette.cardPill, in: Capsule())
                    .contentShape(Capsule())
            } else {
                MenuLabel(title: currency.name).chip()
            }
        }
        .menuOrder(.fixed)
        .buttonStyle(.plain)
        .fixedSize()
        .accessibilityLabel("통화 바꾸기, 지금은 \(currency.name)")
    }
}

/// 누르면 고를 것이 나오는 알약 안의 말과 화살표.
struct MenuLabel: View {
    let title: String

    var body: some View {
        HStack(spacing: Spacing.near) {
            Text(title)
                .typeStyle(.rowTitle)
                .lineLimit(1)
            Image(systemName: "chevron.down")
                .font(.system(size: Size.menuChevron, weight: .bold))
                .foregroundStyle(Palette.value)
        }
        .foregroundStyle(Palette.text)
        .padding(.horizontal, Spacing.chip)
    }
}

// MARK: 바꾼 금액

/// 다른 통화로 넣은 금액 아래의 말.
struct Conversion: Equatable {
    /// "약 6,100엔"
    let title: String
    /// "오늘 환율"
    var detail: String?
}

private struct ConversionLine: View {
    let conversion: Conversion

    var body: some View {
        // 한 줄에 다 들어가지 않으면 뒤의 말을 아랫줄로 내린다.
        ViewThatFits(in: .horizontal) {
            HStack(alignment: .firstTextBaseline, spacing: Spacing.near) { texts }
            VStack(alignment: .leading, spacing: 0) { texts }
        }
        .accessibilityElement(children: .combine)
    }

    @ViewBuilder private var texts: some View {
        Text.sentence(conversion.title)
            .typeStyle(.rowAmount)
            .foregroundStyle(Palette.text)
            .contentTransition(.numericText())
        if let detail = conversion.detail {
            Text.sentence(detail)
                .typeStyle(.caption)
                .foregroundStyle(Palette.cardDetail)
        }
    }
}

extension WalletModel {
    /// 넣은 금액이 가계부 통화로 얼마인지 알려주는 말. 가계부 통화로 넣었으면 `nil`.
    /// - Parameters:
    ///   - verb: "기록해요"처럼, 아직 금액을 넣지 않았을 때 쓸 말.
    ///   - withoutRate: 환율을 받지 못했을 때 무엇을 하면 되는지.
    func conversion(of input: AmountInput, on day: Day, verb: String, withoutRate: String)
        -> Conversion?
    {
        guard let request = rateRequest(for: input, on: day) else { return nil }
        guard input.amount > 0 else { return Conversion(title: "\(currency.toward) 바꿔서 \(verb)") }
        guard let (rate, isFinal) = rates.rate(from: input.currency, to: currency, on: day) else {
            return receiving.contains(request)
                ? Conversion(title: "환율을 받는 중이에요")
                : Conversion(title: "환율을 아직 못 받았어요", detail: withoutRate)
        }
        return Conversion(
            title: "약 \(rate.convert(input.amount).text(currency))",
            detail: isFinal
                ? "\(day.text(today: today)) 환율"
                : "\(rate.day.text(today: today)) 환율로 먼저 계산했어요")
    }

    /// 이 금액에 필요한 환율. 가계부 통화로 넣었으면 `nil`.
    func rateRequest(for input: AmountInput, on day: Day) -> RateRequest? {
        input.currency == currency
            ? nil : RateRequest(from: input.currency, to: currency, day: day)
    }
}
